# Project progress

## Completed before Round E

- SOS backend, Twilio voice, consent, and signed webhooks.
- Worker-backed chat and accepted-only calling.
- Retryable settings errors and adaptive dashboards.
- Rounds A-D are reported complete by the project owner; they were not redone here.

## Round E

- Status: implemented; `flutter analyze` passed with no issues.
- Worker matching defaults to nationwide, with distance ordering, a per-request donor cap, a per-donor UTC-day limit, bounded Firestore batching, and sanitized skipped-limit counts.
- Request status timestamps are stored on `blood_requests/{requestId}.notifiedDonorStatuses`. The SOS search keeps its radius steps and uses nationwide as its final fallback.
- Requesters can see live response counts and safe donor summaries. Shared locations and distances are rounded; donors who hide location appear only in the list. Reminder requests are rate limited, and chat/call controls remain disabled until acceptance.
- Donor notification taps open request tracking. Unaccepted donors receive hospital name and city/area, not the precise address. Date values returned by the Worker are handled safely by the tracking screen.
- `firestore.rules` was not edited as part of Round E.

## Assumptions and remaining limitations

- Nationwide candidate collection scans at most five pages (1,000 approved donor profiles) per Worker matching pass to bound Firestore work.
- A donor who has not responded for 24 hours is displayed as `no-response`; the value is currently fixed in the Worker.
- Reminders are limited to one per donor per request every 10 minutes.
- In-app Agora calling now uses Worker session creation, accepted-participant checks, token refresh, and call state updates when Stage 3 is enabled. The Firebase callable path remains as the Stage 3-off fallback.
- Firestore conversation reads are still authorized by participant membership in `firestore.rules`, without the existing `liveChat` acceptance check applied to reads. No rule was changed; the exact proposed change and risk are in the final report.
- Round E was not re-run for this task, and the app has not been validated on physical phones or in Chrome. `flutter analyze` does not validate the Worker JavaScript.

## Worker Agora voice calls

- Status: implemented; changed Worker files pass `node --check`, and `flutter analyze` reports no issues.
- `createVoiceCallSession`, `getVoiceCallToken`, and `updateVoiceCallSession` are routed through the Worker when `CLOUDFLARE_STAGE3_ENABLED` is true.
- The Worker generates Agora legacy `006` RTC tokens with Web Crypto HMAC-SHA256 and local byte/CRC32 helpers. No Agora SDK or package was added to the Worker.
- Required Wrangler secrets: `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE`. Never place either value in source or `wrangler.toml`.
- Acceptance remains enforced on session creation and token refresh; caller and callee must be the requester and a currently accepted donor.
- Incoming-call notification records suppress the Firebase notification trigger, and the Worker sends the push directly. Worker logs do not include phone numbers, tokens, or participant IDs.
- Added token-format tests and an accepted-only Firestore-emulator integration test. The token tests pass; the emulator test could not run because only Java 17 is installed and Firebase Tools requires Java 21.
- The full Worker unit suite reports 23 passing and four stale assertion failures outside this call change: the Twilio config assertion expects an old variable name, the Firestore log assertion expects removed message/path details, and two auth assertions omit the current `phoneNumber: null` field. These were not changed as unrelated.
- No production deployment was performed, and `firestore.rules` was not edited for this task.

## Round F

- Stage 1 (Urdu repair): complete. Repaired Urdu strings are retained in UTF-8 in `lib/l10n/app_localizations.dart`; the final garbled-text scan of `lib/` found 0 matches. `flutter analyze` passed with no issues, and no Urdu repair script or similar temporary script remains in the project root.
- Stage 2 (states and recovery): complete. Core donor/receiver request flows, chat, SOS, maps, and settings use explicit loading/error/empty states and retry/recovery paths; chat read-receipt failures are surfaced to the user.
- Stage 3 (design-system migration): complete. Shared spacing tokens are used in user-facing dashboards, chat, and request tracking, alongside the existing request-form/profile migration and shared app theme. `flutter analyze` passed with no issues.
- Stage 4 (motion and haptics): complete. Entrance animations now respect the platform's reduced-motion preference; SOS status cards use a staggered fade, and request-form selection/submission plus SOS confirmation provide mobile haptics with unsupported platforms safely skipped. `flutter analyze` passed with no issues.
- No commit, push, deployment, tests, or edits to `firestore.rules` were made in Round F; the pre-existing rules-file worktree change was left untouched.

## Round G: Screen checklist

- Assumption: use the existing localization, theme, animation, and feedback helpers and preserve each screen's current flow; no new dependencies or backend/rules changes.
- Not checked on device (Chrome or phone) yet. "Partly" means checklist items remain outstanding; no screen is marked done until every requested item is applied.

| Group | Screen | Status | Missing checklist items |
|---|---|---|---|
| 1 | Splash | done | Session initialization now stays on a bilingual error panel with Retry; splash palette uses shared color tokens. Haptic: not applicable (no user action). |
| 1 | Role selection | done | Role cards use shared Card/theme/spacing tokens, with localized copy and preserved reduced-motion/haptic behavior. No list state. |
| 1 | Login | done | Auth and reset errors are mapped to bilingual messages with Retry; reset dialog uses theme styling and retains the email on retry. No initial data list. |
| 1 | Signup | done | Signup validators and success copy are bilingual; success dialog, logo, spacing, and accents use shared components/tokens. No initial data list. |
| 1 | OTP verification | done | List empty state: not applicable (no list); retry is available via Resend code. |
| 2 | Donor profile | done | Legacy profile labels, verification state, dialogs, and location actions are bilingual; profile sections now use shared Cards/theme text. Existing load retry, width cap, motion, and save haptic remain. |
| 2 | Phone settings | done | — |
| 2 | Change email | done | — |
| 2 | Rewards | done | Reward tiers, point labels, earning guidance, and known certificate copy are bilingual; reward panels use shared Cards/theme styles. Loading/error/empty/retry states and width cap remain. |
| 2 | Help and support | done | FAQ panel and typography use shared Card/theme components; existing bilingual FAQ/contact copy and contact haptic remain. |
| 2 | About | done | Identity/action panels use shared Cards and theme typography; bilingual actions and feedback haptics remain. |
| 2 | Legal document reader | done | Localized screen chrome, width cap, shared Card, and reduced-motion-aware entrance are present; legal body intentionally remains English. |
| 3 | Voice call | done | Connecting/error states include Retry, content is width-capped/localized/animated, and answer/reject/end/mute/speaker plus call-launch actions use guarded haptics; accepted-only access remains enforced by the existing call service/backend. |
| 3 | Hospital location | done | Map/search/catalog loading and retryable errors, localized labels, width cap, reduced-motion fade, and guarded location/selection haptics are present. |
| 3 | Blood requests map | done | Loading/error-with-Retry/empty states, localized request details, width cap, reduced-motion fade, and selection/open haptics are present. |
| 3 | Request notification status | done | Donor-status loading/error/empty/retry and notification recovery states, localized messages, width cap, reduced-motion fade, and notify/map haptics are present. |

- Group 1 implementation pass remains as recorded above; its earlier changes are present in the working tree.
- Group 2 audit: 7 done, 0 partly. Legal body translation remains intentionally out of scope.
- Group 3 implementation: 4 done. Accepted-only calling behavior was preserved.
- Overall: 16 done, 0 partly, 0 not started (16 screens). `flutter analyze` passes with no issues.
- No device/browser validation or tests were run. No test files, admin screens, or `firestore.rules` were edited for this checklist pass.
