-- Elevate HR — two-tier management hierarchy.
--
-- Org model after this migration:
--   CEO
--   └── Senior Manager (all departments)
--       ├── Department Manager (own department)
--       │   └── Employees
--       ├── direct reports (employees / HR)
--       └── HR (reports to the senior manager, not the CEO)
--
-- The source of truth for the chain is public.profiles.manager_id. Department
-- text remains the grouping field for filtering and display.

-- ---------------------------------------------------------------------------
-- 1. Reporting line
-- ---------------------------------------------------------------------------
alter table public.profiles
  add column if not exists manager_id uuid;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'profiles_manager_id_fkey'
  ) then
    alter table public.profiles
      add constraint profiles_manager_id_fkey
      foreign key (manager_id) references public.profiles (id) on delete set null;
  end if;
end $$;

create index if not exists profiles_manager_id_idx
  on public.profiles (manager_id);

-- The directory grant is column-based, so expose the reporting line explicitly.
grant select (manager_id) on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Promote the demo senior manager and backfill reporting lines
-- ---------------------------------------------------------------------------
update public.profiles
set role = 'SENIOR_MANAGER'
where email = 'james@elevatehr.com'
  and role <> 'SENIOR_MANAGER';

update public.profiles
set role = 'DEPARTMENT_MANAGER'
where email = 'emily@elevatehr.com'
  and role <> 'DEPARTMENT_MANAGER';

with mapping(employee_email, manager_email) as (
  values
    ('james@elevatehr.com',  'michael@elevatehr.com'),
    ('emily@elevatehr.com',  'james@elevatehr.com'),
    ('sarah@elevatehr.com',  'james@elevatehr.com'),
    ('jessica@elevatehr.com','james@elevatehr.com'),
    ('david@elevatehr.com',  'james@elevatehr.com'),
    ('daniel@elevatehr.com', 'james@elevatehr.com'),
    ('ashley@elevatehr.com', 'emily@elevatehr.com'),
    ('robert@elevatehr.com', 'james@elevatehr.com'),
    ('amanda@elevatehr.com', 'sarah@elevatehr.com')
)
update public.profiles p
set manager_id = m.id
from mapping map
join public.profiles m on m.email = map.manager_email
where p.email = map.employee_email
  and p.id <> m.id;

-- Fallbacks keep new demo accounts sensible: department manager first, then the
-- senior manager, then HR. CEO has no manager.
update public.profiles p
set manager_id = coalesce(
  (
    select m.id
    from public.profiles m
    where m.role = 'DEPARTMENT_MANAGER'
      and m.department = p.department
      and m.id <> p.id
    order by m.email
    limit 1
  ),
  (
    select m.id
    from public.profiles m
    where m.role = 'SENIOR_MANAGER'
      and m.id <> p.id
    order by m.email
    limit 1
  ),
  (
    select m.id
    from public.profiles m
    where m.role = 'ADMIN'
      and m.id <> p.id
    order by m.email
    limit 1
  )
)
where p.role = 'EMPLOYEE'
  and p.manager_id is null;

update public.profiles p
set manager_id = (
  select m.id
  from public.profiles m
  where m.role = 'SENIOR_MANAGER'
    and m.id <> p.id
  order by m.email
  limit 1
)
where p.role = 'DEPARTMENT_MANAGER'
  and p.manager_id is null;

update public.profiles p
set manager_id = (
  select m.id
  from public.profiles m
  where m.role = 'CEO'
    and m.id <> p.id
  order by m.email
  limit 1
)
where p.role = 'SENIOR_MANAGER'
  and p.manager_id is null;

-- ---------------------------------------------------------------------------
-- 3. Role helpers used by RLS and RPCs
-- ---------------------------------------------------------------------------
create or replace function public.is_management(p_uid uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    public.user_role(p_uid) in (
      'ADMIN', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'CEO'
    ),
    false
  );
$$;

create or replace function public.is_senior_management(p_uid uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    public.user_role(p_uid) in ('SENIOR_MANAGER', 'CEO'),
    false
  );
$$;

create or replace function public.is_hr_admin(p_uid uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.user_role(p_uid) = 'ADMIN', false);
$$;

create or replace function public.is_department_manager(p_uid uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.user_role(p_uid) = 'DEPARTMENT_MANAGER', false);
$$;

-- Senior management and HR see every department. A department manager sees only
-- their own department.
create or replace function public.can_view_department(
  p_department text,
  p_uid uuid default auth.uid()
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    p_department is not null
    and (
      public.is_senior_management(p_uid)
      or public.is_hr_admin(p_uid)
      or exists (
        select 1
        from public.profiles me
        where me.id = p_uid
          and me.role = 'DEPARTMENT_MANAGER'
          and me.department = p_department
      )
    ),
    false
  );
$$;

-- Row-level scope for attendance, leave balances, leave requests and
-- performance. Employees see themselves; department managers see their
-- department and direct reports; senior management and HR see everyone.
create or replace function public.can_view_user(
  p_target uuid,
  p_uid uuid default auth.uid()
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    p_target = p_uid
    or public.is_senior_management(p_uid)
    or public.is_hr_admin(p_uid)
    or exists (
      select 1
      from public.profiles target
      join public.profiles me on me.id = p_uid
      where target.id = p_target
        and me.role = 'DEPARTMENT_MANAGER'
        and target.department = me.department
    )
    or exists (
      select 1
      from public.profiles target
      where target.id = p_target
        and target.manager_id = p_uid
    ),
    false
  );
$$;

-- ---------------------------------------------------------------------------
-- 4. Tighten row-level security to the reporting hierarchy
-- ---------------------------------------------------------------------------
drop policy if exists attendance_select on public.attendance;
create policy attendance_select on public.attendance
  for select to authenticated
  using (user_id = auth.uid() or public.can_view_user(user_id));

drop policy if exists leave_requests_select on public.leave_requests;
create policy leave_requests_select on public.leave_requests
  for select to authenticated
  using (user_id = auth.uid() or public.can_view_user(user_id));

drop policy if exists leave_approvals_select on public.leave_approvals;
create policy leave_approvals_select on public.leave_approvals
  for select to authenticated
  using (
    approver_id = auth.uid()
    or exists (
      select 1 from public.leave_requests lr
      where lr.id = leave_request_id and lr.user_id = auth.uid()
    )
    or exists (
      select 1 from public.leave_requests lr
      where lr.id = leave_request_id and public.can_view_user(lr.user_id)
    )
  );

drop policy if exists leave_balances_select on public.leave_balances;
create policy leave_balances_select on public.leave_balances
  for select to authenticated
  using (user_id = auth.uid() or public.can_view_user(user_id));

drop policy if exists performance_select on public.performance;
create policy performance_select on public.performance
  for select to authenticated
  using (user_id = auth.uid() or public.can_view_user(user_id));

-- ---------------------------------------------------------------------------
-- 5. Leave approvals follow the direct manager
-- ---------------------------------------------------------------------------
create or replace function public.route_leave_approvals()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_manager uuid;
begin
  select manager_id into v_manager
  from public.profiles
  where id = new.user_id;

  if v_manager is null or v_manager = new.user_id then
    if exists (
      select 1 from public.profiles
      where id = new.user_id and role = 'CEO'
    ) then
      select id into v_manager
      from public.profiles
      where role = 'ADMIN' and id <> new.user_id
      order by email
      limit 1;
    else
      select id into v_manager
      from public.profiles
      where role = 'SENIOR_MANAGER' and id <> new.user_id
      order by email
      limit 1;
    end if;
  end if;

  if v_manager is null then
    select id into v_manager
    from public.profiles
    where role = 'ADMIN' and id <> new.user_id
    order by email
    limit 1;
  end if;

  if v_manager is null then
    select id into v_manager
    from public.profiles
    where role = 'CEO' and id <> new.user_id
    order by email
    limit 1;
  end if;

  if v_manager is not null then
    insert into public.leave_approvals (leave_request_id, approver_id, status)
    values (new.id, v_manager, 'PENDING')
    on conflict (leave_request_id, approver_id) do nothing;
  end if;

  return new;
end;
$$;

create or replace function public.decide_leave(
  p_request_id uuid,
  p_decision public.leave_status,
  p_comment text
)
returns public.leave_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_role public.app_role;
  v_request public.leave_requests;
  v_approval public.leave_approvals;
  v_approval_status public.approval_status;
  v_year integer;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  if p_decision not in ('APPROVED', 'REJECTED') then
    raise exception 'Invalid leave decision' using errcode = '22023';
  end if;

  v_role := public.user_role(v_uid);
  v_approval_status := p_decision::text::public.approval_status;

  select * into v_request
  from public.leave_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Leave request not found' using errcode = 'P0002';
  end if;

  if v_request.user_id = v_uid then
    raise exception 'You cannot review your own leave request' using errcode = '42501';
  end if;

  if v_request.status <> 'PENDING' then
    raise exception 'Only pending requests can be % (current status: %)',
      lower(p_decision::text), v_request.status
      using errcode = '22023';
  end if;

  select * into v_approval
  from public.leave_approvals
  where leave_request_id = p_request_id and approver_id = v_uid
  for update;

  if found then
    if v_approval.status <> 'PENDING' then
      raise exception 'You have already reviewed this request' using errcode = '22023';
    end if;

    update public.leave_approvals
    set status = v_approval_status,
        comment = p_comment,
        created_at = now()
    where id = v_approval.id;
  else
    -- Senior management and HR can action requests that have no direct-manager
    -- queue. Department managers can only act on their assigned approvals.
    if v_role not in ('ADMIN', 'CEO', 'SENIOR_MANAGER') then
      raise exception 'You are not authorized to review this request' using errcode = '42501';
    end if;

    insert into public.leave_approvals (leave_request_id, approver_id, status, comment)
    values (p_request_id, v_uid, v_approval_status, p_comment);
  end if;

  update public.leave_requests
  set status = p_decision,
      updated_at = now()
  where id = p_request_id
  returning * into v_request;

  -- One decision closes the request, so other pending approvals must not linger.
  update public.leave_approvals
  set status = 'CANCELLED'
  where leave_request_id = p_request_id
    and status = 'PENDING'
    and approver_id <> v_uid;

  if p_decision = 'APPROVED' then
    v_year := extract(year from v_request.start_date)::integer;

    update public.leave_balances
    set used_days = used_days + v_request.total_days
    where user_id = v_request.user_id
      and leave_type = v_request.leave_type
      and year = v_year;

    insert into public.notifications (user_id, title, message, type, action_route)
    values (
      v_request.user_id,
      'Leave Request Approved',
      format('Your %s-day %s leave request has been approved.', v_request.total_days, v_request.leave_type),
      'LEAVE',
      '/leave-request'
    );
  else
    insert into public.notifications (user_id, title, message, type, action_route)
    values (
      v_request.user_id,
      'Leave Request Rejected',
      format(
        'Your %s leave request was rejected.%s',
        v_request.leave_type,
        case when p_comment is null or btrim(p_comment) = '' then '' else ' Reason: ' || p_comment end
      ),
      'LEAVE',
      '/leave-request'
    );
  end if;

  return v_request;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Attendance visibility and date-range history
-- ---------------------------------------------------------------------------
create or replace function public.attendance_today()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_today date := (now() at time zone 'utc')::date;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', a.id,
        'userId', a.user_id,
        'userName', p.first_name || ' ' || p.last_name,
        'date', a.date,
        'clockIn', a.clock_in,
        'clockOut', a.clock_out,
        'status', a.status,
        'location', a.location,
        'workHours', a.work_hours,
        'notes', a.notes
      )
      order by p.first_name, p.last_name
    )
    from public.attendance a
    join public.profiles p on p.id = a.user_id
    where a.date = v_today
      and public.can_view_user(p.id)
  ), '[]'::jsonb);
end;
$$;

create or replace function public.team_availability()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_today date := (now() at time zone 'utc')::date;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'userId', p.id,
        'firstName', p.first_name,
        'lastName', p.last_name,
        'department', p.department,
        'position', p.position,
        'status', case
          when lr.id is not null then 'ON_LEAVE'
          else coalesce(a.status::text, 'ABSENT')
        end,
        'clockIn', a.clock_in,
        'clockOut', a.clock_out
      )
      order by p.first_name, p.last_name
    )
    from public.profiles p
    left join public.attendance a
      on a.user_id = p.id and a.date = v_today
    left join public.leave_requests lr
      on lr.user_id = p.id
      and lr.status = 'APPROVED'
      and v_today between lr.start_date and lr.end_date
    where p.role in (
      'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
    )
      and public.can_view_user(p.id)
  ), '[]'::jsonb);
end;
$$;

create or replace function public.attendance_history(
  p_start date default null,
  p_end date default null,
  p_department text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_end date := coalesce(p_end, (now() at time zone 'utc')::date);
  v_start date := coalesce(p_start, coalesce(p_end, (now() at time zone 'utc')::date) - 6);
  v_limit date;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  if v_start > v_end then
    raise exception 'Start date must be before end date' using errcode = '22023';
  end if;

  -- Keep the response bounded for the mobile client.
  v_limit := v_start + 92;
  if v_end > v_limit then
    v_end := v_limit;
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'date', d.day,
        'userId', p.id,
        'userName', p.first_name || ' ' || p.last_name,
        'department', p.department,
        'position', p.position,
        'clockIn', a.clock_in,
        'clockOut', a.clock_out,
        'status', case
          when lr.id is not null then 'ON_LEAVE'
          else coalesce(a.status::text, 'ABSENT')
        end,
        'workHours', coalesce(a.work_hours, 0),
        'performanceScore', p.performance_score
      )
      order by d.day desc, p.first_name, p.last_name
    )
    from generate_series(v_start, v_end, interval '1 day') as d(day)
    cross join public.profiles p
    left join public.attendance a
      on a.user_id = p.id and a.date = d.day::date
    left join public.leave_requests lr
      on lr.user_id = p.id
      and lr.status = 'APPROVED'
      and d.day::date between lr.start_date and lr.end_date
    where extract(isodow from d.day) between 1 and 5
      and p.role in (
        'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
      )
      and public.can_view_user(p.id)
      and (p_department is null or p.department = p_department)
  ), '[]'::jsonb);
end;
$$;

-- ---------------------------------------------------------------------------
-- 7. Performance visibility
-- ---------------------------------------------------------------------------
create or replace function public.performance_team()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'userId', p.id,
        'firstName', p.first_name,
        'lastName', p.last_name,
        'userName', p.first_name || ' ' || p.last_name,
        'department', p.department,
        'position', p.position,
        'overallScore', perf.overall_score,
        'currentScore', perf.overall_score,
        'attendanceScore', perf.attendance_score,
        'punctualityScore', perf.punctuality_score,
        'productivityScore', perf.productivity_score,
        'complianceScore', perf.compliance_score
      )
      order by perf.overall_score desc
    )
    from public.profiles p
    join public.performance perf
      on perf.user_id = p.id and perf.month = v_month and perf.year = v_year
    where p.role in (
      'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
    )
      and public.can_view_user(p.id)
  ), '[]'::jsonb);
end;
$$;

create or replace function public.performance_department(p_department text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
  v_employee_count integer;
  v_average numeric;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  if not public.can_view_department(p_department) then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*) into v_employee_count
  from public.profiles
  where department = p_department
    and role <> 'CEO';

  select round(avg(perf.overall_score)) into v_average
  from public.performance perf
  join public.profiles p on p.id = perf.user_id
  where p.department = p_department
    and p.role <> 'CEO'
    and perf.month = v_month
    and perf.year = v_year;

  return jsonb_build_object(
    'department', p_department,
    'averageScore', coalesce(v_average, 0),
    'employeeCount', v_employee_count
  );
end;
$$;

create or replace function public.performance_company()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
  v_count integer;
  v_overall numeric;
  v_attendance numeric;
  v_productivity numeric;
begin
  if not (public.is_senior_management() or public.is_hr_admin()) then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*),
         round(avg(overall_score)),
         round(avg(attendance_score)),
         round(avg(productivity_score))
    into v_count, v_overall, v_attendance, v_productivity
  from public.performance
  where month = v_month and year = v_year;

  return jsonb_build_object(
    'averageScore', coalesce(v_overall, 0),
    'totalEmployees', v_count,
    'averageAttendance', coalesce(v_attendance, 0),
    'averageProductivity', coalesce(v_productivity, 0)
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 8. Analytics: department managers get a scoped dashboard, while company-wide
--    reports stay with senior management and HR.
-- ---------------------------------------------------------------------------
create or replace function public.analytics_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_today date := (now() at time zone 'utc')::date;
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
  v_scope_all boolean;
  v_scope_department text;
  v_employees integer;
  v_present integer;
  v_pending integer;
  v_departments integer;
  v_avg_performance numeric;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  v_scope_all := public.is_senior_management() or public.is_hr_admin();
  if not v_scope_all then
    select department into v_scope_department
    from public.profiles
    where id = auth.uid();
  end if;

  select count(*) into v_employees
  from public.profiles p
  where p.role in (
      'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
    )
    and (v_scope_all or p.department = v_scope_department);

  select count(*) into v_present
  from public.attendance a
  join public.profiles p on p.id = a.user_id
  where a.date = v_today
    and a.status in ('PRESENT', 'LATE')
    and (v_scope_all or p.department = v_scope_department);

  select count(*) into v_pending
  from public.leave_requests lr
  join public.profiles p on p.id = lr.user_id
  where lr.status = 'PENDING'
    and (v_scope_all or p.department = v_scope_department);

  select count(distinct p.department) into v_departments
  from public.profiles p
  where p.role in (
      'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
    )
    and p.department <> ''
    and (v_scope_all or p.department = v_scope_department);

  select round(avg(perf.overall_score)) into v_avg_performance
  from public.performance perf
  join public.profiles p on p.id = perf.user_id
  where perf.month = v_month
    and perf.year = v_year
    and (v_scope_all or p.department = v_scope_department);

  return jsonb_build_object(
    'totalEmployees', v_employees,
    'presentToday', v_present,
    'pendingLeaveRequests', v_pending,
    'pendingApprovals', v_pending,
    'averagePerformance', coalesce(v_avg_performance, 0),
    'departmentCount', v_departments,
    'attendanceRate', case when v_employees > 0
      then round((v_present::numeric / v_employees) * 100)
      else 0 end,
    'todayAttendance', jsonb_build_object('present', v_present, 'total', v_employees),
    'leaveStats', jsonb_build_object('pending', v_pending)
  );
end;
$$;

create or replace function public.analytics_department_rankings()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
begin
  if not (public.is_senior_management() or public.is_hr_admin()) then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'rank', r.rank,
        'department', r.department,
        'name', r.department,
        'averageScore', r.average_score,
        'employeeCount', r.employee_count
      )
      order by r.rank
    )
    from (
      select
        p.department,
        round(avg(perf.overall_score)) as average_score,
        count(*) as employee_count,
        row_number() over (order by avg(perf.overall_score) desc) as rank
      from public.profiles p
      join public.performance perf
        on perf.user_id = p.id and perf.month = v_month and perf.year = v_year
      where p.role in (
        'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
      )
      group by p.department
    ) r
  ), '[]'::jsonb);
end;
$$;

create or replace function public.analytics_leave_trends(p_months integer default 6)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_months integer := greatest(1, least(coalesce(p_months, 6), 24));
begin
  if not (public.is_senior_management() or public.is_hr_admin()) then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'month', to_char(m.month_start, 'Mon'),
        'year', extract(year from m.month_start)::integer,
        'approved', coalesce((
          select count(*) from public.leave_requests lr
          where lr.status = 'APPROVED'
            and lr.start_date >= m.month_start
            and lr.start_date < m.month_start + interval '1 month'
        ), 0),
        'rejected', coalesce((
          select count(*) from public.leave_requests lr
          where lr.status = 'REJECTED'
            and lr.start_date >= m.month_start
            and lr.start_date < m.month_start + interval '1 month'
        ), 0)
      )
      order by m.month_start
    )
    from (
      select generate_series(
        date_trunc('month', now() at time zone 'utc') - make_interval(months => v_months - 1),
        date_trunc('month', now() at time zone 'utc'),
        interval '1 month'
      ) as month_start
    ) m
  ), '[]'::jsonb);
end;
$$;

create or replace function public.analytics_absenteeism()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_end date := (now() at time zone 'utc')::date;
  v_start date := (now() at time zone 'utc')::date - 29;
  v_employees integer;
  v_expected integer;
  v_attended integer;
  v_records integer;
  v_absent integer;
begin
  if not (public.is_senior_management() or public.is_hr_admin()) then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*) into v_employees
  from public.profiles
  where role in (
    'EMPLOYEE', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'ADMIN'
  );

  v_expected := public.working_days(v_start, v_end) * v_employees;

  select count(*), count(*) filter (where status in ('PRESENT', 'LATE', 'REMOTE'))
    into v_records, v_attended
  from public.attendance
  where date between v_start and v_end;

  v_absent := greatest(v_expected - v_attended, 0);

  return jsonb_build_object(
    'period', 'Last 30 days',
    'totalRecords', v_records,
    'expectedDays', v_expected,
    'attendedDays', v_attended,
    'absentDays', v_absent,
    'absenteeismRate', case when v_expected > 0
      then round((v_absent::numeric / v_expected) * 100, 1)
      else 0 end
  );
end;
$$;

create or replace function public.analytics_insights()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
  v_rankings jsonb;
  v_pending integer;
  v_absenteeism jsonb;
  v_avg numeric;
  v_high integer;
  v_risk integer;
begin
  if not (public.is_senior_management() or public.is_hr_admin()) then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  v_rankings := public.analytics_department_rankings();

  select count(*) into v_pending from public.leave_requests where status = 'PENDING';
  v_absenteeism := public.analytics_absenteeism();

  select round(avg(overall_score)),
         count(*) filter (where overall_score >= 90),
         count(*) filter (where overall_score < 70)
    into v_avg, v_high, v_risk
  from public.performance
  where month = v_month and year = v_year;

  return jsonb_build_object(
    'averagePerformance', coalesce(v_avg, 0),
    'highPerformers', coalesce(v_high, 0),
    'atRiskEmployees', coalesce(v_risk, 0),
    'pendingActions', v_pending,
    'absenteeismRate', (v_absenteeism ->> 'absenteeismRate')::numeric,
    'topDepartments', coalesce((
      select jsonb_agg(e.value order by e.ordinality)
      from jsonb_array_elements(v_rankings) with ordinality as e(value, ordinality)
      where e.ordinality <= 3
    ), '[]'::jsonb),
    'bottomDepartments', coalesce((
      select jsonb_agg(e.value order by e.ordinality desc)
      from jsonb_array_elements(v_rankings) with ordinality as e(value, ordinality)
      where e.ordinality > greatest(jsonb_array_length(v_rankings) - 3, 0)
    ), '[]'::jsonb),
    'recommendations', jsonb_build_array(
      'Consider recognition programs for high performers',
      'Schedule check-ins with at-risk employees',
      'Review attendance patterns in Engineering department'
    )
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 9. Grants
-- ---------------------------------------------------------------------------
grant execute on function public.is_management(uuid) to authenticated;
grant execute on function public.is_senior_management(uuid) to authenticated;
grant execute on function public.is_hr_admin(uuid) to authenticated;
grant execute on function public.is_department_manager(uuid) to authenticated;
grant execute on function public.can_view_department(text, uuid) to authenticated;
grant execute on function public.can_view_user(uuid, uuid) to authenticated;
grant execute on function public.attendance_history(date, date, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 10. Realtime: the CEO board needs clock-ins and clock-outs live.
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'attendance'
    ) then
      alter publication supabase_realtime add table public.attendance;
    end if;
  end if;
end $$;
