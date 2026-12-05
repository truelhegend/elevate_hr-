#!/usr/bin/env node
/**
 * Live verification for the chat compose RPCs.
 *
 * Exercises `chat_colleagues()` and `create_chat_room()` as real signed-in
 * users: direct-room reuse, named group creation, membership visibility,
 * validation errors and RLS isolation. Test rooms and messages are removed
 * with the service-role key afterwards.
 */
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
dotenv.config({ path: path.join(ROOT, '.env') });

const url = process.env.SUPABASE_URL;
const anonKey = process.env.SUPABASE_ANON_KEY;
const serviceKey = process.env.SUPABASE_SERVICE_ROLE_KEY;
const password = process.env.SEED_PASSWORD || 'password123';

if (!url || !anonKey || !serviceKey) {
  console.error('Missing Supabase environment variables in .env');
  process.exit(1);
}

const admin = createClient(url, serviceKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});

let passed = 0;
let failed = 0;

function check(name, condition, detail = '') {
  if (condition) {
    passed += 1;
    console.log(`PASS  ${name}`);
  } else {
    failed += 1;
    console.log(`FAIL  ${name}${detail ? ` — ${detail}` : ''}`);
  }
}

async function signIn(email) {
  const client = createClient(url, anonKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data, error } = await client.auth.signInWithPassword({
    email,
    password,
  });
  if (error) throw new Error(`${email}: ${error.message}`);
  return { client, user: data.user };
}

const michael = await signIn('michael@elevatehr.com');
const sarah = await signIn('sarah@elevatehr.com');
const james = await signIn('james@elevatehr.com');
const jessica = await signIn('jessica@elevatehr.com');

// Colleague directory --------------------------------------------------------
const { data: colleagues, error: colleaguesError } = await michael.client.rpc(
  'chat_colleagues',
);
check(
  'chat_colleagues returns the directory',
  !colleaguesError && Array.isArray(colleagues) && colleagues.length >= 9,
  colleaguesError?.message ?? `got ${colleagues?.length}`,
);
check(
  'the directory excludes the signed-in user',
  !(colleagues ?? []).some((person) => person.id === michael.user.id),
);
const sarahRow = (colleagues ?? []).find(
  (person) => person.id === sarah.user.id,
);
check('directory includes Sarah', Boolean(sarahRow));
check(
  'directory exposes the job title and department',
  Boolean(sarahRow?.job_title) && Boolean(sarahRow?.department),
  JSON.stringify({ job_title: sarahRow?.job_title, department: sarahRow?.department }),
);

// Direct room reuse ----------------------------------------------------------
const { data: beforeRooms } = await sarah.client.rpc('my_chat_rooms');
const existingDirect = (beforeRooms ?? []).find(
  (room) => room.kind === 'direct' && room.name === 'Michael Brown',
);

const { data: directId, error: directError } = await michael.client.rpc(
  'create_chat_room',
  { p_member_ids: [sarah.user.id], p_name: null },
);
check(
  'one-person create returns a room id',
  !directError && typeof directId === 'string' && directId.length === 36,
  directError?.message ?? String(directId),
);
check(
  'an existing direct room is reused',
  directId === existingDirect?.id,
  `expected ${existingDirect?.id}, got ${directId}`,
);

// Named group ----------------------------------------------------------------
const groupName = `Compose Test ${Date.now()}`;
const { data: groupId, error: groupError } = await michael.client.rpc(
  'create_chat_room',
  {
    p_member_ids: [sarah.user.id, james.user.id],
    p_name: groupName,
  },
);
check(
  'a named group is created',
  !groupError && typeof groupId === 'string' && groupId.length === 36,
  groupError?.message ?? String(groupId),
);

const { data: members } = await admin
  .from('chat_room_members')
  .select('user_id')
  .eq('room_id', groupId);
check(
  'the group has the creator and the selected members',
  (members ?? []).length === 3 &&
    [michael.user.id, sarah.user.id, james.user.id].every((id) =>
      (members ?? []).some((row) => row.user_id === id),
    ),
  `got ${(members ?? []).length} members`,
);

const { data: sarahRooms } = await sarah.client.rpc('my_chat_rooms');
const { data: jamesRooms } = await james.client.rpc('my_chat_rooms');
check(
  'a selected member sees the new group',
  (sarahRooms ?? []).some((room) => room.id === groupId && room.name === groupName),
);
check(
  'every selected member sees the new group',
  (jamesRooms ?? []).some((room) => room.id === groupId),
);

// Sending into the new room --------------------------------------------------
const message = `Compose verification ${Date.now()}`;
const { error: sendError } = await sarah.client.from('chat_messages').insert({
  room_id: groupId,
  sender_id: sarah.user.id,
  content: message,
});
check('a selected member can send into the group', !sendError, sendError?.message);
const { data: michaelRooms } = await michael.client.rpc('my_chat_rooms');
check(
  'the group preview shows the new message',
  (michaelRooms ?? []).find((room) => room.id === groupId)?.last_message ===
    message,
);

// Validation -----------------------------------------------------------------
const { error: emptyError } = await michael.client.rpc('create_chat_room', {
  p_member_ids: [],
  p_name: null,
});
check('empty member selection is rejected', Boolean(emptyError), emptyError?.message);

const { error: missingNameError } = await michael.client.rpc(
  'create_chat_room',
  { p_member_ids: [sarah.user.id, james.user.id], p_name: null },
);
check('a group without a name is rejected', Boolean(missingNameError), missingNameError?.message);

const { error: missingPersonError } = await michael.client.rpc(
  'create_chat_room',
  {
    p_member_ids: ['00000000-0000-0000-0000-000000000000'],
    p_name: null,
  },
);
check(
  'an unknown member is rejected',
  Boolean(missingPersonError),
  missingPersonError?.message,
);

// RLS isolation --------------------------------------------------------------
const { data: leaked } = await jessica.client
  .from('chat_messages')
  .select('id')
  .eq('room_id', groupId);
check('a non-member cannot read the new group', (leaked ?? []).length === 0);

const { data: jessicaRooms } = await jessica.client.rpc('my_chat_rooms');
check(
  'a non-member does not see the new group',
  !(jessicaRooms ?? []).some((room) => room.id === groupId),
);

// Cleanup --------------------------------------------------------------------
await admin.from('chat_rooms').delete().eq('id', groupId);
if (directId && directId !== existingDirect?.id) {
  await admin.from('chat_rooms').delete().eq('id', directId);
}

console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
