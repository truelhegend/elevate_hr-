-- Elevate HR — performance RPCs.
-- Current-period aggregation for managers/admins/CEO. Personal scores are read
-- directly from public.performance under RLS.

create or replace function public.performance_team()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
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
        'userName', p.first_name || ' ' || p.last_name,
        'department', p.department,
        'position', p.position,
        'overallScore', perf.overall_score,
        'currentScore', perf.overall_score,
        'attendanceScore', perf.attendance_score,
        'punctualityScore', perf.punctuality_score,
        'productivityScore', perf.productivity_score,
        'complianceScore', perf.compliance_score
      )
      order by perf.overall_score desc
    )
    from public.profiles p
    join public.performance perf
      on perf.user_id = p.id and perf.month = v_month and perf.year = v_year
    where p.role in ('EMPLOYEE', 'MANAGER')
  ), '[]'::jsonb);
end;
$$;

create or replace function public.performance_department(p_department text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
  v_employee_count integer;
  v_average numeric;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*) into v_employee_count
  from public.profiles
  where department = p_department;

  select round(avg(perf.overall_score)) into v_average
  from public.performance perf
  join public.profiles p on p.id = perf.user_id
  where p.department = p_department
    and perf.month = v_month
    and perf.year = v_year;

  return jsonb_build_object(
    'department', p_department,
    'averageScore', coalesce(v_average, 0),
    'employeeCount', v_employee_count
  );
end;
$$;

create or replace function public.performance_company()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_month integer := extract(month from (now() at time zone 'utc'))::integer;
  v_year integer := extract(year from (now() at time zone 'utc'))::integer;
  v_count integer;
  v_overall numeric;
  v_attendance numeric;
  v_productivity numeric;
begin
  if not public.is_management() then
    raise exception 'Insufficient permissions' using errcode = '42501';
  end if;

  select count(*),
         round(avg(overall_score)),
         round(avg(attendance_score)),
         round(avg(productivity_score))
    into v_count, v_overall, v_attendance, v_productivity
  from public.performance
  where month = v_month and year = v_year;

  return jsonb_build_object(
    'averageScore', coalesce(v_overall, 0),
    'totalEmployees', v_count,
    'averageAttendance', coalesce(v_attendance, 0),
    'averageProductivity', coalesce(v_productivity, 0)
  );
end;
$$;

grant execute on function public.performance_team() to authenticated;
grant execute on function public.performance_department(text) to authenticated;
grant execute on function public.performance_company() to authenticated;
