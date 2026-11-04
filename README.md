# Blood Connect — Smart Blood Bank

Blood Connect is a Flutter + Firebase application that helps receivers find compatible, available donors and lets donors manage responses, requests, donations, notifications, and account settings. It is a coordination tool; qualified healthcare staff must confirm medical eligibility and emergency services remain the correct response for emergencies.

## App capabilities

- Email/password sign-in, password reset, account restoration, approved-account checks, and donor/receiver capability switching.
- Donor profiles with availability, opt-in approximate location sharing, profile photos, verification status, private contact data, account deletion, and English/Urdu localization.
- Blood requests with hospital selection, OSM map pinning, urgency, blood group, units, deadlines, review states, cancellation, expiry, and live tracking.
- Server-side donor matching using compatibility, recorded eligibility, availability, consent, radius, urgency, and distance ranking. Returned locations are privacy-rounded.
- Donor request discovery with map/list views, cursor paging, response actions, My Responses, and request status updates.
- Donor map cards with cached avatars, blood-group fallback markers, approximate distance, safe call/invitation actions, and per-request not-ready handling.
- Donation commitments and history, acknowledgement/dispute workflows, rewards, certificates, reminders, and admin review queues.
- Participant chat with pagination, unread counters, block/report controls, read-only closed-request states, and explicit phone sharing through typed system messages.
- Authenticated Agora voice-call flow with server-issued tokens, busy-call checks, invitations, readiness prompts, and FCM notification routing.
- FCM notification inbox, device-token refresh, user preferences, request/response/chat notifications, and notification tap routing.
- Admin dashboard with users, requests, verification, emergency review, reports, broadcasts, analytics, audit logs, and paginated exports.
- Firestore/Storage security rules, composite indexes, callable authorization, rate limits, and emulator security/workflow coverage.

The repository targets Android and web. There is no iOS project, so iOS support is not claimed.

## Architecture and services

- Flutter client with Provider controllers and named routes.
- Firebase Auth, Firestore, Storage, Cloud Functions, Cloud Messaging, Crashlytics, and App Check integration.
- OpenStreetMap through `flutter_map` and `latlong2`; no Google Maps API key is required.
- Agora is used for in-app voice calls. The Agora certificate is server-only.
- Optional Twilio SMS fallback is server-side and disabled until explicitly configured.

## Local development

Use the committed lockfiles. Functions target Node.js 22. Android uses Java 17; Java 21 is suitable for Firebase emulator tooling.

```powershell
flutter pub get
npm.cmd ci --prefix functions
flutter analyze
flutter test
npm.cmd --prefix functions run check
npm.cmd --prefix functions test
```

Run the complete local emulator suite with the demo project ID:

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
firebase.cmd emulators:exec --only firestore,functions,auth,storage --project demo-bloodbank "cd functions && npm run test:emulator"
```

For an Android emulator, use `--dart-define=FIREBASE_EMULATOR_HOST=10.0.2.2`. Emulator mode must never be used for release builds.

## Stage 1 Cloudflare request-workflow pilot

The Worker in `workers/blood-connect-api` uses Firebase ID-token authentication and the Firestore REST API. Firestore remains the source of truth; no D1 database is used. Stage 1 routes `createBloodRequest`, `acceptDonation`, `declineRequest`, `updateAssignment`, `closeRequest`, `getRequest`, `discoverRequests`, `findDonors`, and `notifyRequest` when its app flag is enabled. Stage 2 adds `markConversationRead`, `blockUser`, `unblockUser`, `reportConversation`, `sharePhoneNumber`, and the post-send `notifyChatMessage` call. Stage 3A routes SOS creation/read/resolution and donation confirmation/history/acknowledgement/disputes when its separate flag is enabled. Other callables continue using Firebase Functions.

Configure `FIREBASE_PROJECT_ID` and the allowed app origins in `workers/blood-connect-api/wrangler.toml`. From that directory, add the service-account JSON as a Worker secret and deploy:

```powershell
npm.cmd ci
npm.cmd test
npx wrangler secret put FIREBASE_SERVICE_ACCOUNT
npx wrangler deploy
npx wrangler tail
```

The service account must belong to the configured Firebase project and have permission to read/write Firestore and send Firebase Cloud Messaging messages. Never commit the service-account JSON. The Wrangler cron trigger runs Worker request expiry every 15 minutes. This source configuration does not prove that the trigger is active: verify it in the deployed Worker's settings. Request matching keeps the existing 90-day donation interval.

Request notifications are recorded in each matching donor's inbox before FCM is attempted. The response's `notifiedCount` is the number of donor inboxes queued; it does not guarantee that a device displayed a push. `INCLUDE_SAME_CITY_DONORS_WITHOUT_LOCATION` is an explicit Worker option. When enabled, it matches an approved, available, eligible donor who has opted out of precise location only when the donor's `users/{uid}.location` area exactly matches a comma-separated component of the request's hospital address. The donor's area and coordinates are not returned to the requester. Donors can set this value through the existing “City / general area” profile field.

Request matching is controlled by `REQUEST_NOTIFY_SCOPE` in `workers/blood-connect-api/wrangler.toml` (`radius`, `city`, or `nationwide`; the configured default is `nationwide`). Candidates are ordered by distance, with donors who do not share location last. `MAX_DONORS_NOTIFIED_PER_REQUEST` caps each request (default `50`), `MAX_REQUESTS_PER_DONOR_PER_DAY` limits inbox notifications per donor per UTC day (default `5`), and `REQUEST_NOTIFY_BATCH_SIZE` controls bounded Worker batches (default `10`). Daily-limit skips are counted in sanitized Worker logs. Requester status is kept in `blood_requests/{requestId}.notifiedDonorStatuses`; the Worker projection includes a donor ID for action routing plus first name, blood group, city, rounded distance/location, response status, and timestamps. A donor who has not accepted sees only the hospital name and city/area in request details; the precise meeting address is limited to accepted participants.

Run the app against the Worker with the deployed base URL supplied at build time:

```powershell
flutter run --dart-define=CLOUDFLARE_STAGE1_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.<your-subdomain>.workers.dev
```

For a local web-to-Worker smoke test, use three PowerShell terminals. This uses only demo Firebase emulators and the local Worker:

```powershell
# Terminal 1, repository root
firebase.cmd emulators:start --project demo-bloodbank --only auth,firestore
```

```powershell
# Terminal 2, workers/blood-connect-api
$env:FIRESTORE_EMULATOR_HOST = "127.0.0.1:8080"
npx wrangler dev --local --ip 0.0.0.0
```

```powershell
# Terminal 3, repository root
flutter run -d chrome --web-port=5000 `
  --dart-define=USE_FIREBASE_EMULATORS=true `
  --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1 `
  --dart-define=CLOUDFLARE_STAGE1_ENABLED=true `
  --dart-define=CLOUDFLARE_API_URL=http://127.0.0.1:8787
```

The local Worker settings in `.dev.vars` must remain `ENVIRONMENT=local`, `FIREBASE_PROJECT_ID=demo-bloodbank`, and `AUTH_EMULATOR_MODE=unsigned`; never use unsigned emulator-token mode in a deployed Worker. The local Worker process also needs `FIRESTORE_EMULATOR_HOST` set as shown above.

Rollback immediately by omitting the flag or setting `--dart-define=CLOUDFLARE_STAGE1_ENABLED=false`; the app then uses the existing Firebase callable functions. The flag defaults to `false`. Worker unit tests do not replace a staging Firestore/Functions emulator run or device testing. Before enabling the flag for users, verify request creation and hospital details, matching push notifications, accept/decline, owner cancellation, donor privacy projections, and request expiry. Firebase Functions source no longer exports its request-expiry scheduler; apply the Functions source change when retiring any already-deployed expiry function, otherwise both schedulers may run temporarily. Expiry is idempotent, but the deployed schedule state must be checked.

### Stage 2 chat and notification pilot

The Stage 2 switch is independent and defaults to `false`. Chat message sends, read receipts, verified phone sharing, and their rate limits use the Worker directly; message writes from clients are denied by Firestore rules. Other Stage 2 workflows use Firebase callables until the Stage 2 switch is enabled. Worker-created notifications set `pushSentDirectly` before delivery, so `sendPushNotification` does not send them a second time. Keep the Firebase trigger deployed for notifications not created by the Worker.

Run the Worker unit suite, the Functions notification-trigger unit tests, and the Worker Firestore-emulator integration tests in PowerShell:

```powershell
npm.cmd --prefix workers/blood-connect-api test
npm.cmd --prefix functions test
firebase.cmd emulators:exec --only firestore --project demo-bloodbank "npm.cmd --prefix workers/blood-connect-api run test:emulator"
```

Run the app with Stage 2 routing enabled:

```powershell
flutter run --dart-define=CLOUDFLARE_STAGE2_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.<your-subdomain>.workers.dev
```

To roll back Stage 2 immediately, omit `CLOUDFLARE_STAGE2_ENABLED` or set it to `false`. The Firebase callable workflows and chat notification trigger remain active. The Worker honors `FIRESTORE_EMULATOR_HOST` only when `FIREBASE_PROJECT_ID` starts with `demo-`; production projects always use Google Firestore REST and OAuth.

### Stage 3 SOS, donation, and in-app call pilot

Stage 3 adds `createSosAlert`, `getSos`, `resolveSos`, inline SOS donor matching, `confirmDonation`, `donationHistory`, `acknowledgeDonation`, `disputeDonation`, `submitDonationDispute`, the existing-denial behavior of `getDonorContact`, and `createVoiceCallSession`, `getVoiceCallToken`, and `updateVoiceCallSession`. SOS matching tries radii of 5, 10, 25, then 50 km. Worker-created SOS and linked request documents carry `source: cloudflare`, so the Firebase SOS and emergency-alert triggers skip them. The app flag `CLOUDFLARE_STAGE3_ENABLED` defaults to `false`; Stage 1 and Stage 2 flags are independent, and Firebase callables remain the fallback when Stage 3 is disabled.

The donation record now stores `status: completed` and `completedAt` when the receiver confirms a donation. These fields are required by the existing acknowledgement and history-label workflows; the Firebase fallback writes the same fields.

#### In-app Agora calls

With `CLOUDFLARE_STAGE3_ENABLED=true`, the Flutter call service routes call session creation, token refresh, and call state updates through the Worker. It creates Agora legacy `006` RTC tokens with Web Crypto (no Agora server SDK in the Worker). The Worker checks that each call connects the request owner and a donor with an accepted assignment, including again when issuing a refreshed token. It also sends the incoming-call push directly, so the call flow does not depend on a Firebase Functions callable or notification trigger. With Stage 3 disabled, the existing Firebase callable path remains the fallback.

The Worker still uses Firebase Authentication, Firestore, and FCM; this change removes the Firebase Functions requirement for in-app call workflows, not those Firebase services. Configure `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` as Wrangler secrets, and keep the existing `FIREBASE_SERVICE_ACCOUNT` secret configured for Firestore and FCM. The Agora certificate must never be shipped in the Flutter app or stored in `wrangler.toml`.

In the Agora Console, open **Project Management → Project List**, select the project, and copy its **App ID**. In the same project's **App Certificate** section, enable the certificate if necessary and copy the **Primary Certificate**. From `workers/blood-connect-api`, run these commands and enter each value only at Wrangler's interactive prompt:

```powershell
npx wrangler secret put AGORA_APP_ID
npx wrangler secret put AGORA_APP_CERTIFICATE
```

These commands only configure secrets; they do not deploy the Worker. See [docs/voice-calling-setup.md](docs/voice-calling-setup.md) for the full setup and build commands.

Run Worker unit and Firestore-emulator tests from the repository root in PowerShell. The emulator requires Java 21:

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:Path = "$env:JAVA_HOME\bin;$env:Path"
npm.cmd --prefix workers/blood-connect-api test
firebase.cmd emulators:exec --only firestore --project demo-bloodbank "npm.cmd --prefix workers/blood-connect-api run test:emulator"
```

Enable the Stage 3A routing only for a staging build after verifying the emulator and real Firebase staging project. With this define enabled, SOS calls go to the Cloudflare Worker; without it, they go to the Firebase callable:

```powershell
flutter run -d chrome --dart-define=CLOUDFLARE_STAGE3_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.usman4009797.workers.dev
flutter build web --release --dart-define=CLOUDFLARE_STAGE3_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.usman4009797.workers.dev
flutter build apk --release --dart-define=CLOUDFLARE_STAGE3_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.usman4009797.workers.dev
```

Roll back by omitting `CLOUDFLARE_STAGE3_ENABLED` or setting it to `false`. The real FCM service, Firebase staging project, and physical-device flow must be tested separately; emulator tests do not establish their behavior.

#### SOS voice calls and SMS fallback

The SOS call feature is disabled unless `SOS_VOICE_CALLS_ENABLED = "true"` is set in `workers/blood-connect-api/wrangler.toml`. The defaults are `SOS_CALL_COOLDOWN_HOURS = "24"` and `SOS_MAX_CALLS_PER_ALERT = "20"`. Cooldown accepts zero and fractional hours; for example, `"0.017"` is about one minute and `"0"` disables the cooldown for development. Each donor can be called at most once for one SOS. Only notified donors who explicitly opted in and have a Firebase-verified phone matching their saved private contact can be called or receive the SMS fallback. SMS is sent after a no-answer/busy/failed/cancelled call, or when that donor has no push token. A donor number is returned to the SOS receiver only after that donor accepts.

`TWILIO_WEBHOOK_BASE_URL` is the public HTTPS Worker URL used to construct webhook URLs and validate `X-Twilio-Signature`. It is a non-secret Wrangler variable. Keep its hostname aligned with the deployed Worker URL and set `ALLOWED_ORIGINS` to the actual web app origins before enabling web builds. Do not turn voice calls on before the webhook host, Twilio account, verified phone consent, and staging test are ready.

Set these Worker secrets interactively from the repository root. Wrangler prompts for each value; do not put credentials in command arguments, source files, chat, or logs:

```powershell
npx wrangler secret put FIREBASE_SERVICE_ACCOUNT --config workers/blood-connect-api/wrangler.toml
npx wrangler secret put TWILIO_ACCOUNT_SID --config workers/blood-connect-api/wrangler.toml
npx wrangler secret put TWILIO_AUTH_TOKEN --config workers/blood-connect-api/wrangler.toml
npx wrangler secret put TWILIO_FROM_NUMBER --config workers/blood-connect-api/wrangler.toml
```

`FIREBASE_SERVICE_ACCOUNT` is required for Firestore and FCM. The three `TWILIO_*` secrets are required only when voice/SMS is enabled. For local-only development, put equivalents in the ignored `workers/blood-connect-api/.dev.vars`; never commit that file. Keep `SOS_VOICE_CALLS_ENABLED = "false"` in production until explicitly approved.

After review, the exact Worker deploy and live-log commands are:

```powershell
npx wrangler deploy --config workers/blood-connect-api/wrangler.toml
npx wrangler tail blood-connect-api --format pretty
```

These are instructions only; do not deploy directly from this checkout without confirming the target project, allowed origins, Worker URL, secrets, and change approval. Build/run the Stage 3 app with:

```powershell
flutter run -d chrome --dart-define=CLOUDFLARE_STAGE3_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.<your-subdomain>.workers.dev
flutter run --dart-define=CLOUDFLARE_STAGE3_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.<your-subdomain>.workers.dev
```

Manual staging check with two real phones and one web browser:

1. Deploy only to an approved staging Firebase/Worker project. Start `wrangler tail` and confirm the Worker is reachable at `/health`. Leave voice calls disabled first.
2. Sign in on Phone 1 as the receiver and Phone 2 as an approved, eligible donor with a verified device token. Open the SOS form on Phone 1, check the prefilled blood group/location, confirm the alert, and verify Phone 2 receives a push. Tap the push; the full-screen donor alert should open. The donor must not see the receiver's number.
3. Accept on Phone 2. Confirm Phone 1's live timeline updates and shows the donor's first name and blood group. Only now should the receiver see the donor phone number and a working dialer action.
4. Open the receiver's SOS status in the browser. Confirm timeline counts and radius steps update, refresh/retry works when the Worker is made temporarily unreachable, and the number remains hidden before acceptance. Resolve/cancel the SOS and confirm the donor can no longer respond.
5. To check voice/SMS in staging, first configure all four secrets, set a short cooldown if desired (for example `SOS_CALL_COOLDOWN_HOURS = "0.017"`), and enable voice only after every opted-in test donor consents. Trigger a fresh SOS. The donor should hear the short prompt and can press 1; the receiver sees acceptance. On a separate controlled run, simulate no-answer/busy and confirm one SMS fallback. Twilio usage may incur charges.
6. In `wrangler tail`, expect sanitized entries such as `[sos] creation completed`, `[sos-notifications] dispatch completed` with aggregate donor/push/call counts, and `[sos] Twilio callback processed` with only route/status/result fields. Never expect coordinates, phone numbers, tokens, or user/SOS IDs in logs. Invalid webhook signatures should receive HTTP 403 and must not update call records.

Do not use production phone numbers or enable voice calls for the first manual run. Keep `SOS_VOICE_CALLS_ENABLED = "false"` unless explicitly testing consented staging accounts.

The chat message rule now denies direct client writes; the authenticated Worker performs accepted-participant, blocking, length, and spam checks before writing. Review and deploy the rules change to staging together with indexes (not as a workaround for permission errors). Deploy the Worker only after verifying the target project and Worker secrets:

```powershell
$FirebaseProject = "replace-with-approved-staging-project"
firebase deploy --project $FirebaseProject --only firestore:rules,firestore:indexes
npx wrangler deploy --config workers/blood-connect-api/wrangler.toml
npx wrangler tail blood-connect-api --format pretty
```

The Worker config currently contains the `blood-bank-98037` Firebase project and production Worker vars, so the Wrangler command deploys that configured Worker; do not run it until the intended target is confirmed. Deploy Cloud Functions only when using the Firebase SOS fallback (Stage 3 disabled) or other Firebase callable workflows:

```powershell
$FirebaseProject = "replace-with-approved-staging-project"
firebase deploy --project $FirebaseProject --only functions
```

Cloud Functions deployment requires a Blaze plan. If the Worker's service-account secret is not configured, set it interactively (never paste it into source code or chat):

```powershell
npx wrangler secret put FIREBASE_SERVICE_ACCOUNT --config workers/blood-connect-api/wrangler.toml
```

Do not deploy Firestore rules as a workaround for permission errors.

## Firebase rollout

Use a staging Firebase project first. For this donor-search/SOS task, deploy indexes separately; do not deploy rules to work around permission errors. Deploy Functions only when the Firebase fallback is intentionally used and the project is on Blaze:

```powershell
$FirebaseProject = "replace-with-approved-staging-project"
firebase deploy --project $FirebaseProject --only firestore:indexes
firebase deploy --project $FirebaseProject --only functions
```

Required console/operator configuration includes:

- Email/Password and Phone Authentication, authorized domains, reCAPTCHA, Android SHA fingerprints, and FCM credentials.
- App Check registration and metrics review before enforcement.
- Cloudflare Worker secrets `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` for in-app voice calls. In the Agora Console, open **Project Management**, select the app, and find the **App ID** and **App Certificate** under the app's configuration/security details. The App Certificate must be enabled for the project. Set them from `workers/blood-connect-api` (Wrangler prompts for each value; do not put values in the command line):

  ```powershell
  npx wrangler secret put AGORA_APP_ID
  npx wrangler secret put AGORA_APP_CERTIFICATE
  ```

  With `CLOUDFLARE_STAGE3_ENABLED=true`, session creation, accepted-participant checks, token refresh, and call state updates use the Worker. It creates the same Agora `006` RTC tokens using Web Crypto. With the flag off, the existing Firebase callable fallback remains in use.
- Optional Twilio values and `TWILIO_AUTH_TOKEN` only if SMS fallback is enabled.
- A managed support mailbox through `--dart-define=SUPPORT_EMAIL=...`.
- Backups, migration review, indexes, rollback procedures, and admin account setup.

Never place service-account keys, Firebase CLI config, `.env` files, Agora certificates, Twilio tokens, keystores, or `android/key.properties` in Git.

## Android release

Current app version: `1.0.0+2`.

Release signing requires the private files `android/upload-keystore.jks` and `android/key.properties`. `android/app/build.gradle.kts` fails the build when `key.properties` is missing and never falls back to the debug key.

```powershell
$env:JAVA_HOME = "C:\Program Files\Android\Android Studio\jbr"
$env:GRADLE_USER_HOME = "C:\Users\premier\.gradle"
cd android
.\gradlew.bat signingReport
cd ..
flutter build appbundle --release
```

Back up the keystore and properties file in encrypted private storage. Losing the keystore prevents future updates to the same Play application.

## Current limitations and release checks

- Production Firebase deployment and console settings require operator verification.
- Real-device FCM, Agora audio, token renewal, busy calls, background/terminated incoming calls, location/microphone/notification permissions, and accessibility still require device validation.
- Admin abuse-flag visibility depends on the available backend account/report schema.
- Stage H visual polish is incomplete across some screens and requires responsive light/dark/Urdu review.
- The app does not provide hospital inventory, clinical blood-stock management, medical clearance, or emergency dispatch.

See the stage reports in `docs/` and `docs/app-review-2026-10-06.md` for implementation evidence, deployment notes, rollback guidance, and manual checklists.
