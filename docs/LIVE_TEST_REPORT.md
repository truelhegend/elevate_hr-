# Elevate HR — Live Test Report

Date: 2026-12-06
Supabase project: `rrnawwnbhfnjlkgfinxr` (`https://rrnawwnbhfnjlkgfinxr.supabase.co`)
Client build: `1.0.8+9` (versionCode 9), package `com.elevatehr.elevate_hr`

## Artefact

| Item | Value |
| --- | --- |
| APK | `~/Downloads/ElevateHR-1.0.8.apk` |
| Size | 64.3 MB |
| SHA-256 | `61a1dc251e828e224328555cf68367f9f97d7c6755b68442d1d589db1a6d4701` |
| Signing | debug keystore (direct install, not Play Store) |
| Embedded config | Supabase URL + publishable/anon key |
| Service-role key | not present in the client bundle |

## Backend audit

`scripts/audit-accounts.mjs` signs in as all 10 accounts and asserts the
read/write RPCs, RLS boundaries, attendance, leave, performance, notifications
and chat surfaces.

**272 passed, 0 failed.**

## Chat

### Composing new conversations (`1.0.6`–`1.0.7`)

`scripts/verify-chat-compose.mjs` signs in as Michael, Sarah, James and Jessica
and exercises the new RPCs live.

**17 passed, 0 failed.**

- The compose sheet lists colleagues with name, job title and department, and
  excludes the signed-in user.
- Selecting one person creates a direct chat; an existing direct conversation
  with that person is reused instead of duplicated.
- Selecting several people creates a named group with the creator and all
  selected members.
- Every selected member sees the new group in `my_chat_rooms()`, can send into
  it, and the preview updates for the creator.
- Empty selections, groups without a name, and unknown members are rejected by
  the server.
- A non-member cannot read the group messages or see the room.
- Cleanup removes the test group and any newly created test room.

Widget tests also cover the compose sheet itself: the “New chat” button opens
the picker, one person opens a direct chat, and a multi-person selection asks
for a group name before creating.

On the Galaxy A05 (`R7AXB03RFEE`) with `1.0.7`, the real UI was driven through
`adb`:

- **New chat** listed all nine colleagues with job title and department.
- Selecting **Amanda Lee + Ashley Garcia** created and opened a named group.
- Selecting **David Martinez** created and opened a direct chat immediately.
- A second group pass confirmed the empty state greets the full group name
  (`Say hello to Phone Greeting Check.`), not just its first word.
- The temporary groups and direct room were deleted afterwards.

### Attachments (`1.0.8`)

The chat composer’s paperclip now opens an attachment sheet with **Photo** and
**Document**. Files upload to the private `chat-attachments` Storage bucket at
`<room_id>/<object-name>`, and the message row stores the path, name, size and
MIME type.

- **Photo** uses the system gallery picker and renders inline; tapping opens a
  full-screen, zoomable view.
- **Document** uses the system file picker. Images chosen this way still render
  inline; other files render as a file card with name and size and open through
  the system handler.
- Client limit is 20 MB; the bucket enforces 25 MB.
- Storage policies allow only members of the room whose id is the first path
  segment to upload or read. Signed URLs are generated per read and expire
  after 24 hours.
- New strings are translated across all 26 languages.

Live checks on the Galaxy A05 (`R7AXB03RFEE`) with `1.0.8`:

- The paperclip opened the sheet with **Photo** and **Document**.
- A 219,183-byte PNG selected through the system picker uploaded as an
  `image` message, appeared inline in the conversation, and was visible to the
  other member in `my_chat_rooms()` and `chat_messages`.
- The signed URL returned HTTP 200 with the exact 219,183-byte original.
- A non-member’s upload to the same room was rejected by storage RLS.
- The test object and message were removed afterwards.

### Delivery and persistence

- Cross-account delivery verified on the device: Daniel sent
  `Phone-live-test-1796413874` in Engineering Team; it was written to
  `chat_messages` and rendered for Sarah as `CROSS_ACCOUNT_MESSAGE_VISIBLE`.
- Sarah replied `Phone-reply-1796413981`; the row is persisted.
- Messages survive closing and reopening the conversation.
- Temporary probe rows were deleted after the test.
- Missing conversations were seeded live: Emily, Ashley and Robert now have
  direct conversations, and every account is a member of
  **Company Announcements**.

## Per-account phone rundown

Captured through the real UI with `scripts/phone-audit.py` on `1.0.4`.
**10/10 accounts completed with all five tabs captured and zero screen
errors.** The `1.0.5` build keeps the same dashboard, performance, team and
chat surfaces and adds the Settings/language flows below.

| Account | Role | Dashboard | Performance | Team | Chat | Profile |
| --- | --- | --- | --- | --- | --- | --- |
| Michael Brown | CEO | Company totals, department rankings, predictive insights | 96 / Excellent | Team list | Sarah, HR, Emily, Company | Executive |
| Sarah Johnson | ADMIN | HR overview, notifications | 88 / Good | Team list | Robert, Michael, HR, Engineering, Company, Jessica | Human Resources |
| James Anderson | MANAGER | Engineering team overview | 83 / Good | Team list | Engineering, Company | Engineering |
| Emily Chen | MANAGER | Marketing team overview | 87 / Good | Team list | Ashley, Michael, Company | Marketing |
| Jessica Williams | EMPLOYEE | Personal overview | 78 / Average (C) | Read-only notice | Engineering, Company, Sarah | Engineering |
| David Martinez | EMPLOYEE | Personal overview | 78 / Average (C) | Read-only notice | Engineering, Company | Engineering |
| Ashley Garcia | EMPLOYEE | Personal overview | 88 / Good | Read-only notice | Emily, Company | Marketing |
| Robert Taylor | EMPLOYEE | Personal overview | 90 / Excellent | Read-only notice | Sarah, Company | Finance |
| Amanda Lee | EMPLOYEE | Personal overview | 90 / Excellent | Read-only notice | HR, Company | Human Resources |
| Daniel Wilson | EMPLOYEE | Personal overview | 85 / Good | Read-only notice | Engineering, Company | Engineering |

Management accounts still see the live team-status list; employee accounts see
the read-only availability notice.

## Settings and language on-device checks (`1.0.5`)

Driven through the real UI on Daniel's account (Galaxy A05 `R7AXB03RFEE`):

- **Edit Profile** opens with prefilled first name, last name, phone, email and
  job title; email is read-only with “contact HR” guidance; Save is enabled.
- **Notification Settings** toggles per-category switches. Turning off
  **Chat messages** survived leaving and reopening the screen.
- **Privacy & Security** renders the data-protection summary, opens the full
  privacy-policy dialog, exposes the biometric switch, and shows the inline
  current/new/confirm password form. Nothing is a dead tile.
- **Language** lists all 26 languages with a search field and a live “current
  language” card. Selecting Spanish translated the whole app immediately;
  Arabic applied RTL layout and mirrored the navigation; French applied to a
  previously cached Dashboard tab; switching back to English restored LTR.
- **Help & Support** opens email/call actions and expandable FAQ answers.
- **About** shows `v1.0.8 (9)`, the privacy policy, terms, open-source licences,
  and the website action.
- Dashboard **Mark Attendance** opens a bottom sheet with Clock In, Clock Out
  and Mark Remote; **Reports** opens the performance screen.

## Localization coverage

- 349 UI keys across 26 languages, generated by
  `scripts/generate_translations.py`.
- Automated tests verify catalog coverage, English fallback, placeholder
  substitution, immediate global-locale updates, and RTL language flags.
- Curated overrides keep ambiguous machine translations distinct — for example
  Clock In / Clock Out no longer collapse to the same label in French,
  Ukrainian or Spanish, and “Mark Remote” no longer means a TV remote.

## Fixes in 1.0.9

- Added the two-tier management hierarchy: `SENIOR_MANAGER` and
  `DEPARTMENT_MANAGER` replace the single `MANAGER` role, and
  `profiles.manager_id` records the reporting line. Department managers see only
  their own department; senior managers and HR see all departments.
- Added the management reports module. Department managers send to their senior
  manager; senior managers send to the CEO; HR sends to senior managers; the CEO
  sends only to senior managers. Each report carries an in-app summary plus PDF
  and CSV export.
- Added report requests: a senior manager can request a report from HR, and a
  department manager can request one through their senior manager. Requests can
  be declined, cancelled, or fulfilled with a sent report.
- Attendance history now supports a date range, a department filter, grouped
  daily records, and live refresh when anyone clocks in or out.
- Chat can capture a photo with the camera directly from the attachment sheet.
- Reporting lines drive leave approvals, attendance visibility, performance
  visibility, and chat permissions.

### Database migrations required for 1.0.9

Apply these in the Supabase SQL editor, in order, **before installing the 1.0.9
APK**:

1. `supabase/migrations/20261207090000_app_role_tiers.sql`
2. `supabase/migrations/20261207090100_org_hierarchy.sql`
3. `supabase/migrations/20261207091000_chat_permissions.sql`
4. `supabase/migrations/20261207093000_reports.sql`

Migration 1 adds the new enum labels, so it must be run as its own transaction
before migration 2 uses `SENIOR_MANAGER`. After applying all four, run
`node scripts/verify-hierarchy-reports.mjs` to check roles, reporting lines,
chat permissions, attendance scope, report routing, and report requests.

## Fixes in 1.0.8

- The chat paperclip now sends real attachments instead of showing “coming
  soon”: gallery photos render inline, documents render as file cards, and both
  persist in `chat_messages` with metadata in the private `chat-attachments`
  bucket.
- Storage RLS restricts uploads and reads to members of the room in the path;
  verified that an outsider is rejected.
- Replaced `file_picker` with Flutter’s `file_selector`, because
  `file_picker` 11 does not compile under this project’s Android Gradle
  Plugin 9.

## Fixes in 1.0.7

- Group empty states now greet the full group name instead of only the first
  word. `ChatRoom` carries the server `kind` so direct chats still greet the
  person's first name while groups use the complete name.
- Re-verified on-device after the fix, then removed the test conversations.

## Fixes in 1.0.6

- **New chat compose flow** is live: pick one colleague for a direct chat or
  several for a named group. Room creation and membership are handled atomically
  by `create_chat_room()`; clients still cannot write the chat tables directly.
- Direct conversations are reused rather than duplicated.
- The compose strings are translated into all 26 languages, including the
  selected-count label and group-name validation.
- The compose sheet resizes above the keyboard and paints list items on a
  `Material` surface so selection ink is visible.

## Fixes in 1.0.5

- Every Settings tile now opens a working flow: Edit Profile, Notifications,
  Privacy & Security, Language, Help & Support, About. Empty `onTap` handlers
  are gone; unfinished integrations show an explicit “coming soon” notice.
- User-selectable language with device-persisted choice, live switching,
  English fallback and RTL support. The global lookup updates before listeners
  rebuild, and cached offstage tab branches now refresh on locale changes.
- Profile edits go through `update_profile()`; password changes re-authenticate
  with Supabase and report friendly errors.
- Employee dashboard attendance sheet and Reports navigation are live.
- Notification preferences and biometric opt-in are stored on the device.
- Enum parsing uses explicit switches to avoid release-AOT
  `NoSuchMethodError` crashes.
- Employees see a read-only Team availability notice instead of calling the
  management-only RPC.

## Known limitations

- Google Sign-In is not configured (no `GOOGLE_WEB_CLIENT_ID` supplied).
- Team availability remains a management-only dataset; employees see the
  informational notice rather than teammate rows.
- Group membership is fixed at creation time; adding or removing members after
  a room exists is not implemented yet.
