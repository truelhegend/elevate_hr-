-- Elevate HR — shared enum types.
-- Values intentionally match the strings the Flutter client already uses.
-- gen_random_uuid() is built into Postgres 13+, so no extension is required.
-- Each type is guarded so a partially applied migration can be re-run safely.

do $$
begin
  if not exists (select 1 from pg_type where typname = 'app_role' and typnamespace = 'public'::regnamespace) then
    create type public.app_role as enum ('EMPLOYEE', 'MANAGER', 'ADMIN', 'CEO');
  end if;

  if not exists (select 1 from pg_type where typname = 'leave_status' and typnamespace = 'public'::regnamespace) then
    create type public.leave_status as enum ('PENDING', 'APPROVED', 'REJECTED', 'CANCELLED');
  end if;

  -- The leave request screen offers Maternity and Unpaid in addition to the
  -- four types the old Express API supported. Keep all six so the UI cannot
  -- submit a value the database rejects.
  if not exists (select 1 from pg_type where typname = 'leave_type' and typnamespace = 'public'::regnamespace) then
    create type public.leave_type as enum ('Annual', 'Sick', 'Personal', 'Emergency', 'Maternity', 'Unpaid');
  end if;

  if not exists (select 1 from pg_type where typname = 'approval_status' and typnamespace = 'public'::regnamespace) then
    create type public.approval_status as enum ('PENDING', 'APPROVED', 'REJECTED', 'CANCELLED');
  end if;

  if not exists (select 1 from pg_type where typname = 'attendance_status' and typnamespace = 'public'::regnamespace) then
    create type public.attendance_status as enum ('PRESENT', 'LATE', 'REMOTE', 'ABSENT', 'ON_LEAVE');
  end if;

  if not exists (select 1 from pg_type where typname = 'notification_type' and typnamespace = 'public'::regnamespace) then
    create type public.notification_type as enum ('LEAVE', 'ATTENDANCE', 'PERFORMANCE', 'SYSTEM', 'CHAT', 'INFO');
  end if;
end $$;
