-- Elevate HR — management reports and report requests.
--
-- Routing follows the two-tier hierarchy:
--   Department Manager → their Senior Manager
--   Senior Manager     → CEO
--   HR                 → Senior Manager
--   CEO                → Senior Managers only
--
-- A department manager asks their senior manager for a report; the senior
-- manager can then request it from HR. Files live in the private `reports`
-- bucket and are readable only by the sender and the recipient.

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------
create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  report_type text not null
    check (report_type in (
      'ATTENDANCE', 'PERFORMANCE', 'LEAVE', 'HEADCOUNT', 'CUSTOM'
    )),
  period_start date,
  period_end date,
  department text,
  summary jsonb not null default '{}'::jsonb,
  notes text,
  storage_path text,
  file_name text,
  csv_path text,
  csv_file_name text,
  created_by uuid not null references public.profiles (id) on delete cascade,
  recipient_id uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'SENT'
    check (status in ('SENT', 'READ')),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

create index if not exists reports_recipient_idx
  on public.reports (recipient_id, created_at desc);
create index if not exists reports_creator_idx
  on public.reports (created_by, created_at desc);

create table if not exists public.report_requests (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  notes text,
  requested_by uuid not null references public.profiles (id) on delete cascade,
  requested_from uuid not null references public.profiles (id) on delete cascade,
  status text not null default 'PENDING'
    check (status in ('PENDING', 'FULFILLED', 'DECLINED', 'CANCELLED')),
  fulfilled_report_id uuid references public.reports (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists report_requests_from_idx
  on public.report_requests (requested_from, created_at desc);
create index if not exists report_requests_by_idx
  on public.report_requests (requested_by, created_at desc);

-- ---------------------------------------------------------------------------
-- 2. Routing helpers
-- ---------------------------------------------------------------------------
create or replace function public.can_send_report(
  p_recipient uuid,
  p_sender uuid default auth.uid()
)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me public.profiles;
  v_peer public.profiles;
begin
  if p_sender is null or p_recipient is null or p_sender = p_recipient then
    return false;
  end if;

  select * into v_me from public.profiles where id = p_sender;
  select * into v_peer from public.profiles where id = p_recipient;

  if v_me.id is null or v_peer.id is null then
    return false;
  end if;

  if v_me.role = 'CEO' then
    return v_peer.role = 'SENIOR_MANAGER';
  end if;

  if v_me.role = 'SENIOR_MANAGER' then
    return v_peer.role = 'CEO';
  end if;

  if v_me.role = 'DEPARTMENT_MANAGER' then
    return v_peer.role = 'SENIOR_MANAGER'
      and v_peer.id = v_me.manager_id;
  end if;

  if v_me.role = 'ADMIN' or v_me.department = 'Human Resources' then
    return v_peer.role = 'SENIOR_MANAGER';
  end if;

  return false;
end;
$$;

create or replace function public.can_request_report(
  p_from uuid,
  p_requester uuid default auth.uid()
)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me public.profiles;
  v_peer public.profiles;
begin
  if p_requester is null or p_from is null or p_requester = p_from then
    return false;
  end if;

  select * into v_me from public.profiles where id = p_requester;
  select * into v_peer from public.profiles where id = p_from;

  if v_me.id is null or v_peer.id is null then
    return false;
  end if;

  -- Senior managers collect data from HR.
  if v_me.role = 'SENIOR_MANAGER' then
    return v_peer.role = 'ADMIN' or v_peer.department = 'Human Resources';
  end if;

  -- Department managers ask their senior manager, who can then ask HR.
  if v_me.role = 'DEPARTMENT_MANAGER' then
    return v_peer.role = 'SENIOR_MANAGER'
      and v_peer.id = v_me.manager_id;
  end if;

  return false;
end;
$$;

-- ---------------------------------------------------------------------------
-- 3. Send, read and list reports
-- ---------------------------------------------------------------------------
create or replace function public.send_report(
  p_title text,
  p_report_type text,
  p_recipient uuid,
  p_summary jsonb default '{}'::jsonb,
  p_period_start date default null,
  p_period_end date default null,
  p_department text default null,
  p_notes text default null,
  p_storage_path text default null,
  p_file_name text default null,
  p_csv_path text default null,
  p_csv_file_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_title text := nullif(btrim(coalesce(p_title, '')), '');
  v_report public.reports;
  v_sender public.profiles;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  if v_title is null then
    raise exception 'Enter a report title' using errcode = '22023';
  end if;

  if p_report_type not in (
    'ATTENDANCE', 'PERFORMANCE', 'LEAVE', 'HEADCOUNT', 'CUSTOM'
  ) then
    raise exception 'Invalid report type' using errcode = '22023';
  end if;

  if not public.can_send_report(p_recipient, v_uid) then
    raise exception 'You cannot send a report to this person'
      using errcode = '42501';
  end if;

  insert into public.reports (
    title,
    report_type,
    period_start,
    period_end,
    department,
    summary,
    notes,
    storage_path,
    file_name,
    csv_path,
    csv_file_name,
    created_by,
    recipient_id
  )
  values (
    left(v_title, 160),
    p_report_type,
    p_period_start,
    p_period_end,
    nullif(btrim(coalesce(p_department, '')), ''),
    coalesce(p_summary, '{}'::jsonb),
    nullif(btrim(coalesce(p_notes, '')), ''),
    nullif(btrim(coalesce(p_storage_path, '')), ''),
    nullif(btrim(coalesce(p_file_name, '')), ''),
    nullif(btrim(coalesce(p_csv_path, '')), ''),
    nullif(btrim(coalesce(p_csv_file_name, '')), ''),
    v_uid,
    p_recipient
  )
  returning * into v_report;

  select * into v_sender from public.profiles where id = v_uid;

  insert into public.notifications (user_id, title, message, type, action_route)
  values (
    p_recipient,
    'New report received',
    format('%s sent you "%s".', v_sender.first_name || ' ' || v_sender.last_name, v_report.title),
    'SYSTEM',
    '/reports'
  );

  return to_jsonb(v_report) || jsonb_build_object(
    'senderName', v_sender.first_name || ' ' || v_sender.last_name,
    'senderRole', v_sender.role,
    'senderDepartment', v_sender.department
  );
end;
$$;

create or replace function public.reports_inbox()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'title', r.title,
        'reportType', r.report_type,
        'periodStart', r.period_start,
        'periodEnd', r.period_end,
        'department', r.department,
        'summary', r.summary,
        'notes', r.notes,
        'storagePath', r.storage_path,
        'fileName', r.file_name,
        'csvPath', r.csv_path,
        'csvFileName', r.csv_file_name,
        'status', r.status,
        'createdAt', r.created_at,
        'readAt', r.read_at,
        'senderId', r.created_by,
        'senderName', s.first_name || ' ' || s.last_name,
        'senderRole', s.role,
        'senderDepartment', s.department,
        'recipientId', r.recipient_id,
        'recipientName', me.first_name || ' ' || me.last_name
      )
      order by r.created_at desc
    )
    from public.reports r
    join public.profiles s on s.id = r.created_by
    join public.profiles me on me.id = r.recipient_id
    where r.recipient_id = auth.uid()
  ), '[]'::jsonb);
end;
$$;

create or replace function public.reports_sent()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'title', r.title,
        'reportType', r.report_type,
        'periodStart', r.period_start,
        'periodEnd', r.period_end,
        'department', r.department,
        'summary', r.summary,
        'notes', r.notes,
        'storagePath', r.storage_path,
        'fileName', r.file_name,
        'csvPath', r.csv_path,
        'csvFileName', r.csv_file_name,
        'status', r.status,
        'createdAt', r.created_at,
        'readAt', r.read_at,
        'senderId', r.created_by,
        'senderName', me.first_name || ' ' || me.last_name,
        'senderRole', me.role,
        'senderDepartment', me.department,
        'recipientId', r.recipient_id,
        'recipientName', p.first_name || ' ' || p.last_name
      )
      order by r.created_at desc
    )
    from public.reports r
    join public.profiles me on me.id = r.created_by
    join public.profiles p on p.id = r.recipient_id
    where r.created_by = auth.uid()
  ), '[]'::jsonb);
end;
$$;

create or replace function public.mark_report_read(p_report_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  update public.reports
  set status = 'READ',
      read_at = coalesce(read_at, now())
  where id = p_report_id
    and recipient_id = auth.uid();
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Report requests
-- ---------------------------------------------------------------------------
create or replace function public.request_report(
  p_from uuid,
  p_title text,
  p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_title text := nullif(btrim(coalesce(p_title, '')), '');
  v_request public.report_requests;
  v_me public.profiles;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  if v_title is null then
    raise exception 'Enter a report title' using errcode = '22023';
  end if;

  if not public.can_request_report(p_from, v_uid) then
    raise exception 'You cannot request a report from this person'
      using errcode = '42501';
  end if;

  insert into public.report_requests (title, notes, requested_by, requested_from)
  values (
    left(v_title, 160),
    nullif(btrim(coalesce(p_notes, '')), ''),
    v_uid,
    p_from
  )
  returning * into v_request;

  select * into v_me from public.profiles where id = v_uid;

  insert into public.notifications (user_id, title, message, type, action_route)
  values (
    p_from,
    'Report requested',
    format('%s requested "%s".', v_me.first_name || ' ' || v_me.last_name, v_request.title),
    'SYSTEM',
    '/reports'
  );

  return to_jsonb(v_request) || jsonb_build_object(
    'requesterName', v_me.first_name || ' ' || v_me.last_name,
    'requesterRole', v_me.role
  );
end;
$$;

create or replace function public.report_requests_inbox()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', rr.id,
        'title', rr.title,
        'notes', rr.notes,
        'status', rr.status,
        'createdAt', rr.created_at,
        'updatedAt', rr.updated_at,
        'requestedById', rr.requested_by,
        'requestedByName', requester.first_name || ' ' || requester.last_name,
        'requestedByRole', requester.role,
        'requestedFromId', rr.requested_from,
        'requestedFromName', target.first_name || ' ' || target.last_name
      )
      order by rr.created_at desc
    )
    from public.report_requests rr
    join public.profiles requester on requester.id = rr.requested_by
    join public.profiles target on target.id = rr.requested_from
    where rr.requested_from = auth.uid()
  ), '[]'::jsonb);
end;
$$;

create or replace function public.report_requests_sent()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', rr.id,
        'title', rr.title,
        'notes', rr.notes,
        'status', rr.status,
        'createdAt', rr.created_at,
        'updatedAt', rr.updated_at,
        'requestedById', rr.requested_by,
        'requestedByName', requester.first_name || ' ' || requester.last_name,
        'requestedByRole', requester.role,
        'requestedFromId', rr.requested_from,
        'requestedFromName', target.first_name || ' ' || target.last_name
      )
      order by rr.created_at desc
    )
    from public.report_requests rr
    join public.profiles requester on requester.id = rr.requested_by
    join public.profiles target on target.id = rr.requested_from
    where rr.requested_by = auth.uid()
  ), '[]'::jsonb);
end;
$$;

create or replace function public.decide_report_request(
  p_request_id uuid,
  p_status text
)
returns public.report_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request public.report_requests;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  if p_status not in ('DECLINED', 'CANCELLED') then
    raise exception 'Invalid request decision' using errcode = '22023';
  end if;

  select * into v_request
  from public.report_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Report request not found' using errcode = 'P0002';
  end if;

  if v_request.status <> 'PENDING' then
    raise exception 'This request is no longer pending' using errcode = '22023';
  end if;

  if p_status = 'DECLINED' and v_request.requested_from <> auth.uid() then
    raise exception 'Only the requested person can decline' using errcode = '42501';
  end if;

  if p_status = 'CANCELLED' and v_request.requested_by <> auth.uid() then
    raise exception 'Only the requester can cancel' using errcode = '42501';
  end if;

  update public.report_requests
  set status = p_status,
      updated_at = now()
  where id = p_request_id
  returning * into v_request;

  return v_request;
end;
$$;

create or replace function public.fulfill_report_request(
  p_request_id uuid,
  p_report_id uuid
)
returns public.report_requests
language plpgsql
security definer
set search_path = public
as $$
declare
  v_request public.report_requests;
  v_report public.reports;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select * into v_request
  from public.report_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Report request not found' using errcode = 'P0002';
  end if;

  if v_request.status <> 'PENDING' then
    raise exception 'This request is no longer pending' using errcode = '22023';
  end if;

  if v_request.requested_from <> auth.uid() then
    raise exception 'Only the requested person can fulfil this request'
      using errcode = '42501';
  end if;

  select * into v_report from public.reports where id = p_report_id;

  if not found or v_report.created_by <> auth.uid() then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;

  if v_report.recipient_id <> v_request.requested_by then
    raise exception 'Send the report to the person who requested it'
      using errcode = '22023';
  end if;

  update public.report_requests
  set status = 'FULFILLED',
      fulfilled_report_id = p_report_id,
      updated_at = now()
  where id = p_request_id
  returning * into v_request;

  return v_request;
end;
$$;

-- ---------------------------------------------------------------------------
-- 5. Row-level security and grants
-- ---------------------------------------------------------------------------
alter table public.reports enable row level security;
alter table public.report_requests enable row level security;

drop policy if exists reports_select on public.reports;
create policy reports_select on public.reports
  for select to authenticated
  using (created_by = auth.uid() or recipient_id = auth.uid());

drop policy if exists report_requests_select on public.report_requests;
create policy report_requests_select on public.report_requests
  for select to authenticated
  using (requested_by = auth.uid() or requested_from = auth.uid());

revoke all on function public.can_send_report(uuid, uuid) from public, anon;
revoke all on function public.can_request_report(uuid, uuid) from public, anon;
grant execute on function public.can_send_report(uuid, uuid) to authenticated;
grant execute on function public.can_request_report(uuid, uuid) to authenticated;
grant execute on function public.send_report(text, text, uuid, jsonb, date, date, text, text, text, text, text, text) to authenticated;
grant execute on function public.reports_inbox() to authenticated;
grant execute on function public.reports_sent() to authenticated;
grant execute on function public.mark_report_read(uuid) to authenticated;
grant execute on function public.request_report(uuid, text, text) to authenticated;
grant execute on function public.report_requests_inbox() to authenticated;
grant execute on function public.report_requests_sent() to authenticated;
grant execute on function public.decide_report_request(uuid, text) to authenticated;
grant execute on function public.fulfill_report_request(uuid, uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- 6. Private storage bucket
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('reports', 'reports', false)
on conflict (id) do update set public = false;

drop policy if exists reports_storage_insert on storage.objects;
create policy reports_storage_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'reports'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists reports_storage_select on storage.objects;
create policy reports_storage_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'reports'
    and (
      (storage.foldername(name))[1] = auth.uid()::text
      or exists (
        select 1 from public.reports r
        where r.storage_path = name
          and r.recipient_id = auth.uid()
      )
    )
  );

notify pgrst, 'reload schema';
