-- Elevate HR — analytics RPCs.
-- Replaces backend/src/routes/analytics.js. Every function is management-only
-- and returns camelCase JSON so the existing dashboards keep working unchanged.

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
  v_employees integer;
  v_present integer;
  v_pending integer;
  v_departments integer;
  v_avg_performance numeric;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*) into v_employees
  from public.profiles
  where role in ('EMPLOYEE', 'MANAGER');

  select count(*) into v_present
  from public.attendance
  where date = v_today and status in ('PRESENT', 'LATE');

  select count(*) into v_pending
  from public.leave_requests
  where status = 'PENDING';

  select count(distinct department) into v_departments
  from public.profiles
  where role in ('EMPLOYEE', 'MANAGER') and department <> '';

  select round(avg(overall_score)) into v_avg_performance
  from public.performance
  where month = v_month and year = v_year;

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
  if not public.is_management() then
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
      where p.role in ('EMPLOYEE', 'MANAGER')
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
  if not public.is_management() then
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
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*) into v_employees
  from public.profiles
  where role in ('EMPLOYEE', 'MANAGER');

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
  if not public.is_management() then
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

grant execute on function public.analytics_dashboard() to authenticated;
grant execute on function public.analytics_department_rankings() to authenticated;
grant execute on function public.analytics_leave_trends(integer) to authenticated;
grant execute on function public.analytics_absenteeism() to authenticated;
grant execute on function public.analytics_insights() to authenticated;
