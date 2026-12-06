#!/usr/bin/env node
/**
 * Live verification for the 2026-12-07 hierarchy and reports migrations.
 *
 * Run after applying, in order:
 *   20261207090000_app_role_tiers.sql
 *   20261207090100_org_hierarchy.sql
 *   20261207091000_chat_permissions.sql
 *   20261207093000_reports.sql
 *
 * Usage:
 *   node scripts/verify-hierarchy-reports.mjs
 *
 * Uses only the anon key for the checks. If SUPABASE_SERVICE_ROLE_KEY is
 * present, the test rows created here are removed afterwards.
 */
import dotenv from 'dotenv';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';

dotenv.config({ path: fileURLToPath(new URL('../.env', import.meta.url)) });

const SUPABASE_URL = process.env.SUPABASE_URL;
const ANON = process.env.SUPABASE_ANON_KEY;
const SERVICE = process.env.SUPABASE_SERVICE_ROLE_KEY;
const PASSWORD = 'password123';
const STAMP = new Date().toISOString().slice(0, 19);

if (!SUPABASE_URL || !ANON) {
  console.error('Missing SUPABASE_URL / SUPABASE_ANON_KEY in .env');
  process.exit(1);
}

const ACCOUNTS = [
  ['michael@elevatehr.com', 'CEO', null],
  ['sarah@elevatehr.com', 'ADMIN', null],
  ['james@elevatehr.com', 'SENIOR_MANAGER', null],
  ['emily@elevatehr.com', 'DEPARTMENT_MANAGER', 'james@elevatehr.com'],
  ['jessica@elevatehr.com', 'EMPLOYEE', 'james@elevatehr.com'],
  ['david@elevatehr.com', 'EMPLOYEE', 'james@elevatehr.com'],
  ['daniel@elevatehr.com', 'EMPLOYEE', 'james@elevatehr.com'],
  ['robert@elevatehr.com', 'EMPLOYEE', 'james@elevatehr.com'],
  ['ashley@elevatehr.com', 'EMPLOYEE', 'emily@elevatehr.com'],
  ['amanda@elevatehr.com', 'EMPLOYEE', 'sarah@elevatehr.com'],
];

let failures = 0;
let checks = 0;

function pass(label, detail = '') {
  checks += 1;
  console.log(`  ok   ${label}${detail ? ` — ${detail}` : ''}`);
}

function fail(label, detail = '') {
  checks += 1;
  failures += 1;
  console.log(`  FAIL ${label}${detail ? ` — ${detail}` : ''}`);
}

function expect(label, condition, detail = '') {
  condition ? pass(label, detail) : fail(label, detail);
}

function client() {
  return createClient(SUPABASE_URL, ANON, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
}

async function signIn(email) {
  const supabase = client();
  const { error } = await supabase.auth.signInWithPassword({
    email,
    password: PASSWORD,
  });
  if (error) throw new Error(`${email}: ${error.message}`);
  return supabase;
}

async function profileOf(supabase, email) {
  const { data, error } = await supabase.rpc('my_profile');
  if (error) throw new Error(`${email} my_profile: ${error.message}`);
  return data;
}

async function rpc(supabase, name, params) {
  const { data, error } = await supabase.rpc(name, params);
  if (error) throw error;
  return data;
}

async function denied(label, supabase, name, params) {
  const { data, error } = await supabase.rpc(name, params);
  if (!error && (data === null || data === undefined)) {
    fail(label, 'expected an error but the RPC succeeded');
    return;
  }
  if (!error) {
    fail(label, 'expected permission denial');
    return;
  }
  const code = error.code ?? '';
  const message = error.message ?? '';
  const permission =
    code === '42501' ||
    /permission|not allowed|cannot|insufficient/i.test(message);
  expect(label, permission, message);
}

async function main() {
  console.log('Hierarchy and reports live verification');
  console.log(`Project: ${SUPABASE_URL}`);
  console.log('');

  console.log('1. Roles and reporting lines');
  const clients = new Map();
  const profiles = new Map();

  for (const [email, role, managerEmail] of ACCOUNTS) {
    const supabase = await signIn(email);
    clients.set(email, supabase);
    const profile = await profileOf(supabase, email);
    profiles.set(email, profile);

    expect(`${email} role`, profile.role === role, profile.role);

    if (managerEmail) {
      expect(
        `${email} manager`,
        profile.manager_id === profiles.get(managerEmail)?.id,
        profile.manager_id ?? 'null',
      );
    }
  }

  const id = (email) => profiles.get(email).id;
  const ceo = clients.get('michael@elevatehr.com');
  const hr = clients.get('sarah@elevatehr.com');
  const senior = clients.get('james@elevatehr.com');
  const manager = clients.get('emily@elevatehr.com');
  const employee = clients.get('daniel@elevatehr.com');

  console.log('');
  console.log('2. Chat permission matrix');
  const chatMatrix = [
    ['same department employees', employee, 'jessica@elevatehr.com', true],
    ['cross-department employees', employee, 'ashley@elevatehr.com', false],
    ['employee to own manager', employee, 'james@elevatehr.com', true],
    ['employee to CEO', employee, 'michael@elevatehr.com', false],
    ['department manager to own employee', manager, 'ashley@elevatehr.com', true],
    ['CEO to senior manager', ceo, 'james@elevatehr.com', true],
    ['senior manager to CEO', senior, 'michael@elevatehr.com', true],
    ['CEO to HR', ceo, 'sarah@elevatehr.com', false],
    ['HR to employee', hr, 'daniel@elevatehr.com', true],
    ['department manager to CEO', manager, 'michael@elevatehr.com', false],
  ];

  for (const [label, caller, peerEmail, expected] of chatMatrix) {
    try {
      const can = await rpc(caller, 'can_chat', { p_peer: id(peerEmail) });
      expect(`chat: ${label}`, can === expected, String(can));
    } catch (error) {
      fail(`chat: ${label}`, error.message);
    }
  }

  console.log('');
  console.log('3. Attendance history scope');
  const today = new Date();
  const start = new Date(today);
  start.setDate(start.getDate() - 6);
  const iso = (date) => date.toISOString().slice(0, 10);
  const range = { p_start: iso(start), p_end: iso(today) };

  try {
    const rows = await rpc(manager, 'attendance_history', range);
    const departments = new Set(rows.map((row) => row.department));
    expect(
      'department manager only sees Marketing',
      departments.size === 1 && departments.has('Marketing'),
      [...departments].join(', ') || 'none',
    );
  } catch (error) {
    fail('department manager attendance history', error.message);
  }

  try {
    const rows = await rpc(senior, 'attendance_history', range);
    const departments = new Set(rows.map((row) => row.department));
    expect(
      'senior manager sees multiple departments',
      departments.size >= 3,
      [...departments].sort().join(', ') || 'none',
    );
  } catch (error) {
    fail('senior manager attendance history', error.message);
  }

  await denied(
    'employee attendance history denied',
    employee,
    'attendance_history',
    range,
  );

  console.log('');
  console.log('4. Report routing');
  const title = `VERIFY report ${STAMP}`;

  await denied(
    'department manager cannot report to CEO',
    manager,
    'send_report',
    {
      p_title: title,
      p_report_type: 'CUSTOM',
      p_recipient: id('michael@elevatehr.com'),
      p_summary: {},
    },
  );

  await denied(
    'CEO cannot report to department manager',
    ceo,
    'send_report',
    {
      p_title: title,
      p_report_type: 'CUSTOM',
      p_recipient: id('emily@elevatehr.com'),
      p_summary: {},
    },
  );

  await denied(
    'HR cannot report to CEO',
    hr,
    'send_report',
    {
      p_title: title,
      p_report_type: 'CUSTOM',
      p_recipient: id('michael@elevatehr.com'),
      p_summary: {},
    },
  );

  await denied(
    'senior manager cannot send to HR',
    senior,
    'send_report',
    {
      p_title: title,
      p_report_type: 'CUSTOM',
      p_recipient: id('sarah@elevatehr.com'),
      p_summary: {},
    },
  );

  let reportId = null;
  try {
    const report = await rpc(manager, 'send_report', {
      p_title: title,
      p_report_type: 'ATTENDANCE',
      p_recipient: id('james@elevatehr.com'),
      p_summary: {
        metrics: { Present: 2, Absent: 0 },
        columns: ['Name', 'Status'],
        rows: [{ Name: 'Ashley Thomas', Status: 'PRESENT' }],
      },
      p_period_start: iso(start),
      p_period_end: iso(today),
      p_department: 'Marketing',
      p_notes: 'Automated routing check',
    });
    reportId = report.id;
    pass('department manager can report to senior manager', report.id);

    const inbox = await rpc(senior, 'reports_inbox');
    expect(
      'senior manager receives the report',
      inbox.some((row) => row.id === reportId),
      `${inbox.length} inbox rows`,
    );

    await rpc(senior, 'mark_report_read', { p_report_id: reportId });
    const sent = await rpc(manager, 'reports_sent');
    expect(
      'sender sees the report as read',
      sent.some((row) => row.id === reportId && row.status === 'READ'),
    );
  } catch (error) {
    fail('department manager report delivery', error.message);
  }

  console.log('');
  console.log('5. Report requests');
  const requestTitle = `VERIFY request ${STAMP}`;
  let requestId = null;

  await denied(
    'HR cannot request a report',
    hr,
    'request_report',
    {
      p_from: id('james@elevatehr.com'),
      p_title: requestTitle,
    },
  );

  await denied(
    'department manager cannot request from CEO',
    manager,
    'request_report',
    {
      p_from: id('michael@elevatehr.com'),
      p_title: requestTitle,
    },
  );

  try {
    const request = await rpc(manager, 'request_report', {
      p_from: id('james@elevatehr.com'),
      p_title: requestTitle,
      p_notes: 'Automated request check',
    });
    requestId = request.id;
    pass('department manager can request from senior manager', request.id);

    const inbox = await rpc(senior, 'report_requests_inbox');
    expect(
      'senior manager receives the request',
      inbox.some((row) => row.id === requestId),
    );

    await rpc(senior, 'decide_report_request', {
      p_request_id: requestId,
      p_status: 'DECLINED',
    });
    const sent = await rpc(manager, 'report_requests_sent');
    expect(
      'requester sees the declined request',
      sent.some((row) => row.id === requestId && row.status === 'DECLINED'),
    );
  } catch (error) {
    fail('report request flow', error.message);
  }

  if (SERVICE) {
    const admin = createClient(SUPABASE_URL, SERVICE, {
      auth: { persistSession: false },
    });
    if (reportId) await admin.from('reports').delete().eq('id', reportId);
    if (requestId) {
      await admin.from('report_requests').delete().eq('id', requestId);
    }
    await admin.from('reports').delete().like('title', 'VERIFY report %');
    await admin
      .from('report_requests')
      .delete()
      .like('title', 'VERIFY request %');
    await admin
      .from('notifications')
      .delete()
      .like('message', '%VERIFY report %');
    await admin
      .from('notifications')
      .delete()
      .like('message', '%VERIFY request %');
    console.log('');
    console.log('Test rows and notifications cleaned up with the service key.');
  } else {
    console.log('');
    console.log(
      'No SUPABASE_SERVICE_ROLE_KEY: test rows remain. Delete titles starting with VERIFY.',
    );
  }

  console.log('');
  console.log(`${checks - failures}/${checks} checks passed`);
  if (failures > 0) process.exit(1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
