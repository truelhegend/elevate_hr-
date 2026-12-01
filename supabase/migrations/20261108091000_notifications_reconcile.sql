-- Elevate HR — reconcile a pre-existing notifications table.
-- Some projects already have a notifications table with `body` instead of
-- `message` and no `action_route`. The core migration uses CREATE TABLE IF NOT
-- EXISTS, so add the missing columns here and backfill from `body` when present.

do $$
begin
  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'notifications'
      and column_name = 'message'
  ) then
    alter table public.notifications
      add column message text not null default '';

    if exists (
      select 1
      from information_schema.columns
      where table_schema = 'public'
        and table_name = 'notifications'
        and column_name = 'body'
    ) then
      update public.notifications
      set message = body
      where body is not null and btrim(message) = '';
    end if;
  end if;

  if not exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'notifications'
      and column_name = 'action_route'
  ) then
    alter table public.notifications add column action_route text;
  end if;

  -- The starter table's body column is NOT NULL. Our canonical field is
  -- message, so make body optional and copy any existing message into it.
  if exists (
    select 1
    from information_schema.columns
    where table_schema = 'public'
      and table_name = 'notifications'
      and column_name = 'body'
  ) then
    alter table public.notifications alter column body drop not null;

    update public.notifications
    set body = message
    where body is null and btrim(message) <> '';
  end if;
end $$;

notify pgrst, 'reload schema';
