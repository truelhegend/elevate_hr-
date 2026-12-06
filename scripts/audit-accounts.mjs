#!/usr/bin/env node
/**
 * Live per-account audit.
 *
 * Signs in with every seeded account and exercises the app's data surface:
 * profile, directory, attendance, leave, performance, notifications, chat and
 * the management-only analytics/team RPCs. Prints a matrix per account.
 */
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(ROOT, '.env') });

const url = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
const password = process.env.SEED_PASSWORD || 'password123';

if (!url || !anonKey) {
  console.error('Missing SUPABASE_URL / SUPABASE_ANON_KEY in .env');
  process.exit(1);
}

const ACCOUNTS = [
  { email: 'michael@elevatehr.com', name: 'Michael Brown', role: 'CEO' },
  { email: 'sarah@elevatehr.com', name: 'Sarah Johnson', role: 'ADMIN' },
  { email: 'james@elevatehr.com', name: 'James Wilson', role: 'SENIOR_MANAGER' },
  { email: 'emily@elevatehr.com', name: 'Emily Davis', role: 'DEPARTMENT_MANAGER' },
  { email: 'jessica@elevatehr.com', name: 'Jessica Martinez', role: 'EMPLOYEE' },
  { email: 'david@elevatehr.com', name: 'David Anderson', role: 'EMPLOYEE' },
  { email: 'ashley@elevatehr.com', name: 'Ashley Thomas', role: 'EMPLOYEE' },
  { email: 'robert@elevatehr.com', name: 'Robert Taylor', role: 'EMPLOYEE' },
  { email: 'amanda@elevatehr.com', name: 'Amanda White', role: 'EMPLOYEE' },
  { email: 'daniel@elevatehr.com', name: 'Daniel Harris', role: 'EMPLOYEE' },
];

const MANAGEMENT_RPCS = [
  'analytics_dashboard',
  'analytics_department_rankings',
  'analytics_leave_trends',
  'analytics_absenteeism',
  'analytics_insights',
  'attendance_today',
  'team_availability',
  'performance_team',
  'performance_company',
];

const newClient = () =>
  createClient(url, anonKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

let pass = 0;
let fail = 0;
const failures = [];

function check(scope, name, ok, detail = '') {
  if (ok) {
    pass += 1;
  } else {
    fail += 1;
    failures.push(`${scope}: ${name}${detail ? ` — ${detail}` : ''}`);
    console.log(`  FAIL ${name}${detail ? ` — ${detail}` : ''}`);
  }
}

async function signIn(email) {
  const client = newClient();
  const { data, error } = await client.auth.signInWithPassword({ email, password });
  if (error) throw new Error(`${email}: ${error.message}`);
  return { client, user: data.user, token: data.session?.access_token };
}

console.log(`Live account audit — ${url}\n`);

const results = [];

for (const account of ACCOUNTS) {
  console.log(`\n=== ${account.name} <${account.email}> — ${account.role} ===`);
  const row = { ...account, checks: [], failures: 0 };

  const session = await signIn(account.email);
  check(account.email, 'signs in', Boolean(session.token));
  row.checks.push('sign-in');

  const profile = await session.client.rpc('my_profile');
  check(account.email, 'my_profile', profile.error === null, profile.error?.message);
  if (profile.error === null) {
    check(account.email, 'profile email matches', profile.data?.email === account.email);
    check(account.email, 'profile role matches', profile.data?.role === account.role,
      `${profile.data?.role} != ${account.role}`);
    check(account.email, 'leave balance returned',
      profile.data?.leave_balance && typeof profile.data.leave_balance === 'object');
    row.name = `${profile.data?.first_name ?? ''} ${profile.data?.last_name ?? ''}`.trim() || row.name;
    row.department = profile.data?.department;
    row.position = profile.data?.position;
    row.leaveBalance = profile.data?.leave_balance;
  }

  const directory = await session.client
    .from('profiles')
    .select('id,first_name,last_name,department,position,role');
  check(account.email, 'directory readable', directory.error === null,
    `${(directory.data ?? []).length} rows ${directory.error?.message ?? ''}`);
  row.directoryCount = (directory.data ?? []).length;

  const emailPeek = await session.client
    .from('profiles')
    .select('email')
    .neq('id', session.user.id)
    .limit(1);
  check(account.email, 'other emails hidden', emailPeek.error !== null);

  const ownAtt = await session.client
    .from('attendance')
    .select('id,date,status')
    .eq('user_id', session.user.id)
    .order('date', { ascending: false });
  check(account.email, 'own attendance readable', ownAtt.error === null,
    ownAtt.error?.message);
  row.attendanceRows = (ownAtt.data ?? []).length;

  const attStats = await session.client.rpc('attendance_stats');
  check(account.email, 'attendance_stats', attStats.error === null, attStats.error?.message);
  row.attendanceStats = attStats.data;

  const ownLeave = await session.client
    .from('leave_requests')
    .select('id,status,leave_type,start_date,end_date,total_days')
    .eq('user_id', session.user.id)
    .order('created_at', { ascending: false });
  check(account.email, 'own leave requests readable', ownLeave.error === null,
    ownLeave.error?.message);
  row.leaveRows = (ownLeave.data ?? []).length;
  row.pendingLeave = (ownLeave.data ?? []).filter((r) => r.status === 'PENDING').length;

  const balances = await session.client
    .from('leave_balances')
    .select('leave_type,year,total_days,used_days')
    .eq('user_id', session.user.id);
  check(account.email, 'own leave balances readable', balances.error === null,
    balances.error?.message);
  row.balanceRows = (balances.data ?? []).length;

  const ownPerf = await session.client
    .from('performance')
    .select('month,year,overall_score')
    .eq('user_id', session.user.id);
  check(account.email, 'own performance readable', ownPerf.error === null,
    ownPerf.error?.message);
  row.performanceRows = (ownPerf.data ?? []).length;

  const notifications = await session.client
    .from('notifications')
    .select('id,title,is_read')
    .eq('user_id', session.user.id);
  check(account.email, 'own notifications readable', notifications.error === null,
    notifications.error?.message);
  row.notificationRows = (notifications.data ?? []).length;
  row.unreadNotifications = (notifications.data ?? []).filter((n) => !n.is_read).length;

  const rooms = await session.client.rpc('my_chat_rooms');
  check(account.email, 'my_chat_rooms', rooms.error === null, rooms.error?.message);
  row.chatRooms = (rooms.data ?? []).length;
  row.chatUnread = (rooms.data ?? []).reduce((n, r) => n + (r.unread_count || 0), 0);

  // Cross-user isolation
  const other = ACCOUNTS.find((a) => a.email !== account.email);
  const otherProfileId = await session.client
    .from('profiles')
    .select('id')
    .limit(1)
    .neq('id', session.user.id)
    .single();
  if (otherProfileId.data && otherProfileId.data.id) {
    const otherId = otherProfileId.data.id;
    const otherAtt = await session.client.from('attendance').select('id').eq('user_id', otherId);
    // Management can read the whole team attendance feed by design.
    const management = ['ADMIN', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'CEO'].includes(account.role);
    check(
      account.email,
      management ? 'team attendance visible to management' : 'other attendance hidden',
      management ? (otherAtt.data ?? []).length > 0 : (otherAtt.data ?? []).length === 0,
    );
    const otherLeave = await session.client.from('leave_requests').select('id').eq('user_id', otherId);
    check(account.email, 'other leave hidden', (otherLeave.data ?? []).length === 0);
    const otherNotif = await session.client.from('notifications').select('id').eq('user_id', otherId);
    check(account.email, 'other notifications hidden', (otherNotif.data ?? []).length === 0);
  }

  // Role-gated management RPCs
  const isManagement = ['ADMIN', 'DEPARTMENT_MANAGER', 'SENIOR_MANAGER', 'CEO'].includes(account.role);
  row.managementRpc = {};
  for (const rpc of MANAGEMENT_RPCS) {
    const res = await session.client.rpc(rpc);
    const allowed = res.error === null;
    row.managementRpc[rpc] = allowed ? 'ok' : 'denied';
    if (isManagement) {
      check(account.email, `${rpc} allowed for ${account.role}`, allowed, res.error?.message);
    } else {
      check(account.email, `${rpc} blocked for EMPLOYEE`, !allowed);
    }
  }

  // Baseline read checks for management payloads
  if (isManagement) {
    const dash = await session.client.rpc('analytics_dashboard');
    check(account.email, 'dashboard camelCase fields',
      dash.error === null && typeof dash.data?.totalEmployees === 'number' &&
        'pendingApprovals' in (dash.data ?? {}) && 'attendanceRate' in (dash.data ?? {}),
      dash.error?.message);
    const team = await session.client.rpc('performance_team');
    check(account.email, 'performance_team rows',
      team.error === null && Array.isArray(team.data) &&
        team.data.every((r) => 'userName' in r && 'currentScore' in r));
    const avail = await session.client.rpc('team_availability');
    check(account.email, 'team availability rows',
      avail.error === null && Array.isArray(avail.data) &&
        avail.data.every((r) => 'firstName' in r && 'status' in r));
  }

  results.push(row);
}

console.log(`\n${pass} passed, ${fail} failed`);
if (fail > 0) {
  console.log('\nFailures:');
  for (const f of failures) console.log(`  - ${f}`);
}

console.log('\n--- ACCOUNT MATRIX ---');
for (const r of results) {
  console.log(JSON.stringify({
    name: r.name,
    email: r.email,
    role: r.role,
    department: r.department,
    position: r.position,
    directory: r.directoryCount,
    attendanceRows: r.attendanceRows,
    leaveRows: r.leaveRows,
    pendingLeave: r.pendingLeave,
    balanceRows: r.balanceRows,
    performanceRows: r.performanceRows,
    notifications: r.notificationRows,
    unread: r.unreadNotifications,
    chatRooms: r.chatRooms,
    chatUnread: r.chatUnread,
    attendanceRate: r.attendanceStats?.attendanceRate,
    managementRpc: r.managementRpc,
  }));
}

process.exit(fail === 0 ? 0 : 1);
