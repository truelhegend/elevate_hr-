#!/usr/bin/env node
/**
 * Import the Elevate HR demo dataset into a Supabase project.
 *
 * Source: supabase/seed/db.json (the dataset that used to live in backend/db.json).
 *
 * Usage (env vars may also be placed in the repo-root .env):
 *   cd scripts && npm install
 *   SUPABASE_URL=https://xxxx.supabase.co \
 *   SUPABASE_SERVICE_ROLE_KEY=... \
 *   node import-to-supabase.mjs
 *
 * Every seeded account uses SEED_PASSWORD (default: password123). The old
 * bcrypt hashes cannot be imported through the GoTrue admin API, so the demo
 * password is re-applied instead. A real migration would send reset emails.
 *
 * Demo dates in db.json were generated around July 2026. By default the script
 * shifts them so the dashboard shows current data. Pass --keep-dates to import
 * exactly as stored.
 */

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(__dirname, '..');
dotenv.config({ path: path.join(ROOT, '.env') });
const SEED_PATH = path.join(ROOT, 'supabase', 'seed', 'db.json');

const args = new Set(process.argv.slice(2));
const keepDates = args.has('--keep-dates');
const seedPassword = process.env.SEED_PASSWORD || 'password123';

const url = process.env.SUPABASE_URL;
const serviceRoleKey = process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!url || !serviceRoleKey) {
  console.error('Missing SUPABASE_URL or SUPABASE_SERVICE_ROLE_KEY environment variables.');
  process.exit(1);
}

if (!fs.existsSync(SEED_PATH)) {
  console.error(`Seed file not found: ${SEED_PATH}`);
  process.exit(1);
}

const db = JSON.parse(fs.readFileSync(SEED_PATH, 'utf8'));
const supabase = createClient(url, serviceRoleKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});

const DAY_MS = 86_400_000;
const today = new Date();
const todayKey = today.toISOString().slice(0, 10);

const latestAttendance = (db.attendance || [])
  .map((row) => row.date)
  .filter(Boolean)
  .sort()
  .at(-1);

const dayOffset = keepDates || !latestAttendance
  ? 0
  : Math.max(0, Math.round((Date.parse(todayKey) - Date.parse(latestAttendance)) / DAY_MS));

// Balance rows are keyed by year, so shift them with the dates. Otherwise a
// project imported after New Year would have balances for the wrong year.
const yearOffset = keepDates || !latestAttendance
  ? 0
  : today.getUTCFullYear() - Number(latestAttendance.slice(0, 4));

const maxPerformance = (db.performance || []).reduce((best, row) => {
  const index = row.year * 12 + (row.month - 1);
  return index > best ? index : best;
}, -Infinity);

const currentPeriodIndex = today.getUTCFullYear() * 12 + today.getUTCMonth();
const perfMonthOffset = keepDates || !Number.isFinite(maxPerformance)
  ? 0
  : currentPeriodIndex - maxPerformance;

function shiftDate(value) {
  if (!value) return value;
  const parsed = new Date(`${String(value).slice(0, 10)}T00:00:00Z`);
  if (Number.isNaN(parsed.getTime())) return value;
  return new Date(parsed.getTime() + dayOffset * DAY_MS).toISOString().slice(0, 10);
}

function shiftTimestamp(value) {
  if (!value) return value;
  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) return value;
  return new Date(parsed.getTime() + dayOffset * DAY_MS).toISOString();
}

function shiftPeriod(month, year) {
  if (!perfMonthOffset) return { month, year };
  const index = year * 12 + (month - 1) + perfMonthOffset;
  return { year: Math.floor(index / 12), month: (index % 12) + 1 };
}

function chunk(items, size) {
  const out = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}

async function insertChunked(table, rows, { onConflict } = {}) {
  for (const part of chunk(rows, 200)) {
    const query = supabase.from(table).upsert(part, onConflict ? { onConflict } : undefined);
    const { error } = await query;
    if (error) {
      throw new Error(`${table}: ${error.message}${error.details ? ` (${error.details})` : ''}`);
    }
  }
}

async function listAllUsers() {
  const all = [];
  let page = 1;
  const perPage = 100;

  for (;;) {
    const { data, error } = await supabase.auth.admin.listUsers({ page, perPage });
    if (error) throw error;
    all.push(...data.users);
    if (data.users.length < perPage) break;
    page += 1;
  }

  return all;
}

async function ensureAuthUsers() {
  const existing = await listAllUsers();
  const byEmail = new Map(existing.map((user) => [user.email?.toLowerCase(), user]));
  const idMap = new Map();
  const created = [];

  for (const user of db.users || []) {
    const metadata = {
      first_name: user.firstName,
      last_name: user.lastName,
      employee_id: user.employeeId,
      department: user.department,
      position: user.position,
      role: user.role,
      performance_score: user.performanceScore,
      phone: user.phone,
      avatar_url: user.avatarUrl,
    };

    let authUser = byEmail.get(user.email.toLowerCase());

    if (!authUser) {
      const { data, error } = await supabase.auth.admin.createUser({
        email: user.email,
        password: seedPassword,
        email_confirm: true,
        user_metadata: metadata,
      });

      if (error) throw new Error(`create auth user ${user.email}: ${error.message}`);
      authUser = data.user;
      created.push(user.email);
    } else {
      const { error } = await supabase.auth.admin.updateUserById(authUser.id, {
        password: seedPassword,
        user_metadata: metadata,
      });
      if (error) throw new Error(`update auth user ${user.email}: ${error.message}`);
    }

    idMap.set(user.id, authUser.id);
  }

  console.log(`Auth users ready (${created.length} created, ${idMap.size} total).`);
  return idMap;
}

async function main() {
  console.log(`Importing ${SEED_PATH}`);
  console.log(keepDates ? 'Dates: imported exactly as stored.' : `Dates: shifted by ${dayOffset} day(s) to make the demo current.`);

  const idMap = await ensureAuthUsers();
  const mapId = (oldId) => {
    const mapped = idMap.get(oldId);
    if (!mapped) throw new Error(`Unknown user id in seed data: ${oldId}`);
    return mapped;
  };

  const profiles = (db.users || []).map((user) => ({
    id: mapId(user.id),
    first_name: user.firstName,
    last_name: user.lastName,
    email: user.email,
    employee_id: user.employeeId,
    avatar_url: user.avatarUrl,
    department: user.department,
    position: user.position,
    role: user.role,
    performance_score: user.performanceScore ?? 0,
    phone: user.phone,
  }));
  await insertChunked('profiles', profiles, { onConflict: 'id' });
  console.log(`profiles: ${profiles.length}`);

  const attendance = (db.attendance || []).map((row) => ({
    id: row.id,
    user_id: mapId(row.userId),
    date: shiftDate(row.date),
    clock_in: shiftTimestamp(row.clockIn),
    clock_out: shiftTimestamp(row.clockOut),
    status: row.status,
    location: row.location,
    work_hours: row.workHours ?? 0,
    notes: row.notes,
  }));
  await insertChunked('attendance', attendance, { onConflict: 'id' });
  console.log(`attendance: ${attendance.length}`);

  const balances = (db.leave_balances || []).map((row) => ({
    user_id: mapId(row.userId),
    leave_type: row.leaveType,
    year: row.year + yearOffset,
    total_days: row.totalDays,
    used_days: row.usedDays,
  }));
  await insertChunked('leave_balances', balances, {
    onConflict: 'user_id,leave_type,year',
  });
  console.log(`leave_balances: ${balances.length}`);

  const leaveRequests = (db.leave_requests || []).map((row) => ({
    id: row.id,
    user_id: mapId(row.userId),
    leave_type: row.leaveType,
    start_date: shiftDate(row.startDate),
    end_date: shiftDate(row.endDate),
    reason: row.reason,
    document_url: row.documentUrl,
    status: row.status,
    total_days: row.totalDays ?? 0,
    created_at: shiftTimestamp(row.createdAt),
  }));
  await insertChunked('leave_requests', leaveRequests, { onConflict: 'id' });
  console.log(`leave_requests: ${leaveRequests.length}`);

  // The insert trigger routes approvals automatically. Replace those with the
  // exact seeded approvals so the demo state is deterministic.
  for (const request of leaveRequests) {
    const { error } = await supabase
      .from('leave_approvals')
      .delete()
      .eq('leave_request_id', request.id);
    if (error) throw new Error(`clear approvals for ${request.id}: ${error.message}`);
  }

  const approvals = (db.leave_approvals || []).map((row) => ({
    id: row.id,
    leave_request_id: row.leaveRequestId,
    approver_id: mapId(row.approverId),
    status: row.status,
    comment: row.comment,
    created_at: shiftTimestamp(row.createdAt),
  }));
  await insertChunked('leave_approvals', approvals, { onConflict: 'id' });
  console.log(`leave_approvals: ${approvals.length}`);

  // Starter projects may have a legacy `body` column that is NOT NULL. Detect
  // it so the same importer works with both the canonical and legacy schema.
  const { error: bodyProbeError } = await supabase
    .from('notifications')
    .select('body')
    .limit(0);
  const hasLegacyBodyColumn = !bodyProbeError;

  const notifications = (db.notifications || []).map((row) => {
    const payload = {
      id: row.id,
      user_id: mapId(row.userId),
      title: row.title,
      message: row.message,
      type: row.type,
      is_read: row.isRead,
      action_route: row.actionRoute,
      data: row.data ?? {},
      created_at: shiftTimestamp(row.createdAt),
    };
    if (hasLegacyBodyColumn) payload.body = payload.message;
    return payload;
  });
  await insertChunked('notifications', notifications, { onConflict: 'id' });
  console.log(`notifications: ${notifications.length}`);

  const performance = (db.performance || []).map((row) => {
    const period = shiftPeriod(row.month, row.year);
    return {
      id: row.id,
      user_id: mapId(row.userId),
      month: period.month,
      year: period.year,
      overall_score: row.overallScore,
      attendance_score: row.attendanceScore,
      punctuality_score: row.punctualityScore,
      productivity_score: row.productivityScore,
      compliance_score: row.complianceScore,
      calculated_at: shiftTimestamp(row.calculatedAt),
    };
  });
  await insertChunked('performance', performance, { onConflict: 'id' });
  console.log(`performance: ${performance.length}`);

  const expected = {
    profiles: (db.users || []).length,
    attendance: (db.attendance || []).length,
    leave_requests: (db.leave_requests || []).length,
    leave_approvals: (db.leave_approvals || []).length,
    leave_balances: (db.leave_balances || []).length,
    notifications: (db.notifications || []).length,
    performance: (db.performance || []).length,
  };

  let failures = 0;
  for (const [table, wanted] of Object.entries(expected)) {
    const { count, error } = await supabase
      .from(table)
      .select('*', { count: 'exact', head: true });
    if (error) throw new Error(`${table} count: ${error.message}`);
    const ok = count === wanted;
    if (!ok) failures += 1;
    console.log(`${ok ? 'OK  ' : 'FAIL'} ${table}: ${count}/${wanted}`);
  }

  if (failures > 0) {
    throw new Error(`${failures} table(s) did not match the seed row counts.`);
  }

  console.log('\nImport complete.');
  console.log(`Sign in with any seeded email (e.g. sarah@elevatehr.com) and password: ${seedPassword}`);
  console.log('Rotate the seed password before exposing this project publicly.');
}

main().catch((error) => {
  console.error(`Import failed: ${error.message}`);
  process.exit(1);
});
