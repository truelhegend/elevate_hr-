-- Elevate HR — RLS policies and least-privilege table grants.
--
-- This file is the security boundary that replaces the Express `authorize()`
-- middleware. A mistake here is a data leak, so the policy intent is commented
-- next to each table.

alter table public.profiles enable row level security;
alter table public.attendance enable row level security;
alter table public.leave_requests enable row level security;
alter table public.leave_approvals enable row level security;
alter table public.leave_balances enable row level security;
alter table public.notifications enable row level security;
alter table public.performance enable row level security;

-- Start from zero, then grant exactly what PostgREST needs. Supabase's default
-- grants are intentionally broad; column-level grants stop clients from writing
-- columns the business rules own (role, status, scores, totals).
revoke all on public.profiles from anon, authenticated;
revoke all on public.attendance from anon, authenticated;
revoke all on public.leave_requests from anon, authenticated;
revoke all on public.leave_approvals from anon, authenticated;
revoke all on public.leave_balances from anon, authenticated;
revoke all on public.notifications from anon, authenticated;
revoke all on public.performance from anon, authenticated;

grant usage on schema public to anon, authenticated;

-- Directory fields only. Email and phone are returned by my_profile() for the
-- caller's own row, never by a generic profiles select.
grant select (id, first_name, last_name, employee_id, avatar_url, department, position, role, performance_score)
  on public.profiles to authenticated;

grant select on public.attendance to authenticated;
grant select on public.leave_approvals to authenticated;
grant select on public.leave_balances to authenticated;
grant select on public.performance to authenticated;

-- Leave requests can be created by the requester, but status/total_days are
-- written by triggers and RPCs only.
grant select on public.leave_requests to authenticated;
grant insert (user_id, leave_type, start_date, end_date, reason, document_url)
  on public.leave_requests to authenticated;

grant select on public.notifications to authenticated;
grant update (is_read) on public.notifications to authenticated;

-- profiles ------------------------------------------------------------------
drop policy if exists profiles_select on public.profiles;

create policy profiles_select on public.profiles
  for select to authenticated
  using (true);

-- Every authenticated user may read the directory columns. Email and phone are
-- excluded by the column grant above and returned only by my_profile().
-- Writes go through update_profile().

-- attendance ----------------------------------------------------------------
drop policy if exists attendance_select on public.attendance;

create policy attendance_select on public.attendance
  for select to authenticated
  using (user_id = auth.uid() or public.is_management());

-- writes happen only through clock_in() / clock_out() / mark_remote().

-- leave_requests ------------------------------------------------------------
drop policy if exists leave_requests_select on public.leave_requests;

create policy leave_requests_select on public.leave_requests
  for select to authenticated
  using (user_id = auth.uid() or public.is_management());

drop policy if exists leave_requests_insert on public.leave_requests;

create policy leave_requests_insert on public.leave_requests
  for insert to authenticated
  with check (user_id = auth.uid());

-- no update/delete: approve, reject and cancel are SECURITY DEFINER RPCs.

-- leave_approvals -----------------------------------------------------------
drop policy if exists leave_approvals_select on public.leave_approvals;

create policy leave_approvals_select on public.leave_approvals
  for select to authenticated
  using (
    approver_id = auth.uid()
    or public.is_management()
    or exists (
      select 1 from public.leave_requests lr
      where lr.id = leave_request_id and lr.user_id = auth.uid()
    )
  );

-- leave_balances ------------------------------------------------------------
drop policy if exists leave_balances_select on public.leave_balances;

create policy leave_balances_select on public.leave_balances
  for select to authenticated
  using (user_id = auth.uid() or public.is_management());

-- notifications -------------------------------------------------------------
drop policy if exists notifications_select on public.notifications;

create policy notifications_select on public.notifications
  for select to authenticated
  using (user_id = auth.uid());

drop policy if exists notifications_update_read on public.notifications;

create policy notifications_update_read on public.notifications
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- performance ---------------------------------------------------------------
drop policy if exists performance_select on public.performance;

create policy performance_select on public.performance
  for select to authenticated
  using (user_id = auth.uid() or public.is_management());

-- helper execution ----------------------------------------------------------
grant execute on function public.user_role(uuid) to authenticated;
grant execute on function public.is_management(uuid) to authenticated;
grant execute on function public.can_view_profile(uuid) to authenticated;
grant execute on function public.working_days(date, date) to authenticated;
