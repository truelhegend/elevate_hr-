-- Elevate HR — profile RPCs.
-- The profiles table only exposes directory columns to clients. Email, phone and
-- leave balances for the caller are returned by my_profile(); profile edits go
-- through update_profile() so role/performance cannot be self-assigned.

create or replace function public.my_profile()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_profile public.profiles;
  v_balances jsonb;
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  select * into v_profile from public.profiles where id = v_uid;
  if not found then
    raise exception 'Profile not found' using errcode = 'P0002';
  end if;

  select coalesce(
    jsonb_object_agg(leave_type::text, greatest(total_days - used_days, 0)),
    '{}'::jsonb
  )
  into v_balances
  from public.leave_balances
  where user_id = v_uid
    and year = extract(year from (now() at time zone 'utc'))::integer;

  return to_jsonb(v_profile) || jsonb_build_object('leave_balance', v_balances);
end;
$$;

create or replace function public.update_profile(
  p_user_id uuid default null,
  p_first_name text default null,
  p_last_name text default null,
  p_phone text default null,
  p_position text default null,
  p_avatar_url text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_target uuid := coalesce(p_user_id, auth.uid());
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '42501';
  end if;

  -- Managers may edit only their own profile; admins may edit anyone.
  if v_target <> v_uid and public.user_role(v_uid) <> 'ADMIN' then
    raise exception 'You can only edit your own profile' using errcode = '42501';
  end if;

  update public.profiles
  set first_name = coalesce(nullif(btrim(p_first_name), ''), first_name),
      last_name = coalesce(nullif(btrim(p_last_name), ''), last_name),
      phone = case when p_phone is null then phone else p_phone end,
      position = coalesce(nullif(btrim(p_position), ''), position),
      avatar_url = case when p_avatar_url is null then avatar_url else p_avatar_url end,
      updated_at = now()
  where id = v_target;

  if not found then
    raise exception 'User not found' using errcode = 'P0002';
  end if;

  return public.my_profile();
end;
$$;

-- Names/titles for chat, pickers and other directory UI. Deliberately excludes
-- email, phone and performance.
create or replace function public.profile_directory()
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
        'id', p.id,
        'first_name', p.first_name,
        'last_name', p.last_name,
        'avatar_url', p.avatar_url,
        'department', p.department,
        'position', p.position,
        'role', p.role
      )
      order by p.first_name, p.last_name
    )
    from public.profiles p
  ), '[]'::jsonb);
end;
$$;

grant execute on function public.my_profile() to authenticated;
grant execute on function public.update_profile(uuid, text, text, text, text, text) to authenticated;
grant execute on function public.profile_directory() to authenticated;
