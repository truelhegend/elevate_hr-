-- Elevate HR — attendance RPCs.
-- Replaces backend/src/routes/attendance.js. Writes are RPC-only so clients
-- cannot rewrite their own clock times or status.

create or replace function public.clock_in()
returns public.attendance
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_record public.attendance;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select * into v_record
  from public.attendance
  where user_id = v_uid and date = v_today
  for update;

  if found then
    if v_record.clock_in is not null then
      raise exception 'Already clocked in today' using errcode = '22023';
    end if;

    update public.attendance
    set clock_in = now(), status = 'PRESENT'
    where id = v_record.id
    returning * into v_record;
  else
    insert into public.attendance (user_id, date, clock_in, status, work_hours)
    values (v_uid, v_today, now(), 'PRESENT', 0)
    returning * into v_record;
  end if;

  return v_record;
end;
$$;

create or replace function public.clock_out()
returns public.attendance
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_record public.attendance;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select * into v_record
  from public.attendance
  where user_id = v_uid and date = v_today
  for update;

  if not found or v_record.clock_in is null then
    raise exception 'No clock-in found for today' using errcode = '22023';
  end if;

  if v_record.clock_out is not null then
    raise exception 'Already clocked out today' using errcode = '22023';
  end if;

  update public.attendance
  set clock_out = now(),
      work_hours = round(extract(epoch from (now() - v_record.clock_in)) / 3600.0, 2)
  where id = v_record.id
  returning * into v_record;

  return v_record;
end;
$$;

create or replace function public.mark_remote()
returns public.attendance
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := (now() at time zone 'utc')::date;
  v_record public.attendance;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select * into v_record
  from public.attendance
  where user_id = v_uid and date = v_today
  for update;

  if found then
    -- Never overwrite an existing clock-in just because work is remote.
    update public.attendance
    set status = 'REMOTE',
        clock_in = coalesce(clock_in, now())
    where id = v_record.id
    returning * into v_record;
  else
    insert into public.attendance (user_id, date, clock_in, status, work_hours)
    values (v_uid, v_today, now(), 'REMOTE', 0)
    returning * into v_record;
  end if;

  return v_record;
end;
$$;

create or replace function public.attendance_stats(p_start date default null, p_end date default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_end date := coalesce(p_end, (now() at time zone 'utc')::date);
  v_start date := coalesce(p_start, coalesce(p_end, (now() at time zone 'utc')::date) - 29);
  v_total integer;
  v_present integer;
  v_late integer;
  v_remote integer;
  v_absent integer;
  v_on_leave integer;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select
    count(*),
    count(*) filter (where status = 'PRESENT'),
    count(*) filter (where status = 'LATE'),
    count(*) filter (where status = 'REMOTE'),
    count(*) filter (where status = 'ABSENT'),
    count(*) filter (where status = 'ON_LEAVE')
  into v_total, v_present, v_late, v_remote, v_absent, v_on_leave
  from public.attendance
  where user_id = v_uid
    and date between v_start and v_end;

  return jsonb_build_object(
    'totalDays', v_total,
    'presentDays', v_present,
    'lateDays', v_late,
    'remoteDays', v_remote,
    'absentDays', v_absent,
    'onLeaveDays', v_on_leave,
    -- Late and remote are still days worked, so they count towards the rate.
    'attendanceRate', case when v_total > 0
      then round(((v_present + v_late + v_remote)::numeric / v_total) * 100)
      else 0 end
  );
end;
$$;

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
    where p.role in ('EMPLOYEE', 'MANAGER')
  ), '[]'::jsonb);
end;
$$;

grant execute on function public.clock_in() to authenticated;
grant execute on function public.clock_out() to authenticated;
grant execute on function public.mark_remote() to authenticated;
grant execute on function public.attendance_stats(date, date) to authenticated;
grant execute on function public.attendance_today() to authenticated;
grant execute on function public.team_availability() to authenticated;
