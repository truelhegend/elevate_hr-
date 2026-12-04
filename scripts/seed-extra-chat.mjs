/**
 * Seeds additional chat conversations so every demo account has at least one
 * conversation. Safe to re-run: rooms, memberships and messages are only
 * inserted when they are missing.
 *
 * Usage (from repo root): node scripts/seed-extra-chat.mjs
 * Requires SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in .env.
 */
import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

dotenv.config({
  path: path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../.env'),
});

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
if (!url || !key) {
  console.error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required.');
  process.exit(1);
}

const db = createClient(url, key, {
  auth: { persistSession: false, autoRefreshToken: false },
});

const { data: profiles, error: profilesError } = await db
  .from('profiles')
  .select('id, email, first_name, last_name, role, department');
if (profilesError) throw profilesError;

const byEmail = new Map(profiles.map((p) => [p.email, p]));
const id = (email) => {
  const profile = byEmail.get(email);
  if (!profile) throw new Error(`Missing profile: ${email}`);
  return profile.id;
};

const findDirectRoom = async (a, b) => {
  const { data, error } = await db
    .from('chat_rooms')
    .select('id, chat_room_members(user_id)')
    .eq('kind', 'direct');
  if (error) throw error;
  return (
    data.find((room) => {
      const ids = room.chat_room_members.map((m) => m.user_id).sort();
      return ids.length === 2 && ids[0] === [a, b].sort()[0] && ids[1] === [a, b].sort()[1];
    })?.id ?? null
  );
};

const ensureDirectRoom = async (a, b) => {
  const existing = await findDirectRoom(a, b);
  if (existing) return { id: existing, created: false };

  const { data, error } = await db
    .from('chat_rooms')
    .insert({ kind: 'direct', created_by: a })
    .select('id')
    .single();
  if (error) throw error;

  const { error: memberError } = await db
    .from('chat_room_members')
    .insert([
      { room_id: data.id, user_id: a },
      { room_id: data.id, user_id: b },
    ]);
  if (memberError) throw memberError;
  return { id: data.id, created: true };
};

const ensureGroupRoom = async (name, memberIds, createdBy) => {
  const { data: existing, error: findError } = await db
    .from('chat_rooms')
    .select('id')
    .eq('kind', 'group')
    .eq('name', name)
    .limit(1);
  if (findError) throw findError;
  if (existing.length > 0) {
    const roomId = existing[0].id;
    const { error: memberError } = await db
      .from('chat_room_members')
      .upsert(
        memberIds.map((userId) => ({ room_id: roomId, user_id: userId })),
        { onConflict: 'room_id,user_id', ignoreDuplicates: true },
      );
    if (memberError) throw memberError;
    return { id: roomId, created: false };
  }

  const { data, error } = await db
    .from('chat_rooms')
    .insert({ kind: 'group', name, created_by: createdBy })
    .select('id')
    .single();
  if (error) throw error;

  const { error: memberError } = await db
    .from('chat_room_members')
    .insert(memberIds.map((userId) => ({ room_id: data.id, user_id: userId })));
  if (memberError) throw memberError;
  return { id: data.id, created: true };
};

const ensureMessages = async (roomId, messages) => {
  const { count, error } = await db
    .from('chat_messages')
    .select('id', { count: 'exact', head: true })
    .eq('room_id', roomId);
  if (error) throw error;
  if ((count ?? 0) > 0) return false;

  const { error: insertError } = await db
    .from('chat_messages')
    .insert(messages.map((m) => ({ ...m, room_id: roomId })));
  if (insertError) throw insertError;
  return true;
};

const markReadBefore = async (roomId, userId, iso) => {
  const { error } = await db
    .from('chat_room_members')
    .update({ last_read_at: iso })
    .eq('room_id', roomId)
    .eq('user_id', userId);
  if (error) throw error;
};

const hoursAgo = (hours) =>
  new Date(Date.now() - hours * 60 * 60 * 1000).toISOString();

// Company-wide announcement channel (everyone).
const everyone = profiles.map((p) => p.id);
const company = await ensureGroupRoom('Company Announcements', everyone, id('michael@elevatehr.com'));
const companySeeded = await ensureMessages(company.id, [
  {
    sender_id: id('michael@elevatehr.com'),
    content: 'Welcome to the company-wide channel. Q4 all-hands is on Friday at 10 AM.',
    created_at: hoursAgo(26),
  },
  {
    sender_id: id('sarah@elevatehr.com'),
    content: 'Please submit any agenda items to HR by Thursday afternoon.',
    created_at: hoursAgo(25),
  },
]);
if (companySeeded) {
  for (const profile of profiles) {
    await markReadBefore(company.id, profile.id, hoursAgo(48));
  }
}

// Direct conversations for accounts that previously had none.
const conversationSeeds = [
  {
    a: 'emily@elevatehr.com',
    b: 'michael@elevatehr.com',
    messages: [
      {
        sender: 'michael@elevatehr.com',
        content: 'Hi Emily, looking forward to the Q4 marketing plan.',
        created_at: hoursAgo(20),
      },
      {
        sender: 'emily@elevatehr.com',
        content: 'Thanks Michael — draft is ready and I will share it today.',
        created_at: hoursAgo(19),
      },
    ],
  },
  {
    a: 'ashley@elevatehr.com',
    b: 'emily@elevatehr.com',
    messages: [
      {
        sender: 'emily@elevatehr.com',
        content: 'Ashley, please share the campaign draft by Thursday.',
        created_at: hoursAgo(12),
      },
      {
        sender: 'ashley@elevatehr.com',
        content: 'Will do — I am finishing the visuals now.',
        created_at: hoursAgo(11),
      },
    ],
  },
  {
    a: 'robert@elevatehr.com',
    b: 'sarah@elevatehr.com',
    messages: [
      {
        sender: 'sarah@elevatehr.com',
        content: 'Robert, your expense report has been approved.',
        created_at: hoursAgo(7),
      },
      {
        sender: 'robert@elevatehr.com',
        content: 'Thanks Sarah, appreciate the quick turnaround.',
        created_at: hoursAgo(6),
      },
    ],
  },
];

const summary = [];
for (const seed of conversationSeeds) {
  const a = id(seed.a);
  const b = id(seed.b);
  const room = await ensureDirectRoom(a, b);
  const seeded = await ensureMessages(
    room.id,
    seed.messages.map((m) => ({
      sender_id: id(m.sender),
      content: m.content,
      created_at: m.created_at,
    })),
  );
  if (seeded) {
    await markReadBefore(room.id, a, hoursAgo(72));
    await markReadBefore(room.id, b, hoursAgo(72));
  }
  summary.push(`${seed.a} <-> ${seed.b}: room ${room.id}${seeded ? ' (seeded)' : ' (existing)'}`);
}

console.log('Company Announcements:', company.id, companySeeded ? '(seeded)' : '(existing)');
for (const line of summary) console.log(line);
console.log(`Accounts: ${profiles.length}; rooms checked: ${conversationSeeds.length + 1}.`);
