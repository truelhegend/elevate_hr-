-- Elevate HR — chat room creation.
--
-- The initial chat migration deliberately left room creation out: there was no
-- member-selection UI yet. This file adds the two server-side pieces the
-- compose flow needs, without opening direct table writes to clients:
--
--   * chat_colleagues() returns the directory fields the picker needs.
--   * create_chat_room() atomically creates a direct or group room plus its
--     membership rows. It reuses an existing direct room rather than creating
--     duplicates.
--
-- Both functions are SECURITY DEFINER because chat_room_members RLS would
-- otherwise recurse, and clients only receive EXECUTE on the functions — they
-- still cannot insert into chat_rooms/chat_room_members directly.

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
  order by p.first_name, p.last_name;
$$;

revoke all on function public.chat_colleagues() from public, anon;
grant execute on function public.chat_colleagues() to authenticated;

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

revoke all on function public.create_chat_room(uuid[], text) from public, anon;
grant execute on function public.create_chat_room(uuid[], text) to authenticated;
