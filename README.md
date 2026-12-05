# Elevate HR

A Flutter HR management app backed entirely by [Supabase](https://supabase.com):
Postgres, Auth, Row Level Security, RPC functions and Realtime. There is no
custom API server.

## Architecture

```
lib/                 Flutter client (Riverpod + go_router)
supabase/
  migrations/        schema, RLS, triggers, RPCs, analytics, realtime
  seed/db.json       legacy demo dataset used by the importer
scripts/
  import-to-supabase.mjs   seeds a Supabase project from seed/db.json
  verify-supabase.mjs      live auth / RLS / business-logic checks
  verify-chat.mjs          live chat / RLS / Realtime checks
  verify-chat-compose.mjs  live new-chat / group-creation checks
  audit-accounts.mjs       per-account live matrix for every seeded account
  phone-audit.py           drives the installed APK through every account
  summarize-phone-audit.py renders /tmp/opencode/phone-audit/report.json
  seed-extra-chat.mjs      idempotently fills missing chat conversations
```

Access control lives in the database:

- **RLS** replaces the old Express role guards. Employees see their own rows;
  managers and admins see their department/company as appropriate.
- **Triggers and RPCs** own leave validation, approval routing, balance debits,
  attendance clock-in/out and notifications. Clients cannot write statuses
  directly.
- **`my_profile()`** is the only place a user's email, phone and leave balance
  are exposed. `profiles` itself is a directory with no contact columns.
- **Realtime** streams in-app notifications and new chat messages to the signed-in
  user.

## Setup

### 1. Create a Supabase project

Create a project at [database.new](https://database.new), then apply the
migrations. Either link the CLI:

```bash
supabase link --project-ref <project-ref>
supabase db push
```

or paste each file in `supabase/migrations/` into the SQL editor in filename
order. The migrations are idempotent, so re-running them after a partial SQL
editor failure is safe.

### 2. Configure the client

Pass the project URL and anon key at build time. The anon key is safe in a
client binary; row level security still applies. Never ship the service-role
key.

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<anon-key>
```

Optional:

- `--dart-define=GOOGLE_WEB_CLIENT_ID=<id>` enables the Google sign-in button.
  Native Google Sign-In also needs the SHA-1/URL scheme setup in the Google
  Cloud console.
- `--dart-define=SEED_PASSWORD=<password>` is only read by the scripts.

A `.env.example` documents the same variables. The import/verify scripts also
read a repo-root `.env` automatically, so the keys can be kept out of shell
history.

### 3. Import the demo data (optional)

The legacy `db.json` dataset is preserved at `supabase/seed/db.json`. It creates
the demo users, attendance history, leave requests, balances, notifications and
performance records. Every seeded account uses the password `password123`
unless `SEED_PASSWORD` is set.

```bash
cd scripts
npm install

SUPABASE_URL=https://<project-ref>.supabase.co \
SUPABASE_SERVICE_ROLE_KEY=<service-role-key> \
node import-to-supabase.mjs
```

The import is idempotent: it reuses existing auth users by email, upserts rows
by natural keys, and shifts the 2026 demo dates onto the current year. The
service-role key is required and must never be used in the app.

### 4. Verify

`scripts/verify-supabase.mjs` signs in as the seeded roles and asserts RLS
isolation, leave validation, approval routing, balance debits, notifications
and attendance RPCs. Run it against a freshly imported project:

```bash
cd scripts
SUPABASE_URL=https://<project-ref>.supabase.co \
SUPABASE_ANON_KEY=<anon-key> \
SUPABASE_SERVICE_ROLE_KEY=<service-role-key> \
node verify-supabase.mjs
```

It creates and then removes temporary users, balances and leave requests. The
service-role key is mandatory so the fixtures can be cleaned up.

`scripts/verify-chat.mjs` covers the chat migration separately: room listing,
message persistence, unread counts, RLS isolation and Realtime delivery. It
also removes the test messages it creates.

```bash
cd scripts
npm run verify:chat
```

`scripts/verify-chat-compose.mjs` covers the new-chat flow: colleague lookup,
direct-room reuse, named group creation, membership visibility, validation
errors and RLS isolation. It removes the test rooms it creates.

```bash
cd scripts
npm run verify:chat-compose
```

`scripts/audit-accounts.mjs` signs in as every seeded account and asserts the
read/write RPCs, RLS boundaries, attendance, leave, performance, notifications
and chat surfaces. `scripts/phone-audit.py` drives the installed APK through
the real UI (login → all five tabs → logout) and writes screenshots plus
accessibility text to `/tmp/opencode/phone-audit/`; render the result with
`python3 scripts/summarize-phone-audit.py`.

`scripts/seed-extra-chat.mjs` is idempotent and fills any missing direct or
company conversations so every demo account has a populated Chat tab.

## Demo accounts

| Email | Role | Department |
| --- | --- | --- |
| `sarah@elevatehr.com` | ADMIN | Human Resources |
| `james@elevatehr.com` | MANAGER | Engineering |
| `emily@elevatehr.com` | MANAGER | Marketing |
| `michael@elevatehr.com` | CEO | Executive |
| `jessica@elevatehr.com` | EMPLOYEE | Engineering |

Passwords are `password123` after importing the seed data.

## Development

```bash
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

## Build an Android APK

The build needs Android SDK 36, Java 21 and NDK `28.2.13676358`.

```bash
set -a
. ./.env
set +a

flutter build apk --release \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. The
current release build is signed with the debug key, which is fine for direct
installation but not for Play Store distribution.

Biometric login unlocks the Supabase session already persisted on the device.
After upgrading from the old Express backend, users need one password sign-in
before the biometric button appears again.

## Notable behaviour

- Leave types: Annual, Sick, Emergency, Personal, Maternity, Unpaid.
- `ON_LEAVE` attendance is derived from approved leave, not entered manually.
- Leave requests must start in the future, include at least one working day,
  carry a reason, not overlap pending/approved leave, and fit the remaining
  balance for the start year (when a balance row exists for that year).
- Approval routing: department manager → admin → CEO, never the requester.
- Approving leave debits the balance and notifies the employee; cancelling
  closes pending approvals.
- Chat is stored in `chat_rooms`, `chat_room_members` and `chat_messages`.
  RLS limits each user to their rooms, messages are immutable once sent, and
  Realtime delivers new messages while a conversation is open. The migration
  seeds a few demo conversations; direct rooms resolve the other person's name
  from `profiles`. New conversations are created through the
  `create_chat_room()` RPC (one person for a direct chat, several for a named
  group); clients still have no direct insert access to the chat tables.
