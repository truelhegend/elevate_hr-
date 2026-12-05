-- Elevate HR — Supabase-backed chat.
--
-- The chat used to be hardcoded demo data in the Flutter client. These tables
-- replace it: rooms, members and messages live in Postgres, RLS keeps a user
-- inside the rooms they belong to, and Realtime delivers new messages.
--
-- The file is idempotent, so it can be re-run from the Supabase SQL editor.

create table if not exists public.chat_rooms (
  id uuid primary key default gen_random_uuid(),
  name text,
  kind text not null default 'direct' check (kind in ('direct', 'group')),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.chat_room_members (
  room_id uuid not null references public.chat_rooms (id) on delete cascade,
  user_id uuid not null references public.profiles (id) on delete cascade,
  joined_at timestamptz not null default now(),
  last_read_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

create table if not exists public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.chat_rooms (id) on delete cascade,
  sender_id uuid not null references public.profiles (id) on delete cascade,
  content text not null check (char_length(btrim(content)) between 1 and 4000),
  type text not null default 'text' check (type in ('text', 'image', 'file', 'audio')),
  created_at timestamptz not null default now()
);

create index if not exists chat_room_members_user_idx
  on public.chat_room_members (user_id);

create index if not exists chat_messages_room_created_idx
  on public.chat_messages (room_id, created_at);

-- SECURITY DEFINER so the membership check itself is never filtered by the
-- chat_room_members RLS policy (a self-referencing policy would recurse).
create or replace function public.is_chat_member(
  p_room uuid,
  p_uid uuid default auth.uid()
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.chat_room_members m
    where m.room_id = p_room
      and m.user_id = p_uid
  );
$$;

alter table public.chat_rooms enable row level security;
alter table public.chat_room_members enable row level security;
alter table public.chat_messages enable row level security;

-- chat_rooms -----------------------------------------------------------------
drop policy if exists chat_rooms_select on public.chat_rooms;

create policy chat_rooms_select on public.chat_rooms
  for select to authenticated
  using (public.is_chat_member(id));

-- Rooms are created by seed data today, or by `create_chat_room()` in
-- 20261205090000_chat_compose.sql. Clients never insert into this table.

-- chat_room_members ----------------------------------------------------------
drop policy if exists chat_room_members_select on public.chat_room_members;

create policy chat_room_members_select on public.chat_room_members
  for select to authenticated
  using (user_id = auth.uid() or public.is_chat_member(room_id));

drop policy if exists chat_room_members_update_read on public.chat_room_members;

create policy chat_room_members_update_read on public.chat_room_members
  for update to authenticated
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- chat_messages --------------------------------------------------------------
drop policy if exists chat_messages_select on public.chat_messages;

create policy chat_messages_select on public.chat_messages
  for select to authenticated
  using (public.is_chat_member(room_id));

drop policy if exists chat_messages_insert on public.chat_messages;

create policy chat_messages_insert on public.chat_messages
  for insert to authenticated
  with check (sender_id = auth.uid() and public.is_chat_member(room_id));

-- no update/delete: messages are immutable once sent.

-- Grants ---------------------------------------------------------------------
revoke all on public.chat_rooms from anon, authenticated;
revoke all on public.chat_room_members from anon, authenticated;
revoke all on public.chat_messages from anon, authenticated;

grant select on public.chat_rooms to authenticated;
grant select on public.chat_room_members to authenticated;
grant update (last_read_at) on public.chat_room_members to authenticated;
grant select on public.chat_messages to authenticated;
grant insert (room_id, sender_id, content, type) on public.chat_messages to authenticated;

revoke all on function public.is_chat_member(uuid, uuid) from public, anon;
grant execute on function public.is_chat_member(uuid, uuid) to authenticated;

-- Seed -----------------------------------------------------------------------
-- A small set of rooms so the Messages tab is useful on a fresh demo project.
-- Users are looked up by email because Supabase Auth generates new UUIDs when
-- the seed dataset is imported.
do $$
declare
  v_sarah uuid;
  v_michael uuid;
  v_james uuid;
  v_jessica uuid;
  v_amanda uuid;
  v_david uuid;
  v_daniel uuid;
  v_room uuid;
begin
  select id into v_sarah from public.profiles where email = 'sarah@elevatehr.com';
  select id into v_michael from public.profiles where email = 'michael@elevatehr.com';
  select id into v_james from public.profiles where email = 'james@elevatehr.com';
  select id into v_jessica from public.profiles where email = 'jessica@elevatehr.com';
  select id into v_amanda from public.profiles where email = 'amanda@elevatehr.com';
  select id into v_david from public.profiles where email = 'david@elevatehr.com';
  select id into v_daniel from public.profiles where email = 'daniel@elevatehr.com';

  if v_sarah is null or v_michael is null then
    return;
  end if;

  -- Sarah <-> Michael (direct)
  select r.id into v_room
  from public.chat_rooms r
  where r.kind = 'direct'
    and (select count(*) from public.chat_room_members m where m.room_id = r.id) = 2
    and exists (
      select 1 from public.chat_room_members m
      where m.room_id = r.id and m.user_id = v_sarah
    )
    and exists (
      select 1 from public.chat_room_members m
      where m.room_id = r.id and m.user_id = v_michael
    )
  limit 1;

  if v_room is null then
    insert into public.chat_rooms (kind, created_by)
    values ('direct', v_sarah)
    returning id into v_room;

    insert into public.chat_room_members (room_id, user_id) values
      (v_room, v_sarah),
      (v_room, v_michael)
    on conflict do nothing;
  end if;

  if not exists (select 1 from public.chat_messages where room_id = v_room) then
    insert into public.chat_messages (room_id, sender_id, content, created_at) values
      (v_room, v_michael, 'Hi Sarah, how is the project going?', now() - interval '3 hours'),
      (v_room, v_sarah, 'Going well! We are on track for the deadline.', now() - interval '2 hours 55 minutes'),
      (v_room, v_michael, 'Great to hear! Let me know if you need any support.', now() - interval '2 hours 50 minutes'),
      (v_room, v_sarah, 'Will do, thanks!', now() - interval '2 hours 45 minutes');

    update public.chat_room_members
    set last_read_at = now() - interval '3 hours'
    where room_id = v_room and user_id = v_sarah;
  end if;

  -- HR Department (group)
  select id into v_room
  from public.chat_rooms
  where kind = 'group' and name = 'HR Department'
  limit 1;

  if v_room is null then
    insert into public.chat_rooms (name, kind, created_by)
    values ('HR Department', 'group', v_sarah)
    returning id into v_room;

    insert into public.chat_room_members (room_id, user_id) values
      (v_room, v_sarah),
      (v_room, v_michael),
      (v_room, v_amanda)
    on conflict do nothing;
  end if;

  if v_amanda is not null
     and not exists (select 1 from public.chat_messages where room_id = v_room) then
    insert into public.chat_messages (room_id, sender_id, content, created_at) values
      (v_room, v_amanda, 'Please submit your timesheets by Friday.', now() - interval '5 hours');

    update public.chat_room_members
    set last_read_at = now() - interval '6 hours'
    where room_id = v_room and user_id = v_sarah;
  end if;

  -- Engineering Team (group)
  select id into v_room
  from public.chat_rooms
  where kind = 'group' and name = 'Engineering Team'
  limit 1;

  if v_room is null then
    insert into public.chat_rooms (name, kind, created_by)
    values ('Engineering Team', 'group', v_james)
    returning id into v_room;

    insert into public.chat_room_members (room_id, user_id)
    select v_room, u.uid
    from (
      values (v_sarah), (v_james), (v_jessica), (v_david), (v_daniel)
    ) as u(uid)
    where u.uid is not null
    on conflict do nothing;
  end if;

  if v_james is not null
     and not exists (select 1 from public.chat_messages where room_id = v_room) then
    insert into public.chat_messages (room_id, sender_id, content, created_at) values
      (v_room, v_james, 'Sprint planning at 2 PM today.', now() - interval '8 hours');

    update public.chat_room_members
    set last_read_at = now() - interval '9 hours'
    where room_id = v_room and user_id = v_sarah;
  end if;

  -- Sarah <-> Jessica (direct)
  if v_jessica is not null then
    select r.id into v_room
    from public.chat_rooms r
    where r.kind = 'direct'
      and (select count(*) from public.chat_room_members m where m.room_id = r.id) = 2
      and exists (
        select 1 from public.chat_room_members m
        where m.room_id = r.id and m.user_id = v_sarah
      )
      and exists (
        select 1 from public.chat_room_members m
        where m.room_id = r.id and m.user_id = v_jessica
      )
    limit 1;

    if v_room is null then
      insert into public.chat_rooms (kind, created_by)
      values ('direct', v_sarah)
      returning id into v_room;

      insert into public.chat_room_members (room_id, user_id) values
        (v_room, v_sarah),
        (v_room, v_jessica)
      on conflict do nothing;
    end if;

    if not exists (select 1 from public.chat_messages where room_id = v_room) then
      insert into public.chat_messages (room_id, sender_id, content, created_at) values
        (v_room, v_jessica, 'See you at lunch!', now() - interval '1 day');
    end if;
  end if;
end $$;

-- Conversation list RPC ------------------------------------------------------
-- Resolves direct-room names from the other member's profile and returns the
-- last message plus an unread count in one round trip.
create or replace function public.my_chat_rooms()
returns table (
  id uuid,
  name text,
  kind text,
  avatar_url text,
  last_message text,
  last_message_at timestamptz,
  unread_count integer,
  is_online boolean,
  other_user_id uuid
)
language sql
stable
security definer
set search_path = public
as $$
  with me as (
    select auth.uid() as uid
  ),
  member_rooms as (
    select m.room_id, m.last_read_at
    from public.chat_room_members m
    join me on m.user_id = me.uid
  ),
  last_messages as (
    select distinct on (msg.room_id)
      msg.room_id,
      msg.content,
      msg.created_at
    from public.chat_messages msg
    join member_rooms mr on mr.room_id = msg.room_id
    order by msg.room_id, msg.created_at desc
  ),
  direct_peers as (
    select
      om.room_id,
      p.id as user_id,
      p.first_name || ' ' || p.last_name as display_name,
      p.avatar_url
    from public.chat_room_members om
    join public.profiles p on p.id = om.user_id
    join member_rooms mr on mr.room_id = om.room_id
    join public.chat_rooms r on r.id = om.room_id and r.kind = 'direct'
    cross join me
    where om.user_id <> me.uid
  )
  select
    r.id,
    coalesce(
      case when r.kind = 'direct' then dp.display_name else r.name end,
      r.name,
      'Conversation'
    ) as name,
    r.kind,
    case when r.kind = 'direct' then dp.avatar_url else null end as avatar_url,
    lm.content as last_message,
    lm.created_at as last_message_at,
    coalesce((
      select count(*)::integer
      from public.chat_messages msg
      where msg.room_id = r.id
        and msg.sender_id <> me.uid
        and msg.created_at > coalesce(mr.last_read_at, '-infinity'::timestamptz)
    ), 0) as unread_count,
    false as is_online,
    case when r.kind = 'direct' then dp.user_id else null end as other_user_id
  from public.chat_rooms r
  join member_rooms mr on mr.room_id = r.id
  cross join me
  left join last_messages lm on lm.room_id = r.id
  left join direct_peers dp on dp.room_id = r.id
  order by coalesce(lm.created_at, r.created_at) desc;
$$;

revoke all on function public.my_chat_rooms() from public, anon;
grant execute on function public.my_chat_rooms() to authenticated;

-- Realtime -------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'chat_messages'
    ) then
      alter publication supabase_realtime add table public.chat_messages;
    end if;
  end if;
end $$;
