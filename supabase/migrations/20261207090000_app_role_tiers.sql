-- Elevate HR — split the single MANAGER role into two management tiers.
--
-- Run this file before 20261207090100_org_hierarchy.sql. PostgreSQL cannot use a
-- new enum value in the same transaction that adds it, so the enum change is a
-- separate migration from the data + function changes.
--
-- Existing MANAGER rows are renamed to DEPARTMENT_MANAGER automatically. The
-- hierarchy migration then promotes the senior manager and backfills reporting
-- lines.

do $$
begin
  if exists (
    select 1
    from pg_enum e
    join pg_type t on t.oid = e.enumtypid
    where t.typname = 'app_role'
      and e.enumlabel = 'MANAGER'
  ) and not exists (
    select 1
    from pg_enum e
    join pg_type t on t.oid = e.enumtypid
    where t.typname = 'app_role'
      and e.enumlabel = 'DEPARTMENT_MANAGER'
  ) then
    alter type public.app_role rename value 'MANAGER' to 'DEPARTMENT_MANAGER';
  end if;
end $$;

alter type public.app_role add value if not exists 'SENIOR_MANAGER';
