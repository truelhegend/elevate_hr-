-- Elevate HR — helper functions used by RLS and RPCs.

-- Reads the caller's role without re-triggering profiles RLS (security definer).
create or replace function public.user_role(p_uid uuid default auth.uid())
returns public.app_role
language sql
stable
security definer
set search_path = public
as $$
  select role from public.profiles where id = p_uid;
$$;

create or replace function public.is_management(p_uid uuid default auth.uid())
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(public.user_role(p_uid) in ('ADMIN', 'MANAGER', 'CEO'), false);
$$;

-- A profile is visible when it is your own, when you manage people, or when the
-- two of you are linked through a leave request (requester <-> approver).
create or replace function public.can_view_profile(p_target uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    p_target = auth.uid()
    or public.is_management()
    or exists (
      select 1
      from public.leave_approvals a
      join public.leave_requests lr on lr.id = a.leave_request_id
      where a.approver_id = p_target
        and lr.user_id = auth.uid()
    )
    or exists (
      select 1
      from public.leave_requests lr
      join public.leave_approvals a on a.leave_request_id = lr.id
      where lr.user_id = p_target
        and a.approver_id = auth.uid()
    );
$$;

-- Mon-Fri count, matching the old countWorkingDays() helper.
create or replace function public.working_days(p_start date, p_end date)
returns integer
language sql
immutable
as $$
  select count(*)::integer
  from generate_series(p_start, p_end, interval '1 day') as d
  where extract(isodow from d) between 1 and 5;
$$;

-- Mirror auth.users inserts into public.profiles. Runs as the definer so the
-- new row is not blocked by profiles RLS.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role public.app_role := 'EMPLOYEE';
  v_employee_id text;
begin
  begin
    v_role := coalesce((new.raw_user_meta_data ->> 'role')::public.app_role, 'EMPLOYEE');
  exception when invalid_text_representation then
    v_role := 'EMPLOYEE';
  end;

  v_employee_id := nullif(new.raw_user_meta_data ->> 'employee_id', '');
  if v_employee_id is null then
    v_employee_id := 'EMP' || upper(substr(replace(new.id::text, '-', ''), 1, 6));
  end if;

  insert into public.profiles (
    id,
    first_name,
    last_name,
    email,
    employee_id,
    avatar_url,
    department,
    position,
    role,
    performance_score,
    phone
  )
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'first_name', ''),
    coalesce(new.raw_user_meta_data ->> 'last_name', ''),
    coalesce(new.email, ''),
    v_employee_id,
    new.raw_user_meta_data ->> 'avatar_url',
    coalesce(new.raw_user_meta_data ->> 'department', ''),
    coalesce(new.raw_user_meta_data ->> 'position', ''),
    v_role,
    coalesce((new.raw_user_meta_data ->> 'performance_score')::numeric, 0),
    new.raw_user_meta_data ->> 'phone'
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

grant execute on function public.handle_new_user() to supabase_auth_admin;
