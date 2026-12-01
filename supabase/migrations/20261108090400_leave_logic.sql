-- Elevate HR — leave workflow in Postgres.
--
-- Ports backend/src/routes/leave.js:
--   * working-day totals
--   * past / weekend / overlap / balance validation
--   * approver routing (department manager -> admin -> CEO, never self)
--   * pending-only decisions, no self-approval, admin/CEO override
--   * balance debit on approval and notifications
--   * cancel cascades to pending approvals

-- BEFORE INSERT: normalise totals and reject invalid requests.
create or replace function public.validate_leave_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_working integer;
  v_remaining integer;
begin
  v_working := public.working_days(new.start_date, new.end_date);
  new.total_days := coalesce(v_working, 0);

  -- Service-role imports have no JWT subject. They are trusted to write seed
  -- data (including historical dates); end-user inserts always have a subject.
  if auth.uid() is null then
    return new;
  end if;

  if new.reason is null or btrim(new.reason) = '' then
    raise exception 'reason is required' using errcode = '22023';
  end if;

  if new.end_date < new.start_date then
    raise exception 'End date must be after start date' using errcode = '22023';
  end if;

  if new.start_date < (now() at time zone 'utc')::date then
    raise exception 'Leave cannot start in the past' using errcode = '22023';
  end if;

  if v_working = 0 then
    raise exception 'Selected dates contain no working days (Mon-Fri)' using errcode = '22023';
  end if;

  if exists (
    select 1
    from public.leave_requests lr
    where lr.user_id = new.user_id
      and lr.status in ('PENDING', 'APPROVED')
      and new.start_date <= lr.end_date
      and lr.start_date <= new.end_date
  ) then
    raise exception 'You already have a pending or approved leave request covering these dates'
      using errcode = '23505';
  end if;

  select lb.total_days - lb.used_days
    into v_remaining
  from public.leave_balances lb
  where lb.user_id = new.user_id
    and lb.leave_type = new.leave_type
    and lb.year = extract(year from new.start_date)::integer;

  if found and v_remaining < v_working then
    raise exception 'Insufficient % leave balance: % day(s) remaining, % requested',
      new.leave_type, v_remaining, v_working
      using errcode = '22023';
  end if;

  return new;
end;
$$;

drop trigger if exists leave_requests_validate on public.leave_requests;

create trigger leave_requests_validate
  before insert on public.leave_requests
  for each row execute function public.validate_leave_request();

-- AFTER INSERT: assign approvers.
create or replace function public.route_leave_approvals()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_department text;
  v_approvers uuid[];
begin
  select department into v_department from public.profiles where id = new.user_id;

  select array_agg(p.id)
    into v_approvers
  from public.profiles p
  where p.role = 'MANAGER'
    and p.department = v_department
    and p.id <> new.user_id;

  if v_approvers is null then
    select array_agg(p.id)
      into v_approvers
    from public.profiles p
    where p.role = 'ADMIN'
      and p.id <> new.user_id;
  end if;

  if v_approvers is null then
    select array_agg(p.id)
      into v_approvers
    from public.profiles p
    where p.role = 'CEO'
      and p.id <> new.user_id;
  end if;

  if v_approvers is not null then
    insert into public.leave_approvals (leave_request_id, approver_id, status)
    select new.id, approver_id, 'PENDING'
    from unnest(v_approvers) as approver_id
    on conflict (leave_request_id, approver_id) do nothing;
  end if;

  return new;
end;
$$;

drop trigger if exists leave_requests_route_approvals on public.leave_requests;

create trigger leave_requests_route_approvals
  after insert on public.leave_requests
  for each row execute function public.route_leave_approvals();

-- Shared decision engine. Not exposed to clients directly; the approve_leave()
-- and reject_leave() wrappers are.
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
    -- Admin/CEO override lets requests with no manager in the department be
    -- actioned. Managers cannot act outside their assigned queue.
    if v_role not in ('ADMIN', 'CEO') then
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

create or replace function public.approve_leave(p_request_id uuid, p_comment text default null)
returns public.leave_requests
language sql
security definer
set search_path = public
as $$
  select public.decide_leave(p_request_id, 'APPROVED', p_comment);
$$;

create or replace function public.reject_leave(p_request_id uuid, p_comment text default null)
returns public.leave_requests
language sql
security definer
set search_path = public
as $$
  select public.decide_leave(p_request_id, 'REJECTED', p_comment);
$$;

create or replace function public.cancel_leave(p_request_id uuid)
returns public.leave_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_request public.leave_requests;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select * into v_request
  from public.leave_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Leave request not found' using errcode = 'P0002';
  end if;

  if v_request.user_id <> v_uid then
    raise exception 'You can only cancel your own leave requests' using errcode = '42501';
  end if;

  if v_request.status <> 'PENDING' then
    raise exception 'Only pending leave requests can be cancelled' using errcode = '22023';
  end if;

  update public.leave_requests
  set status = 'CANCELLED',
      updated_at = now()
  where id = p_request_id
  returning * into v_request;

  update public.leave_approvals
  set status = 'CANCELLED'
  where leave_request_id = p_request_id
    and status = 'PENDING';

  return v_request;
end;
$$;

grant execute on function public.approve_leave(uuid, text) to authenticated;
grant execute on function public.reject_leave(uuid, text) to authenticated;
grant execute on function public.cancel_leave(uuid) to authenticated;
