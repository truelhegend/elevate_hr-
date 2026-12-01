-- Elevate HR — point notifications.user_id at public.profiles.
-- Starter projects often define this FK against a template `public.users`
-- table. Elevate HR's profile directory is public.profiles, so replace any
-- existing constraint with one that matches the rest of the schema.

do $$
begin
  if exists (
    select 1
    from pg_constraint
    where conname = 'notifications_user_id_fkey'
      and conrelid = 'public.notifications'::regclass
  ) then
    alter table public.notifications drop constraint notifications_user_id_fkey;
  end if;

  alter table public.notifications
    add constraint notifications_user_id_fkey
    foreign key (user_id) references public.profiles (id) on delete cascade;
end $$;
