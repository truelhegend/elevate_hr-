-- Elevate HR — hierarchy-aware chat permissions.
--
-- Rules:
--   Employee        → same-department employees, own manager, HR
--   Department Mgr  → own-department employees, managers, senior manager, HR
--   Senior Manager  → CEO, managers, HR, direct reports
--   HR              → everyone except the CEO
--   CEO             → senior managers only
--
-- Direct rooms are filtered by can_chat(); group membership is validated
-- pairwise at creation. Company Announcements becomes a read-only broadcast
-- room: everyone can read, leadership can post.

-- ---------------------------------------------------------------------------
-- 1. Announcement room kind
-- ---------------------------------------------------------------------------
alter table public.chat_rooms drop constraint if exists chat_rooms_kind_check;
alter table public.chat_rooms
  add constraint chat_rooms_kind_check
  check (kind in ('direct', 'group', 'announcement'));

-- ---------------------------------------------------------------------------
-- 2. Permission functions
-- ---------------------------------------------------------------------------
create or replace function public.can_chat(
  p_peer uuid,
  p_uid uuid default auth.uid()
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
  if p_uid is null or p_peer is null or p_uid = p_peer then
    return false;
  end if;

  select * into v_me from public.profiles where id = p_uid;
  if v_me.id is null then
    return false;
  end if;

  select * into v_peer from public.profiles where id = p_peer;
  if v_peer.id is null then
    return false;
  end if;

  -- The CEO talks only to the senior manager tier.
  if v_me.role = 'CEO' then
    return v_peer.role = 'SENIOR_MANAGER';
  end if;

  if v_peer.role = 'CEO' then
    return v_me.role = 'SENIOR_MANAGER';
  end if;

  -- HR can reach everyone except the CEO (handled above). HR staff are the
  -- ADMIN role plus anyone in the Human Resources department.
  if v_me.role = 'ADMIN' or v_me.department = 'Human Resources' then
    return true;
  end if;

  if v_peer.role = 'ADMIN' or v_peer.department = 'Human Resources' then
    return true;
  end if;

  -- Senior managers can reach managers, HR (above) and their direct reports.
  if v_me.role = 'SENIOR_MANAGER' then
    return v_peer.role in ('SENIOR_MANAGER', 'DEPARTMENT_MANAGER')
      or v_peer.manager_id = v_me.id;
  end if;

  if v_peer.role = 'SENIOR_MANAGER' then
    return v_me.role in ('SENIOR_MANAGER', 'DEPARTMENT_MANAGER')
      or v_me.manager_id = v_peer.id;
  end if;

  -- Department managers can reach their own department and peer managers.
  if v_me.role = 'DEPARTMENT_MANAGER' then
    return v_peer.role = 'DEPARTMENT_MANAGER'
      or (
        v_peer.role = 'EMPLOYEE'
        and (v_peer.department = v_me.department or v_peer.manager_id = v_me.id)
      );
  end if;

  if v_peer.role = 'DEPARTMENT_MANAGER' then
    return v_me.role = 'DEPARTMENT_MANAGER'
      or (
        v_me.role = 'EMPLOYEE'
        and (v_me.department = v_peer.department or v_me.manager_id = v_peer.id)
      );
  end if;

  -- Employees talk to employees in the same department only. Managers and HR
  -- are handled by the branches above.
  if v_me.role = 'EMPLOYEE' and v_peer.role = 'EMPLOYEE' then
    return v_me.department = v_peer.department;
  end if;

  return false;
end;
$$;

create or replace function public.can_post_in_room(
  p_room uuid,
  p_uid uuid default auth.uid()
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select case
      when r.kind = 'announcement' then
        public.is_chat_member(r.id, p_uid)
        and public.user_role(p_uid) in ('ADMIN', 'SENIOR_MANAGER', 'CEO')
      when not public.is_chat_member(r.id, p_uid) then
        false
      when r.kind = 'direct' then
        exists (
          select 1
          from public.chat_room_members peer
          where peer.room_id = r.id
            and peer.user_id <> p_uid
            and public.can_chat(peer.user_id, p_uid)
        )
      else
        true
    end
    from public.chat_rooms r
    where r.id = p_room
  ), false);
$$;

-- ---------------------------------------------------------------------------
-- 3. Chat directory and room creation
-- ---------------------------------------------------------------------------
create or replace function public.chat_colleagues()
returns table (
  id uuid,
  first_name text,
  last_name text,
  avatar_url text,
  department text,
  job_title text,
  role public.app_role
)
language sql
stable
security definer
set search_path = public
as $$
  select
    p.id,
    p.first_name,
    p.last_name,
    p.avatar_url,
    p.department,
    p.position as job_title,
    p.role
  from public.profiles p
  where p.id <> coalesce(auth.uid(), '00000000-0000-0000-0000-000000000000'::uuid)
    and public.can_chat(p.id, auth.uid())
  order by p.first_name, p.last_name;
$$;

create or replace function public.create_chat_room(
  p_member_ids uuid[],
  p_name text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_members uuid[];
  v_count integer;
  v_kind text;
  v_name text := nullif(btrim(coalesce(p_name, '')), '');
  v_room uuid;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;

  -- De-duplicate, drop nulls and never add the creator twice.
  select array_agg(distinct m)
    into v_members
  from unnest(coalesce(p_member_ids, '{}'::uuid[])) as m
  where m is not null and m <> v_uid;

  if coalesce(cardinality(v_members), 0) = 0 then
    raise exception 'Select at least one person' using errcode = '22023';
  end if;

  if cardinality(v_members) <> (
    select count(*) from public.profiles p where p.id = any(v_members)
  ) then
    raise exception 'One or more selected people no longer exist'
      using errcode = '22023';
  end if;

  v_kind := case when cardinality(v_members) = 1 then 'direct' else 'group' end;

  if v_kind = 'direct' then
    if not public.can_chat(v_members[1], v_uid) then
      raise exception 'You cannot start a chat with this person'
        using errcode = '42501';
    end if;

    -- Reuse an existing one-to-one conversation with the same person.
    select r.id
      into v_room
    from public.chat_rooms r
    where r.kind = 'direct'
      and (
        select count(*)
        from public.chat_room_members m
        where m.room_id = r.id
      ) = 2
      and exists (
        select 1 from public.chat_room_members m
        where m.room_id = r.id and m.user_id = v_uid
      )
      and exists (
        select 1 from public.chat_room_members m
        where m.room_id = r.id and m.user_id = v_members[1]
      )
    limit 1;

    if v_room is not null then
      return v_room;
    end if;
  else
    if v_name is null then
      raise exception 'Enter a group name' using errcode = '22023';
    end if;
    if char_length(v_name) > 80 then
      raise exception 'Group name is too long' using errcode = '22023';
    end if;

    -- The creator must be able to chat with every member.
    if exists (
      select 1
      from unnest(v_members) as member
      where not public.can_chat(member, v_uid)
    ) then
      raise exception 'One or more selected people cannot be added to this group'
        using errcode = '42501';
    end if;

    -- Every pair of members must also be allowed to chat.
    if exists (
      select 1
      from unnest(v_members) as a
      cross join unnest(v_members) as b
      where a < b
        and not public.can_chat(a, b)
    ) then
      raise exception 'Some selected people cannot chat with each other'
        using errcode = '42501';
    end if;
  end if;

  insert into public.chat_rooms (name, kind, created_by)
  values (
    case when v_kind = 'group' then v_name else null end,
    v_kind,
    v_uid
  )
  returning id into v_room;

  insert into public.chat_room_members (room_id, user_id)
  select v_room, member
  from unnest(array[v_uid] || v_members) as member
  on conflict do nothing;

  return v_room;
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Conversation list: hide direct rooms the caller is no longer allowed to use
-- ---------------------------------------------------------------------------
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
      and public.can_chat(p.id, me.uid)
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
  where r.kind <> 'direct' or dp.user_id is not null
  order by coalesce(lm.created_at, r.created_at) desc;
$$;

-- ---------------------------------------------------------------------------
-- 5. Message insert policy
-- ---------------------------------------------------------------------------
drop policy if exists chat_messages_insert on public.chat_messages;

create policy chat_messages_insert on public.chat_messages
  for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.can_post_in_room(room_id, auth.uid())
  );

-- ---------------------------------------------------------------------------
-- 6. Clean up rooms that violate the new hierarchy
-- ---------------------------------------------------------------------------
-- CEO ↔ HR and CEO ↔ department-manager direct rooms.
delete from public.chat_rooms r
where r.kind = 'direct'
  and exists (
    select 1
    from public.chat_room_members m
    join public.profiles p on p.id = m.user_id
    where m.room_id = r.id and p.role = 'CEO'
  )
  and exists (
    select 1
    from public.chat_room_members m
    join public.profiles p on p.id = m.user_id
    where m.room_id = r.id
      and (
        p.role = 'ADMIN'
        or p.role = 'DEPARTMENT_MANAGER'
        or p.department = 'Human Resources'
      )
  );

-- The CEO does not belong in the HR Department group.
delete from public.chat_room_members m
using public.chat_rooms r, public.profiles p
where m.room_id = r.id
  and r.kind = 'group'
  and r.name = 'HR Department'
  and m.user_id = p.id
  and p.role = 'CEO';

-- Test room containing employees from different departments.
delete from public.chat_rooms
where kind = 'group'
  and name = 'Phone Greeting Check';

-- Company-wide announcements are broadcast, not employee chat.
update public.chat_rooms
set kind = 'announcement',
    updated_at = now()
where kind = 'group'
  and name = 'Company Announcements';

-- ---------------------------------------------------------------------------
-- 7. Grants
-- ---------------------------------------------------------------------------
revoke all on function public.can_chat(uuid, uuid) from public, anon;
revoke all on function public.can_post_in_room(uuid, uuid) from public, anon;
grant execute on function public.can_chat(uuid, uuid) to authenticated;
grant execute on function public.can_post_in_room(uuid, uuid) to authenticated;
grant execute on function public.chat_colleagues() to authenticated;
grant execute on function public.create_chat_room(uuid[], text) to authenticated;
grant execute on function public.my_chat_rooms() to authenticated;
