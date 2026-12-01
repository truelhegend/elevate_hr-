#!/usr/bin/env node
/**
 * Verify the Elevate HR Supabase backend: auth, RLS isolation and business RPCs.
 *
 * Usage (env vars may also be placed in the repo-root .env):
 *   cd scripts && npm install
 *   SUPABASE_URL=https://xxxx.supabase.co \
 *   SUPABASE_ANON_KEY=... \
 *   SUPABASE_SERVICE_ROLE_KEY=... \
 *   node verify-supabase.mjs
 *
 * Run this against a freshly imported project (`npm run import`). The script
 * creates a handful of leave requests, attendance rows and a temporary user,
 * then removes them with the service-role key. The service-role key is required
 * because the positive attendance and balance checks need clean fixtures.
 *
 * Unlike the old Express suite there is no /auth/login, no biometric-secret
 * endpoint and no server-side pagination to test: Supabase Auth issues the
 * tokens, biometrics unlock a stored refresh session, and pagination is a
 * PostgREST range query.
 */

import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(ROOT, '.env') });

const url = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!url || !anonKey || !serviceRoleKey) {
  console.error('Missing SUPABASE_URL, SUPABASE_ANON_KEY or SUPABASE_SERVICE_ROLE_KEY environment variables.');
  process.exit(1);
}

const PASSWORD = process.env.SEED_PASSWORD || 'password123';
const CREDENTIALS = {
  admin: 'sarah@elevatehr.com',
  manager: 'james@elevatehr.com',
  employee: 'jessica@elevatehr.com',
  ceo: 'michael@elevatehr.com',
};

let pass = 0;
let fail = 0;
const failures = [];
const createdRequestIds = [];
const testBalanceRows = [];
const balanceSnapshot = new Map();
let notificationIdsBefore = new Set();
let managerPhoneBefore = null;

const service = createClient(url, serviceRoleKey, {
  auth: { persistSession: false, autoRefreshToken: false },
});

function check(name, ok, detail = '') {
  if (ok) {
    pass += 1;
    console.log(`PASS  ${name}`);
  } else {
    fail += 1;
    failures.push(name);
    console.log(`FAIL  ${name}${detail ? `  (${detail})` : ''}`);
  }
}

function errorText(error) {
  if (!error) return '';
  return `${error.code || ''} ${error.message || ''}`.trim();
}

function isDenied(error) {
  const text = errorText(error).toLowerCase();
  return (
    error?.code === '42501' ||
    error?.code === '42P01' ||
    text.includes('permission denied') ||
    text.includes('row-level security') ||
    text.includes('insufficient permissions') ||
    text.includes('not authorized') ||
    text.includes('cannot review') ||
    text.includes('only edit your own')
  );
}

function newClient() {
  return createClient(url, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

async function signIn(email) {
  const client = newClient();
  const { data, error } = await client.auth.signInWithPassword({ email, password: PASSWORD });
  if (error) throw new Error(`sign in ${email}: ${error.message}`);
  return { client, user: data.user, token: data.session.access_token };
}

// Local (UTC) date helpers. Supabase RPCs compare against UTC dates.
const DAY_MS = 86_400_000;

function nextMonday(offsetDays) {
  const date = new Date(Date.now() + offsetDays * DAY_MS);
  const day = date.getUTCDay();
  const delta = (8 - day) % 7 || 7; // strictly future Monday
  return new Date(date.getTime() + delta * DAY_MS).toISOString().slice(0, 10);
}

function addDays(key, days) {
  return new Date(Date.parse(`${key}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}

function workingDays(startKey, endKey) {
  let count = 0;
  for (let t = Date.parse(`${startKey}T00:00:00Z`); t <= Date.parse(`${endKey}T00:00:00Z`); t += DAY_MS) {
    const day = new Date(t).getUTCDay();
    if (day >= 1 && day <= 5) count += 1;
  }
  return count;
}

async function insertLeave(client, userId, body) {
  const payload = {
    user_id: userId,
    leave_type: body.leaveType || 'Annual',
    start_date: body.startDate,
    end_date: body.endDate,
    reason: body.reason ?? '[verify] automated check',
  };
  return client.from('leave_requests').insert(payload).select('id,status,total_days,start_date,end_date').single();
}

/**
 * Make sure the balance years touched by the future-dated checks exist. Seeded
 * balances only cover the import year, and a request that starts in a year with
 * no balance row is neither validated nor debited. Any rows added here are
 * removed again during cleanup.
 */
async function ensureTestBalances(userIds) {
  const currentYear = new Date().getUTCFullYear();
  const years = [currentYear, currentYear + 1, currentYear + 2];
  const types = [
    ['Annual', 15],
    ['Personal', 5],
    ['Sick', 10],
    ['Emergency', 5],
  ];

  const wanted = [];
  for (const user_id of userIds) {
    for (const year of years) {
      for (const [leave_type, total_days] of types) {
        wanted.push({ user_id, leave_type, year, total_days, used_days: 0 });
      }
    }
  }

  const { data: existing, error } = await service
    .from('leave_balances')
    .select('user_id,leave_type,year')
    .in('user_id', userIds)
    .in('year', years);

  if (error) throw new Error(`read balances: ${error.message}`);

  const have = new Set((existing || []).map((row) => `${row.user_id}|${row.leave_type}|${row.year}`));
  const missing = wanted.filter((row) => !have.has(`${row.user_id}|${row.leave_type}|${row.year}`));

  if (missing.length === 0) return;

  const { error: insertError } = await service.from('leave_balances').insert(missing);
  if (insertError) throw new Error(`seed balances: ${insertError.message}`);

  testBalanceRows.push(...missing.map(({ user_id, leave_type, year }) => ({ user_id, leave_type, year })));
}

/**
 * Record the state that the business tests will mutate so the run can be
 * repeated without drifting the imported demo data.
 */
async function snapshotState(managerId) {
  const { data: balances, error: balanceError } = await service
    .from('leave_balances')
    .select('user_id,leave_type,year,used_days');
  if (balanceError) throw new Error(`snapshot balances: ${balanceError.message}`);
  for (const row of balances || []) {
    balanceSnapshot.set(`${row.user_id}|${row.leave_type}|${row.year}`, row.used_days);
  }

  const { data: notifications, error: notificationError } = await service
    .from('notifications')
    .select('id');
  if (notificationError) throw new Error(`snapshot notifications: ${notificationError.message}`);
  notificationIdsBefore = new Set((notifications || []).map((row) => row.id));

  const { data: profile, error: profileError } = await service
    .from('profiles')
    .select('phone')
    .eq('id', managerId)
    .single();
  if (profileError) throw new Error(`snapshot manager profile: ${profileError.message}`);
  managerPhoneBefore = profile.phone;

  console.log(`Snapshot: ${balanceSnapshot.size} balances, ${notificationIdsBefore.size} notifications.`);
}

/** Undo the balance debits, test notifications and profile edit. */
async function restoreState(managerId) {
  for (const [key, used_days] of balanceSnapshot) {
    const [user_id, leave_type, year] = key.split('|');
    const { error } = await service
      .from('leave_balances')
      .update({ used_days })
      .match({ user_id, leave_type, year: Number(year) });
    if (error) console.warn(`Cleanup warning (restore balance ${key}): ${error.message}`);
  }

  const { data: current, error } = await service.from('notifications').select('id');
  if (error) {
    console.warn(`Cleanup warning (list notifications): ${error.message}`);
  } else {
    const created = (current || []).map((row) => row.id).filter((id) => !notificationIdsBefore.has(id));
    for (let i = 0; i < created.length; i += 100) {
      const { error: deleteError } = await service
        .from('notifications')
        .delete()
        .in('id', created.slice(i, i + 100));
      if (deleteError) console.warn(`Cleanup warning (delete notifications): ${deleteError.message}`);
    }
  }

  const { error: phoneError } = await service
    .from('profiles')
    .update({ phone: managerPhoneBefore })
    .eq('id', managerId);
  if (phoneError) console.warn(`Cleanup warning (restore phone): ${phoneError.message}`);
}

async function main() {
  console.log(`Verifying ${url}\n`);

  // --- Authentication -------------------------------------------------------
  const admin = await signIn(CREDENTIALS.admin);
  const manager = await signIn(CREDENTIALS.manager);
  const employee = await signIn(CREDENTIALS.employee);
  const ceo = await signIn(CREDENTIALS.ceo);

  await snapshotState(manager.user.id);

  check('seeded users can sign in with Supabase Auth', [admin, manager, employee, ceo].every((s) => s.token));
  check('sign-in normalizes email case', (await newClient().auth.signInWithPassword({
    email: CREDENTIALS.admin.toUpperCase(),
    password: PASSWORD,
  })).error === null);

  const badLogin = await newClient().auth.signInWithPassword({
    email: CREDENTIALS.admin,
    password: 'not-the-password',
  });
  check('wrong password is rejected', badLogin.error?.message?.toLowerCase().includes('invalid') ?? false);

  // --- RLS: profile isolation ----------------------------------------------
  const anonRead = await newClient().from('profiles').select('id').limit(1);
  check('anonymous client cannot read profiles', anonRead.error !== null);

  const empSeesCeo = await employee.client.from('profiles').select('id').eq('id', ceo.user.id);
  check('employee can read a coworker directory row', empSeesCeo.error === null && (empSeesCeo.data || []).length === 1);

  const empSeesCeoEmail = await employee.client.from('profiles').select('email').eq('id', ceo.user.id);
  check('employee cannot read another user\'s email through profiles', empSeesCeoEmail.error !== null);

  const empDirectory = await employee.client
    .from('profiles')
    .select('id,first_name,last_name,department,position,role');
  check('employee can read the directory columns for coworkers', (empDirectory.data || []).length >= 9);

  const empEmail = await employee.client.from('profiles').select('email').eq('id', employee.user.id);
  check('email column is not exposed through profiles', empEmail.error !== null);

  const mgrDirectory = await manager.client.from('profiles').select('id').limit(100);
  check('manager can list the directory', mgrDirectory.error === null && (mgrDirectory.data || []).length >= 9);

  const myProfile = await employee.client.rpc('my_profile');
  check(
    'my_profile returns own email, phone and leave balance',
    myProfile.error === null &&
      myProfile.data?.email === CREDENTIALS.employee &&
      typeof myProfile.data?.phone === 'string' &&
      typeof myProfile.data?.leave_balance === 'object',
    errorText(myProfile.error),
  );

  const empCannotEditOther = await employee.client.rpc('update_profile', {
    p_user_id: ceo.user.id,
    p_position: 'Hacked',
  });
  check('employee cannot edit another profile', empCannotEditOther.error !== null && isDenied(empCannotEditOther.error));

  const mgrCannotEditCeo = await manager.client.rpc('update_profile', {
    p_user_id: ceo.user.id,
    p_position: 'Hacked',
  });
  check('manager cannot edit the CEO profile', mgrCannotEditCeo.error !== null && isDenied(mgrCannotEditCeo.error));

  const selfEdit = await manager.client.rpc('update_profile', { p_phone: '+1-555-9999' });
  check('manager can edit their own profile', selfEdit.error === null && selfEdit.data?.phone === '+1-555-9999');

  const directProfileWrite = await employee.client
    .from('profiles')
    .update({ role: 'ADMIN' })
    .eq('id', employee.user.id);
  check('role escalation through a direct profile update is denied', directProfileWrite.error !== null);

  // --- RLS: per-user tables -------------------------------------------------
  const empSeesOtherAttendance = await employee.client
    .from('attendance')
    .select('id')
    .eq('user_id', ceo.user.id);
  check('employee cannot read another user\'s attendance', (empSeesOtherAttendance.data || []).length === 0);

  const empSeesOtherLeave = await employee.client
    .from('leave_requests')
    .select('id')
    .eq('user_id', ceo.user.id);
  check('employee cannot read another user\'s leave requests', (empSeesOtherLeave.data || []).length === 0);

  const empSeesOtherBalance = await employee.client
    .from('leave_balances')
    .select('*')
    .eq('user_id', ceo.user.id);
  check('employee cannot read another user\'s leave balance', (empSeesOtherBalance.data || []).length === 0);

  const empSeesOtherPerformance = await employee.client
    .from('performance')
    .select('*')
    .eq('user_id', ceo.user.id);
  check('employee cannot read another user\'s performance', (empSeesOtherPerformance.data || []).length === 0);

  const empSeesOtherNotifications = await employee.client
    .from('notifications')
    .select('id')
    .eq('user_id', ceo.user.id);
  check('employee cannot read another user\'s notifications', (empSeesOtherNotifications.data || []).length === 0);

  const empSeesOwnPerformance = await employee.client
    .from('performance')
    .select('month,year,overall_score')
    .eq('user_id', employee.user.id);
  check('employee can read their own performance', empSeesOwnPerformance.error === null);

  const directLeaveWrite = await employee.client
    .from('leave_requests')
    .update({ status: 'APPROVED' })
    .eq('user_id', employee.user.id);
  check('direct leave status write is denied', directLeaveWrite.error !== null);

  await ensureTestBalances([employee.user.id, manager.user.id, admin.user.id]);

  const forgedForCeo = await insertLeave(employee.client, ceo.user.id, {
    leaveType: 'Annual',
    startDate: nextMonday(61),
    endDate: nextMonday(61),
  });
  check('employee cannot create leave for another user', forgedForCeo.error !== null);

  // --- Management-only RPCs -------------------------------------------------
  for (const [name, rpc] of [
    ['analytics_dashboard', 'analytics_dashboard'],
    ['analytics_department_rankings', 'analytics_department_rankings'],
    ['analytics_leave_trends', 'analytics_leave_trends'],
    ['analytics_absenteeism', 'analytics_absenteeism'],
    ['analytics_insights', 'analytics_insights'],
    ['attendance_today', 'attendance_today'],
    ['team_availability', 'team_availability'],
    ['performance_team', 'performance_team'],
    ['performance_company', 'performance_company'],
  ]) {
    const result = await employee.client.rpc(rpc);
    check(`employee blocked from ${name}()`, result.error !== null && isDenied(result.error));
  }

  const dashboard = await manager.client.rpc('analytics_dashboard');
  check(
    'manager can read dashboard analytics',
    dashboard.error === null &&
      typeof dashboard.data?.totalEmployees === 'number' &&
      'pendingApprovals' in dashboard.data &&
      'attendanceRate' in dashboard.data,
    errorText(dashboard.error),
  );

  const rankings = await manager.client.rpc('analytics_department_rankings');
  check(
    'department rankings use camelCase keys',
    rankings.error === null &&
      Array.isArray(rankings.data) &&
      rankings.data.every((row) => 'averageScore' in row && 'employeeCount' in row && 'department' in row),
    errorText(rankings.error),
  );

  const trends = await manager.client.rpc('analytics_leave_trends', { p_months: 3 });
  check(
    'leave trends return the requested number of months',
    trends.error === null && Array.isArray(trends.data) && trends.data.length === 3,
    errorText(trends.error),
  );

  const absenteeism = await manager.client.rpc('analytics_absenteeism');
  check(
    'absenteeism is computed from expected working days',
    absenteeism.error === null &&
      typeof absenteeism.data?.absenteeismRate === 'number' &&
      typeof absenteeism.data?.expectedDays === 'number',
    errorText(absenteeism.error),
  );

  const insights = await ceo.client.rpc('analytics_insights');
  check(
    'CEO can read company insights',
    insights.error === null &&
      typeof insights.data?.averagePerformance === 'number' &&
      Array.isArray(insights.data?.topDepartments),
    errorText(insights.error),
  );

  const company = await manager.client.rpc('performance_company');
  check(
    'performance_company returns a company summary',
    company.error === null && 'averageScore' in company.data,
    errorText(company.error),
  );

  const teamPerformance = await manager.client.rpc('performance_team');
  check(
    'performance_team returns scored employees',
    teamPerformance.error === null &&
      Array.isArray(teamPerformance.data) &&
      teamPerformance.data.every((row) => 'currentScore' in row && 'userName' in row),
    errorText(teamPerformance.error),
  );

  // --- Leave validation -----------------------------------------------------
  const pastLeave = await insertLeave(employee.client, employee.user.id, {
    startDate: '2020-01-01',
    endDate: '2020-01-02',
  });
  check('leave starting in the past is rejected', pastLeave.error !== null);

  // The Monday after the chosen offset, then step to its Saturday.
  const saturday = addDays(nextMonday(70), 5);
  const weekendOnly = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Annual',
    startDate: saturday,
    endDate: addDays(saturday, 1),
  });
  check('weekend-only leave is rejected', weekendOnly.error !== null, errorText(weekendOnly.error));

  const emptyReason = await employee.client.from('leave_requests').insert({
    user_id: employee.user.id,
    leave_type: 'Annual',
    start_date: nextMonday(72),
    end_date: nextMonday(72),
    reason: '   ',
  }).select('id');
  if (!emptyReason.error && emptyReason.data?.[0]) createdRequestIds.push(emptyReason.data[0].id);
  check('blank reason is rejected', emptyReason.error !== null);

  const badType = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Holiday',
    startDate: nextMonday(73),
    endDate: nextMonday(73),
  });
  check('unknown leave type is rejected', badType.error !== null);

  // Friday -> Monday must count two working days.
  const friday = (() => {
    let key = nextMonday(74);
    while (new Date(`${key}T00:00:00Z`).getUTCDay() !== 5) key = addDays(key, 1);
    return key;
  })();
  const longWeekend = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Annual',
    startDate: friday,
    endDate: addDays(friday, 3),
    reason: '[verify] Friday to Monday',
  });
  if (!longWeekend.error) createdRequestIds.push(longWeekend.data.id);
  check(
    'Friday-to-Monday leave counts two working days',
    longWeekend.error === null && longWeekend.data?.total_days === 2,
    `${longWeekend.data?.total_days} ${errorText(longWeekend.error)}`,
  );

  const overlap = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Annual',
    startDate: addDays(friday, 3),
    endDate: addDays(friday, 4),
    reason: '[verify] overlap',
  });
  check('overlapping pending leave is rejected', overlap.error !== null);

  // Seeded balances cover the import year only. Ask for a span that is clearly
  // longer than the 15-day Annual allowance seeded for the test years.
  const longStart = nextMonday(90);
  const tooLongEnd = addDays(longStart, 90);
  const tooLong = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Annual',
    startDate: longStart,
    endDate: tooLongEnd,
    reason: '[verify] exceeds balance',
  });
  check('leave longer than the remaining balance is rejected', tooLong.error !== null, errorText(tooLong.error));

  // --- Cancel clears the approval queue ------------------------------------
  const cancelStart = nextMonday(110);
  const toCancel = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Personal',
    startDate: cancelStart,
    endDate: cancelStart,
    reason: '[verify] cancel me',
  });
  if (!toCancel.error) createdRequestIds.push(toCancel.data.id);
  check('employee can create a valid leave request', toCancel.error === null, errorText(toCancel.error));

  const cancel = await employee.client.rpc('cancel_leave', { p_request_id: toCancel.data?.id });
  check(
    'employee can cancel their own pending request',
    cancel.error === null && cancel.data?.status === 'CANCELLED',
    errorText(cancel.error),
  );

  const pendingAfterCancel = await manager.client
    .from('leave_approvals')
    .select('status')
    .eq('leave_request_id', toCancel.data?.id);
  check(
    'cancelling closes pending approvals',
    pendingAfterCancel.error === null &&
      (pendingAfterCancel.data || []).every((row) => row.status !== 'PENDING'),
  );

  const otherCancel = await manager.client.rpc('cancel_leave', { p_request_id: toCancel.data?.id });
  check('another user cannot cancel your request', otherCancel.error !== null);

  // --- Approve flow: balance debit + notification ---------------------------
  const approveStart = nextMonday(120);
  const approvalDays = workingDays(approveStart, addDays(approveStart, 1));
  const toApprove = await insertLeave(employee.client, employee.user.id, {
    leaveType: 'Annual',
    startDate: approveStart,
    endDate: addDays(approveStart, 1),
    reason: '[verify] approve me',
  });
  if (!toApprove.error) createdRequestIds.push(toApprove.data.id);

  const approveYear = new Date(`${approveStart}T00:00:00Z`).getUTCFullYear();
  const balanceKey = { user_id: employee.user.id, leave_type: 'Annual', year: approveYear };

  const beforeApproval = await employee.client
    .from('leave_balances')
    .select('used_days')
    .match(balanceKey)
    .single();
  if (beforeApproval.error) throw new Error(`read balance: ${beforeApproval.error.message}`);

  const approve = await manager.client.rpc('approve_leave', {
    p_request_id: toApprove.data?.id,
    p_comment: 'Enjoy',
  });
  check(
    'assigned manager can approve a request',
    approve.error === null && approve.data?.status === 'APPROVED',
    errorText(approve.error),
  );

  const afterApproval = await employee.client
    .from('leave_balances')
    .select('used_days')
    .match(balanceKey)
    .single();
  if (afterApproval.error) throw new Error(`read balance: ${afterApproval.error.message}`);

  const debited = afterApproval.data.used_days - beforeApproval.data.used_days;
  check(
    'approval debits the leave balance',
    debited === approvalDays,
    `used days ${beforeApproval.data.used_days} -> ${afterApproval.data.used_days}, expected +${approvalDays}`,
  );

  check(
    'double approval is rejected',
    (await manager.client.rpc('approve_leave', { p_request_id: toApprove.data?.id })).error !== null,
  );
  check(
    'rejecting an approved request is rejected',
    (await manager.client.rpc('reject_leave', { p_request_id: toApprove.data?.id })).error !== null,
  );

  const approvalNotification = await employee.client
    .from('notifications')
    .select('title,type,action_route')
    .eq('user_id', employee.user.id)
    .eq('title', 'Leave Request Approved')
    .limit(1);
  check(
    'approval creates an employee notification',
    approvalNotification.error === null && (approvalNotification.data || []).length === 1,
  );

  const readNotification = await employee.client
    .from('notifications')
    .update({ is_read: true })
    .eq('user_id', employee.user.id)
    .select('id,is_read')
    .limit(1);
  check(
    'employee can mark their own notification read',
    readNotification.error === null && (readNotification.data || []).every((row) => row.is_read === true),
    errorText(readNotification.error),
  );

  // --- Approver routing and self-approval -----------------------------------
  const managerStart = nextMonday(130);
  const managerLeave = await insertLeave(manager.client, manager.user.id, {
    leaveType: 'Annual',
    startDate: managerStart,
    endDate: managerStart,
    reason: '[verify] manager leave',
  });
  if (!managerLeave.error) createdRequestIds.push(managerLeave.data.id);

  const managerApprovers = await manager.client
    .from('leave_approvals')
    .select('approver_id')
    .eq('leave_request_id', managerLeave.data?.id);
  const approverIds = (managerApprovers.data || []).map((row) => row.approver_id);
  check(
    'manager leave is routed to somebody else',
    managerLeave.error === null && approverIds.length > 0 && !approverIds.includes(manager.user.id),
    JSON.stringify(approverIds),
  );
  check(
    'manager cannot approve their own leave',
    (await manager.client.rpc('approve_leave', { p_request_id: managerLeave.data?.id })).error !== null,
  );
  // James is the only Engineering manager, so routing falls through to the admin.
  check(
    'admin can approve a manager request',
    approverIds.includes(admin.user.id) &&
      (await admin.client.rpc('approve_leave', { p_request_id: managerLeave.data?.id })).error === null,
  );

  // HR has no manager: Sarah's request must route to the CEO, not to herself.
  const hrStart = nextMonday(140);
  const hrLeave = await insertLeave(admin.client, admin.user.id, {
    leaveType: 'Annual',
    startDate: hrStart,
    endDate: hrStart,
    reason: '[verify] HR leave',
  });
  if (!hrLeave.error) createdRequestIds.push(hrLeave.data.id);

  const hrApprovers = await admin.client
    .from('leave_approvals')
    .select('approver_id')
    .eq('leave_request_id', hrLeave.data?.id);
  const hrApproverIds = (hrApprovers.data || []).map((row) => row.approver_id);
  check(
    'HR request with no manager/admin routes to the CEO',
    hrApproverIds.includes(ceo.user.id) && !hrApproverIds.includes(admin.user.id),
    JSON.stringify(hrApproverIds),
  );
  check(
    'admin cannot approve their own request',
    (await admin.client.rpc('approve_leave', { p_request_id: hrLeave.data?.id })).error !== null,
  );
  check(
    'CEO can approve the orphaned request',
    (await ceo.client.rpc('approve_leave', { p_request_id: hrLeave.data?.id })).error === null,
  );

  // --- Attendance RPCs ------------------------------------------------------
  // Seeded users already have a completed attendance row for today (the import
  // rebases the newest day onto today). Use a throwaway user so the positive
  // clock-in/clock-out path starts from a clean slate.
  const suffix = Date.now();
  const tempEmail = `verify-attendance-${suffix}@elevatehr.com`;
  const tempUser = await service.auth.admin.createUser({
    email: tempEmail,
    password: PASSWORD,
    email_confirm: true,
    user_metadata: {
      first_name: 'Verify',
      last_name: 'Attendance',
      employee_id: `VERIFY${suffix}`,
      department: 'Engineering',
      position: 'Verification',
      role: 'EMPLOYEE',
    },
  });
  if (tempUser.error) throw new Error(`create temp user: ${tempUser.error.message}`);

  const attendee = await signIn(tempEmail);

  const remote = await attendee.client.rpc('mark_remote');
  check(
    'mark_remote records today as remote',
    remote.error === null && remote.data?.status === 'REMOTE',
    errorText(remote.error),
  );

  const stats = await attendee.client.rpc('attendance_stats');
  check(
    'attendance_stats exposes remote days and a rate',
    stats.error === null &&
      stats.data?.remoteDays >= 1 &&
      typeof stats.data?.attendanceRate === 'number',
    errorText(stats.error),
  );

  check(
    'clocking in twice on the same day is rejected',
    (await attendee.client.rpc('clock_in')).error !== null,
  );

  check(
    'clock-out works after clock-in',
    (await attendee.client.rpc('clock_out')).error === null,
  );
  check(
    'clocking out twice is rejected',
    (await attendee.client.rpc('clock_out')).error !== null,
  );

  const today = await manager.client.rpc('attendance_today');
  check(
    'manager sees today\'s attendance with camelCase fields',
    today.error === null &&
      Array.isArray(today.data) &&
      today.data.every((row) => 'userId' in row && 'userName' in row && 'clockIn' in row),
    errorText(today.error),
  );

  const availability = await manager.client.rpc('team_availability');
  check(
    'team availability lists employees with a status',
    availability.error === null &&
      Array.isArray(availability.data) &&
      availability.data.length >= 6 &&
      availability.data.every((row) => 'status' in row && 'firstName' in row),
    errorText(availability.error),
  );

  // --- Pagination is a range query now --------------------------------------
  const page = await manager.client
    .from('profiles')
    .select('id')
    .order('first_name')
    .range(0, 4);
  check('PostgREST range queries page the directory', page.error === null && (page.data || []).length === 5);

  // --- Cleanup --------------------------------------------------------------
  if (createdRequestIds.length > 0) {
    const { error } = await service.from('leave_requests').delete().in('id', createdRequestIds);
    if (error) console.warn(`Cleanup warning (leave requests): ${error.message}`);
  }

  for (const key of testBalanceRows) {
    const { error } = await service.from('leave_balances').delete().match(key);
    if (error) console.warn(`Cleanup warning (balance): ${error.message}`);
  }

  await restoreState(manager.user.id);

  if (tempUser.data?.user?.id) {
    const { error } = await service.auth.admin.deleteUser(tempUser.data.user.id);
    if (error) console.warn(`Cleanup warning (temp user): ${error.message}`);
  }

  console.log(`\n${pass} passed, ${fail} failed`);
  if (fail > 0) {
    console.log(`Failures: ${failures.join(' | ')}`);
    process.exit(1);
  }
}

main().catch((error) => {
  console.error(`Verification harness error: ${error.message}`);
  process.exit(2);
});
