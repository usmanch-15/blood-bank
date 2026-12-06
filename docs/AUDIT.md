# Blood Connect — Codebase Audit vs Spec (2026-12-04)

Spec: *Blood Connect – Complete Application Documentation* (v1.0.0+2). That document was written about a
larger codebase; its DONE/PARTIAL labels do **not** describe this repository. This audit re-checks every
spec feature against this repo's actual code. Detailed file:line evidence was produced per area by four
audit agents (auth/shell, donor, receiver/comms, admin/backend).

## Starting point

- ~7.7k lines of Dart; 8 screen files were empty (rewards, analytics, donor verification, misuse reports,
  donor matching, notification list, enhanced map, nearest donor search).
- No Cloud Functions, no `firestore.rules` / `storage.rules` / indexes / `firebase.json`.
- `firebase_options.dart` holds `'XXX'` placeholders; only Android may connect via `google-services.json`.
- Main AndroidManifest declared no permissions (no INTERNET in release, no location, no notifications).
- `flutter analyze`: 0 errors, 15 warnings, 63 infos. The only test exercised the `shimmer` package demo.

## Status by spec module (this repo, before Wave 1)

| Module | Done | Partial | Missing | Notes |
|---|---|---|---|---|
| 6.1 Auth & account | 0 | 4 | 7 | Login was hardcoded (`usman@gmail.com`/`123456`), never called Firebase. Forgot-password fake. Password ≥6 only. No CNIC, no email verification, no session checks. |
| 4.4 Role selection / switch | 0 | 1 | 1 | Unreachable after restart (app opened placeholder `HomeScreen`). |
| 6.2 Donor | 0 | 6 | 10 | Profile save fake ("Demo Mode"). Dashboard eligibility from stale flag. Rewards screen empty. No requests hub/accept flow/certificates. |
| 6.3 Receiver | 0 | 3 | 8 | Request form crashed on every submit (`int.parse('')` on hidden units field). Dashboard used dummy data. |
| 5.3 SOS | 0 | 1 | 3 | Simulated with `Future.delayed`, reported false success; cancel did not stop countdown. |
| 6.4 Matching | 0 | 0 | 3 | No compatibility table, no distance ranking, no coordinates stored. |
| 6.5 Lifecycle | 0 | 1 | 7 | `createDonation` existed but was never called and was client-side (points fraud). |
| 6.6 Chat & calls | 0 | 0 | 13 | Nothing. |
| 6.7 Maps | 0 | 1 | 9 | One hardcoded New York marker, unreachable. Uses google_maps_flutter (API key needed) not flutter_map. |
| 6.8 Notifications | 0 | 0 | 6 | firebase_messaging unused. |
| 6.9 Settings/i18n | 0 | 0 | 7 | Nothing. |
| 6.10 Admin panel | 0 | 1 | 10 | Dashboard unreachable, hardcoded numbers; users/requests screens disabled. |
| 7 Security | 0 | 1 | 11 | Any user can set `role: admin`; client awards points; phone + exact location in public user doc. |
| 8 Backend | 0 | 3 | ~40 | No functions; 3 of 14 collections partially used. |
| 9 Quality | 0 | 1 | 4 | No real tests; CI is stock Dart template; release signed with debug key; `com.example.bloodbank`. |

## Top risks found
1. Privilege escalation: client writes its own `role`; no rules.
2. Points / eligibility fraud: rewards and `lastDonationDate` written from the client.
3. PII exposure: phone + exact coordinates in public user docs and request docs; `print` of emails.
4. False safety signals: SOS reports "sent" when nothing was sent; profile reports "saved" when nothing saved.

## Implementation plan (waves)
- **Wave 1 — Foundation:** real auth + app shell + session safety; data contract (`docs/DATA_CONTRACT.md`);
  domain logic (compatibility, 90-day UTC, Haversine, ranking, tiers) with tests; security rules + indexes;
  Android permissions; Flutter CI.
- **Wave 2 — Core flows:** Cloud Functions (createBloodRequest, acceptDonation, updateAssignment,
  confirmDonation, findDonors, createSosAlert); receiver request form/tracking/SOS; donor dashboard,
  requests hub, profile, eligibility, history, rewards; FCM push + inbox.
- **Wave 3 — Comms & admin:** per-request chat, phone sharing, block/report; admin panel (users, review
  queue, reports, analytics); settings/theme/Urdu.
- **Wave 4 — Extras:** maps polish/live tracking, certificates PDF, voice calls (needs Agora account),
  SMS (needs Twilio), real-device testing, deployment.

Externally blocked (need accounts/keys from the project owner): `flutterfire configure` for real
`firebase_options.dart`, Firebase Blaze plan for Cloud Functions, Google Maps API key, Agora, Twilio,
release keystore and real applicationId.

## Progress log

### Wave 1 — Foundation (done, verified 2026-12-04)
Real Firebase auth (login, sign-up with spec password/PK phone/CNIC, reset, phone OTP, email verification),
AuthGate + saved donor/receiver mode + session safety; domain logic (compatibility, 90-day UTC, Haversine,
ranking, tiers); firestore/storage rules; Android permissions; Flutter CI.

### Wave 2 — Core flows (done, verified 2026-12-04)
- Cloud Functions (`functions/`, asia-south1): acceptRequest, declineRequest, updateCommitment, discoverRequests,
  findDonors, inviteDonor, releaseDonor, confirmDonation, createSosAlert, resolveSos, reviewEmergencyRequest;
  triggers onRequestCreated/Reviewed/Cancelled, onNotificationCreated (FCM); schedules expireRequests,
  escalateEmergencyReviews, dailyEligibilityCheck, sosWidenRadius.
- Receiver: dashboard, fixed request form + hospital map picker, real SOS + SOS status, request tracking,
  nearby donors map (OpenStreetMap; Google Maps removed).
- Donor: dashboard, 4-tab requests hub, eligibility, history, rewards, real profile save/photo/location.
- Notifications: inbox, FCM push with tap routing, device tokens.
- Verification: flutter analyze 0 errors; flutter test 161/161; functions unit 13/13; emulator workflow
  13/13; rules 99/99. Not yet run on a real device or deployed.

### Wave 3 — Comms, admin, settings (done, verified 2026-12-05)
- Chat (6.6): per-request private chat, phone sharing, block/report, read-only after close, unread + push,
  chat inbox, seen ticks, auto-scroll, call via shared number. In-app voice calls still need Agora.
- Admin panel (6.10): /admin/login, responsive shell; dashboard/analytics, users (suspend/delete),
  emergency review (+ requester clarification reply), requests, donations, verification (+ donor upload
  screen), reports, broadcasts, awareness banners, audit log, export.
- Settings (6.9) + account (6.1): full settings screen, light/dark/system theme, English/Urdu with RTL,
  offline banner, change email/password, download my data, delete account (also anonymises chats).
- Verification: flutter analyze 0 issues; flutter test 203/203; functions unit 29/29; emulator workflows
  32/32; rules 99/99 + chat 33/33 + admin 44/44; flutter build web OK.

### Remaining (Wave 4 candidates)
Urdu for donor/receiver/request/SOS/map/chat/admin screens; donation certificates (PDF + QR);
rewards redemption; live location / route + ETA; in-app voice calls (Agora account); SMS fallback (Twilio);
App Check + Crashlytics; PDF evidence upload; response-time analytics; real-device test round;
deployment (needs flutterfire configure, Blaze plan, release keystore, real applicationId, support email).

### Wave 4 — Remaining spec features (done, verified 2026-12-06)
Certificates (PDF + `BLOODBANK-CERT:` QR, verification), acknowledge/dispute donations (5/h), rewards
redemption (lifetimePoints keeps tier); live location (on the way / arrived, consented sharing, Android
foreground service, OSRM route + ETA); voice calls (Agora), full-screen incoming call, call history, call
button in chat, chat before accept; server-side request creation (20/h), "not ready" (5 s cooldown),
SMS fallback (Twilio, off by default), App Check + Crashlytics, response-rate/timing analytics.

### Wave 5 — Urdu + accessibility (done, verified 2026-12-06)
1,382 localisation keys (EN + UR) across all screens, RTL-safe layouts, tooltips/semantics on icon
controls, 48 dp targets, WCAG AA contrast for chips/status colours, text scaling to 2.0×. Fake splash
statistics removed; brand set to Blood Connect.
Verification: flutter analyze 0 issues; flutter test 276/276.

## Final status vs spec
All features listed in the spec are implemented in code. Still outside code / needs the project owner:
- `flutterfire configure` (real firebase_options.dart), Firebase Blaze plan, then
  `firebase deploy --only functions,firestore:rules,firestore:indexes,storage`.
- Secrets: AGORA_APP_ID / AGORA_APP_CERTIFICATE (voice calls); TWILIO_* + SMS_FALLBACK_ENABLED=true (SMS).
- First admin: set `users/{uid}.role = 'admin'` in the console.
- Release: real applicationId (still com.example.bloodbank), release keystore, support email in HelpScreen.
- Real-device test round (push, OTP, calls, GPS/background location, microphone) — not possible in emulators.
- Debug APK build: compiles through native stages; last attempts failed on network timeouts downloading
  Gradle/Agora artifacts — rerun `flutter build apk --debug` on a stable connection.
- Not built (spec marks optional/unsupported): Cloudflare Worker pilot (off by default), iOS project setup.
- Server notification texts, certificate PDF and admin exports remain English by design.
