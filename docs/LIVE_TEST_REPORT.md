# Elevate HR — Live Test Report

Date: 2026-12-04
Supabase project: `rrnawwnbhfnjlkgfinxr` (`https://rrnawwnbhfnjlkgfinxr.supabase.co`)
Client build: `1.0.4+5` (versionCode 5), package `com.elevatehr.elevate_hr`

## Artefact

| Item | Value |
| --- | --- |
| APK | `~/Downloads/ElevateHR-1.0.4.apk` |
| SHA-256 | `d28cfe4fb4ac3895b38aac5bad09a13e2fc085d3670191f000615bd76942cf2b` |
| Signing | debug keystore (direct install, not Play Store) |
| Embedded config | Supabase URL + publishable/anon key |
| Service-role key | not present in the client bundle |

## Backend audit

`scripts/audit-accounts.mjs` signed in as all 10 accounts and asserted the
read/write RPCs, RLS boundaries, attendance, leave, performance, notifications
and chat surfaces.

**272 passed, 0 failed.**

## Chat

- Cross-account delivery verified on the device: Daniel sent
  `Phone-live-test-1796413874` in Engineering Team; it was written to
  `chat_messages` and rendered for Sarah as `CROSS_ACCOUNT_MESSAGE_VISIBLE`.
- Sarah replied `Phone-reply-1796413981`; the row is persisted.
- Messages survive closing and reopening the conversation.
- Temporary probe rows were deleted after the test.
- Missing conversations were seeded live: Emily, Ashley and Robert now have
  direct conversations, and every account is a member of
  **Company Announcements**.

## Per-account phone rundown (`1.0.4`, captured on-device)

Captured through the real UI with `scripts/phone-audit.py`. **10/10 accounts
completed with all five tabs captured and zero screen errors.**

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
| Daniel Wilson | EMPLOYEE | Personal overview (crash fixed) | 85 / Good | Read-only notice | Engineering, Company | Engineering |

Management accounts still see the live team-status list; employee accounts see
the new read-only availability notice.

## Fixes in 1.0.4

- Employee dashboard no longer throws
  `NoSuchMethodError: Class 'NotificationType' has no instance getter 'name'`.
  Verified on Daniel's device dashboard: full render, no error widget, no
  exception in logcat.
- Notification icon/colour mapping and chat message-type parsing now use
  enum-safe switches.
- Employees get a clear read-only Team availability notice instead of
  “No team members found”.
- Chat conversations seeded for the three empty accounts; verified on-device
  for Emily, Ashley and Robert. Every account also sees Company Announcements.

## Known limitations

- Google Sign-In is not configured (no `GOOGLE_WEB_CLIENT_ID` supplied).
- Team availability remains a management-only dataset; employees see the
  informational notice rather than teammate rows.
- The compose button on the Messages header has no flow yet.
