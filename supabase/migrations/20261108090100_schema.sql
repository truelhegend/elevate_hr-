-- Elevate HR — core schema.
-- Every table is owned by the `public` schema and protected by RLS in 20261108090300_rls.sql.

create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  first_name text not null default '',
  last_name text not null default '',
  email text not null,
  employee_id text not null unique,
  avatar_url text,
  department text not null default '',
  position text not null default '',
  role public.app_role not null default 'EMPLOYEE',
  performance_score numeric(5, 2) not null default 0,
  phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists profiles_department_idx on public.profiles (department);
create index if not exists profiles_role_idx on public.profiles (role);

create table if not exists public.attendance (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  date date not null default ((now() at time zone 'utc')::date),
  clock_in timestamptz,
  clock_out timestamptz,
  status public.attendance_status not null default 'PRESENT',
  location text,
  work_hours numeric(5, 2) not null default 0,
  notes text,
  created_at timestamptz not null default now(),
  constraint attendance_user_id_fkey foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint attendance_user_date_key unique (user_id, date)
);

create index if not exists attendance_date_idx on public.attendance (date);
create index if not exists attendance_user_idx on public.attendance (user_id);

create table if not exists public.leave_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  leave_type public.leave_type not null,
  start_date date not null,
  end_date date not null,
  reason text not null,
  document_url text,
  status public.leave_status not null default 'PENDING',
  total_days integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint leave_requests_user_id_fkey foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint leave_requests_date_order check (end_date >= start_date)
);

create index if not exists leave_requests_user_idx on public.leave_requests (user_id);
create index if not exists leave_requests_status_idx on public.leave_requests (status);
create index if not exists leave_requests_start_idx on public.leave_requests (start_date);

create table if not exists public.leave_approvals (
  id uuid primary key default gen_random_uuid(),
  leave_request_id uuid not null,
  approver_id uuid not null,
  status public.approval_status not null default 'PENDING',
  comment text,
  created_at timestamptz not null default now(),
  constraint leave_approvals_request_id_fkey foreign key (leave_request_id) references public.leave_requests (id) on delete cascade,
  constraint leave_approvals_approver_id_fkey foreign key (approver_id) references public.profiles (id) on delete cascade,
  constraint leave_approvals_request_approver_key unique (leave_request_id, approver_id)
);

create index if not exists leave_approvals_approver_idx on public.leave_approvals (approver_id, status);

create table if not exists public.leave_balances (
  user_id uuid not null,
  leave_type public.leave_type not null,
  year integer not null,
  total_days integer not null default 0,
  used_days integer not null default 0,
  constraint leave_balances_pkey primary key (user_id, leave_type, year),
  constraint leave_balances_user_id_fkey foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint leave_balances_used_check check (used_days >= 0),
  constraint leave_balances_total_check check (total_days >= 0)
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  title text not null,
  message text not null,
  type public.notification_type not null default 'SYSTEM',
  is_read boolean not null default false,
  action_route text,
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint notifications_user_id_fkey foreign key (user_id) references public.profiles (id) on delete cascade
);

create index if not exists notifications_user_created_idx on public.notifications (user_id, created_at desc);
create index if not exists notifications_user_unread_idx on public.notifications (user_id) where not is_read;

create table if not exists public.performance (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null,
  month integer not null check (month between 1 and 12),
  year integer not null,
  overall_score numeric(5, 2) not null default 0,
  attendance_score numeric(5, 2) not null default 0,
  punctuality_score numeric(5, 2) not null default 0,
  productivity_score numeric(5, 2) not null default 0,
  compliance_score numeric(5, 2) not null default 0,
  calculated_at timestamptz not null default now(),
  constraint performance_user_id_fkey foreign key (user_id) references public.profiles (id) on delete cascade,
  constraint performance_user_period_key unique (user_id, month, year)
);

create index if not exists performance_period_idx on public.performance (year, month);

-- Keep updated_at honest without trusting the client.
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists profiles_touch_updated_at on public.profiles;

create trigger profiles_touch_updated_at
  before update on public.profiles
  for each row execute function public.touch_updated_at();

drop trigger if exists leave_requests_touch_updated_at on public.leave_requests;

create trigger leave_requests_touch_updated_at
  before update on public.leave_requests
  for each row execute function public.touch_updated_at();
