#!/usr/bin/env node
/**
 * One-off live verification for the Supabase chat migration.
 *
 * Signs in as seeded demo users, exercises the chat RPC and RLS, sends test
 * messages, checks Realtime delivery, then removes the test rows with the
 * service-role key.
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

const sarah = await signIn('sarah@elevatehr.com');
const michael = await signIn('michael@elevatehr.com');
const jessica = await signIn('jessica@elevatehr.com');

// Room listing ---------------------------------------------------------------
const { data: sarahRooms, error: roomsError } = await sarah.client.rpc(
  'my_chat_rooms',
);
check(
  'my_chat_rooms returns seeded rooms',
  !roomsError && Array.isArray(sarahRooms) && sarahRooms.length >= 4,
  roomsError?.message,
);
check(
  'room list has no duplicates',
  new Set((sarahRooms ?? []).map((room) => room.id)).size ===
    (sarahRooms ?? []).length,
);
check(
  'direct room resolves the other member name',
  (sarahRooms ?? []).some(
    (room) => room.kind === 'direct' && room.name === 'Michael Brown',
  ),
);
check(
  'group room is present',
  (sarahRooms ?? []).some(
    (room) => room.kind === 'group' && room.name === 'Engineering Team',
  ),
);

const direct = (sarahRooms ?? []).find(
  (room) => room.kind === 'direct' && room.name === 'Michael Brown',
);
check('Sarah/Michael direct room found', Boolean(direct));
if (!direct) {
  console.log('\nCannot continue without the direct room.');
  process.exit(1);
}

// Reading messages -----------------------------------------------------------
const { data: seedMessages, error: messagesError } = await sarah.client
  .from('chat_messages')
  .select('id, sender_id, content, created_at, profiles(first_name, last_name)')
  .eq('room_id', direct.id)
  .order('created_at', { ascending: true });
check(
  'seeded messages are readable with sender profiles',
  !messagesError && (seedMessages ?? []).length === 4,
  messagesError?.message ?? `got ${seedMessages?.length}`,
);

// Sending --------------------------------------------------------------------
const content = `Verification ${Date.now()}`;
const { data: sent, error: sendError } = await sarah.client
  .from('chat_messages')
  .insert({ room_id: direct.id, sender_id: sarah.user.id, content })
  .select('id, content')
  .single();
check(
  'a member can send a message',
  !sendError && sent?.content === content,
  sendError?.message,
);

const { data: michaelRooms } = await michael.client.rpc('my_chat_rooms');
const michaelDirect = (michaelRooms ?? []).find(
  (room) => room.id === direct.id,
);
check('the other member sees the new message', michaelDirect?.last_message === content);
check('unread count increments for the recipient', michaelDirect?.unread_count >= 1);

await michael.client
  .from('chat_room_members')
  .update({ last_read_at: new Date().toISOString() })
  .eq('room_id', direct.id)
  .eq('user_id', michael.user.id);
const { data: michaelRoomsAfterRead } = await michael.client.rpc('my_chat_rooms');
check(
  'marking a room read clears its unread count',
  (michaelRoomsAfterRead ?? []).find((room) => room.id === direct.id)
    ?.unread_count === 0,
);

// RLS isolation --------------------------------------------------------------
const { data: leaked, error: leakError } = await jessica.client
  .from('chat_messages')
  .select('id')
  .eq('room_id', direct.id);
check(
  'a non-member cannot read direct messages',
  !leakError && (leaked ?? []).length === 0,
  leakError?.message,
);

const { data: jessicaRooms } = await jessica.client.rpc('my_chat_rooms');
check(
  'a non-member does not see the direct room',
  !(jessicaRooms ?? []).some((room) => room.id === direct.id),
);

const { error: outsiderSendError } = await jessica.client
  .from('chat_messages')
  .insert({
    room_id: direct.id,
    sender_id: jessica.user.id,
    content: 'blocked outsider',
  });
check('a non-member cannot send into the room', Boolean(outsiderSendError));

const { error: spoofError } = await sarah.client.from('chat_messages').insert({
  room_id: direct.id,
  sender_id: michael.user.id,
  content: 'spoofed sender',
});
check('a member cannot spoof another sender', Boolean(spoofError));

// Realtime -------------------------------------------------------------------
let realtimeChannel;
const realtimeContent = `Realtime ${Date.now()}`;
const realtimeReceived = new Promise((resolve) => {
  realtimeChannel = sarah.client
    .channel(`verify-chat-${Date.now()}`)
    .on(
      'postgres_changes',
      {
        event: 'INSERT',
        schema: 'public',
        table: 'chat_messages',
        filter: `room_id=eq.${direct.id}`,
      },
      (payload) => resolve(payload.new?.content ?? null),
    )
    .subscribe(async (status) => {
      if (status !== 'SUBSCRIBED') return;
      // Give the server-side subscription a moment to be fully registered
      // before inserting; the acknowledgement and replication stream can race.
      await new Promise((resolve) => setTimeout(resolve, 500));
      await michael.client.from('chat_messages').insert({
        room_id: direct.id,
        sender_id: michael.user.id,
        content: realtimeContent,
      });
    });
});

const realtimeResult = await Promise.race([
  realtimeReceived,
  new Promise((resolve) => setTimeout(() => resolve(null), 12000)),
]);
check('Realtime delivers a new chat message', realtimeResult === realtimeContent);

if (realtimeChannel) await sarah.client.removeChannel(realtimeChannel);

// Cleanup --------------------------------------------------------------------
await admin
  .from('chat_messages')
  .delete()
  .eq('room_id', direct.id)
  .in('content', [content, realtimeContent]);

await admin
  .from('chat_room_members')
  .update({ last_read_at: new Date().toISOString() })
  .eq('room_id', direct.id);

console.log(`\n${passed} passed, ${failed} failed`);
process.exit(failed === 0 ? 0 : 1);
