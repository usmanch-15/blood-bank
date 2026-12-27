# Blood Connect — Smart Blood Bank

> **"Every Drop Matters, Every Life Counts."**

Blood Connect is a cross-platform Flutter application backed by Firebase and Cloudflare Workers that connects blood receivers with compatible, available donors in real time. It streamlines blood request creation, distance-based donor discovery, request tracking, in-app chat, Agora voice calling, donation confirmation, and administrative oversight.

> **Medical Disclaimer:** Blood Connect is a coordination platform. Compatible blood group matching is not medical clearance—qualified healthcare staff must confirm final donor eligibility before any donation.

---

## Table of Contents

1. [Key Features](#key-features)
2. [Core Workflows](#core-workflows)
3. [Architecture & Technology Stack](#architecture--technology-stack)
4. [Project Structure](#project-structure)
5. [Setup & Configuration](#setup--configuration)
6. [Running & Building](#running--building)
7. [Testing & Verification](#testing--verification)
8. [Security & Deployment Notes](#security--deployment-notes)
9. [Screenshots](#screenshots)
10. [Team & Contributors](#team--contributors)
11. [Repository & License](#repository--license)

---

## Key Features

### Donors
- **Availability & Opt-In Location Sharing:** Toggle donation availability and opt-in approximate location sharing (within Pakistan bounds) to appear in nearby receiver searches.
- **Request Discovery & Invitations:** Browse compatible blood requests (`For you`), direct invitations (`Invitations`), response history (`My responses`), and active commitments (`Active donation`) with radius filters (`5 km`–`1000 km`).
- **Live Trip Sharing & Confirmation:** Share opt-in live trip status (`Start trip and share location`), withdraw from a commitment, and view donation history, eligibility status (90-day interval), appointments, rewards, and certificates.
- **Bilingual UI:** English and Urdu (`en` / `ur`) localization with light and dark theme support.

### Receivers
- **Blood Request Form & Hospital Pinning:** Create blood requests with blood group, units required, urgency level, deadline, contact number, and OpenStreetMap hospital selection.
- **SOS Emergency Alerts:** Trigger urgent SOS alerts with tiered radius matching and status tracking.
- **Nearby Donor Discovery & Actions:** View compatible available donors on an interactive OpenStreetMap and inline list with distance estimates, **Send request**, **Chat**, and **Call in app** actions.
- **Donation Confirmation & Disputes:** Confirm completed donations, track unit fulfillment (`pending` → `accepted` → `partially_fulfilled` / `fulfilled`), and manage disputes.

### Admins
- **Web Admin Console (`/admin/login`, `/admin/dashboard`):** Role-guarded dashboard (`role == 'admin'` and `status == 'approved'`) featuring:
  - **Analytics Overview:** Real-time donor counts, open/fulfilled requests, pending verifications, response/fulfillment rates, blood group & date-window filters, and request status breakdown.
  - **Management Modules:** Users, Blood Requests, Donations, Emergency Review, Verification Review, Flagged/Reports, Notifications, and paginated exports.

---

## Core Workflows

1. **Blood Request & Matching:** Receivers submit a request via `createBloodRequest` on the Cloudflare Worker, which validates hospital coordinates, checks rate limits and duplicate submissions, persists to `blood_requests/{requestId}`, and dispatches matching donor notifications.
2. **Location & OpenStreetMap Discovery:** Donor coordinates are stored only when `locationSharingEnabled == true` inside Pakistan (`lat: 23.5–37.1`, `lng: 60.8–77.9`). Receiver searches via `findDonors` return privacy-rounded coordinates (`2` decimal places) ranked by urgency weight and Haversine distance using `flutter_map` (`OpenStreetMap` tiles, no Google Maps billing/API key required).
3. **Acceptance & Donation Confirmation:** Donors accept one active request at a time via `acceptDonation` (enforcing eligibility, compatibility, and active commitment checks). Requesters confirm completed units via `confirmDonation`.
4. **Real-Time Chat:**
   - **Post-accept chat (Verified on physical devices):** `acceptDonation` creates `conversations/{requestId}_{donorId}`, allowing real-time Firestore messaging, unread counters, block/report controls, phone-number sharing consent, and push notifications (`notifyChatMessage`).
   - **Pre-accept chat (Implemented & unit-tested locally; pending Worker deployment):** `startPreAcceptChat` and `sendPreAcceptMessage` in `workers/blood-connect-api/src/workflows.js` allow authenticated pre-accept conversation creation and messaging through the Worker without weakening `firestore.rules`.
5. **Agora Voice Calling:** Server-issued RTC tokens (`createVoiceCallSession`, `getVoiceCallToken`, `updateVoiceCallSession`), deterministic channel/UID mapping, 45-second ring expiry cron (`expireVoiceCalls`), microphone permission checks, and FCM `incoming_call` notifications.

---

## Architecture & Technology Stack

Blood Connect uses a hybrid serverless architecture:
- **Flutter Client** (`Dart SDK ^3.7.0`) with `provider` state management and named routes.
- **Firebase:** Authentication, Cloud Firestore (source of truth + security rules), Cloud Storage, Cloud Messaging (FCM), Crashlytics, App Check, and Cloud Functions (`cloud_functions`).
- **Cloudflare Worker (`workers/blood-connect-api`):** Authenticated REST gateway (`ApiClient` with Firebase ID token bearer auth) using Firestore REST API, FCM HTTP v1, `jose` for JWT verification, `agora-token` for RTC token generation, and scheduled cron triggers (`*/15 * * * *` request expiry & appointment reminders, `* * * * *` voice-call expiry).

### Key Dependencies (`pubspec.yaml`)
- **UI & Localization:** `flutter_localizations`, `google_fonts: ^6.2.1`, `shimmer: ^3.0.0`, `fl_chart: ^0.69.0`, `intl: ^0.20.2`
- **Firebase:** `firebase_core: ^3.6.0`, `firebase_auth: ^5.3.1`, `cloud_firestore: ^5.4.4`, `firebase_messaging: ^15.1.3`, `firebase_storage: ^12.3.4`, `cloud_functions: ^5.1.3`, `firebase_crashlytics: ^4.3.10`, `firebase_app_check: ^0.3.2+10`
- **Maps & Location:** `flutter_map: ^7.0.2`, `latlong2: ^0.9.1`, `geolocator: ^13.0.1`, `geocoding: ^3.0.0`
- **Voice & Connectivity:** `agora_rtc_engine: ^6.6.4`, `permission_handler: ^11.4.0`, `connectivity_plus: ^6.1.4`, `http: ^1.2.2`
- **Utilities & Media:** `provider: ^6.1.2`, `shared_preferences: ^2.3.2`, `image_picker: ^1.1.2`, `pdf: ^3.11.1`, `printing: ^5.15.1`, `csv: ^6.0.0`, `share_plus: ^10.1.2`, `url_launcher: ^6.3.1`, `path_provider: ^2.1.4`

---

## Project Structure

```text
blood-bank/
├── android/                        # Android project, Gradle config, native launch screen & manifest
├── assets/
│   ├── icons/app_icon.png          # Brand app & splash icon
│   └── images/                     # Splash/brand imagery
├── lib/
│   ├── constants/                  # Colors, spacing, surfaces, theme, app constants
│   ├── controllers/                # Provider controllers (Auth, Donor, Receiver, Admin, Theme, Locale)
│   ├── core/                       # ApiClient, base controller, typed AppException hierarchy
│   ├── l10n/                       # English & Urdu localizations
│   ├── models/                     # UserModel, BloodRequestModel, DonationModel, ChatConversation, etc.
│   ├── screens/
│   │   ├── admin/web/              # Admin console, login, analytics, users, requests, reports
│   │   ├── auth/                   # Login, signup, OTP/verification
│   │   ├── communication/          # ChatInboxScreen, ChatScreen, VoiceCallScreen, CallHistoryScreen
│   │   ├── donor/                  # DonorDashboard, BloodRequestsHub, Appointments, Rewards, History
│   │   ├── maps/                   # NearbyDonorsMapScreen, HospitalLocationScreen
│   │   ├── receiver/               # ReceiverDashboard, BloodRequestForm, SosEmergencyScreen
│   │   ├── requests/               # RequestTrackingScreen, RequestListScreen
│   │   └── splash_screen.dart      # Branded startup screen & session bootstrap
│   ├── services/                   # AuthService, FirestoreService, WorkflowService, VoiceCallService, GeoLocationService
│   ├── utils/                      # AccountPolicy, AppFeedback, validators, formatters
│   ├── widgets/                    # Shared cards, guards, loading/empty/error states
│   └── main.dart                   # App initialization, providers, and named route table
├── functions/                      # Firebase Cloud Functions (Node.js 22)
├── workers/blood-connect-api/      # Cloudflare Worker API, auth, Firestore REST client, Agora & tests
├── test/                           # Flutter unit & widget tests
├── firestore.rules                 # Firestore security rules
├── firestore.indexes.json          # Composite Firestore indexes
└── storage.rules                   # Firebase Storage security rules
```

---

## Setup & Configuration

### Prerequisites
- Flutter SDK (`Dart ^3.7.0`) and Android SDK (Java 17 for Android builds; Java 21 for Firebase emulators)
- Node.js 22+ and npm
- Firebase CLI (`firebase-tools`) and Cloudflare Wrangler (`wrangler`)

### Environment & Secrets (Placeholders Only)
Never commit service-account JSONs, `.env` files, API certificates, or keystores.

1. **Cloudflare Worker (`workers/blood-connect-api/wrangler.toml`):**
   - Configure `[vars]`:
     - `FIREBASE_PROJECT_ID = "<YOUR_FIREBASE_PROJECT_ID>"`
     - `ALLOWED_ORIGINS = "http://localhost:5000,http://127.0.0.1:5000"`
     - `ENVIRONMENT = "production"`
   - Set required Worker secrets via Wrangler:
     ```powershell
     cd workers/blood-connect-api
     npx wrangler secret put FIREBASE_SERVICE_ACCOUNT
     npx wrangler secret put AGORA_APP_ID
     npx wrangler secret put AGORA_APP_CERTIFICATE
     ```
2. **Local Worker Development (`.dev.vars`, gitignored):**
   ```env
   ENVIRONMENT=local
   FIREBASE_PROJECT_ID=demo-bloodbank
   AUTH_EMULATOR_MODE=unsigned
   ```
3. **Android Release Signing (`android/key.properties`, gitignored):**
   ```properties
   storePassword=<YOUR_STORE_PASSWORD>
   keyPassword=<YOUR_KEY_PASSWORD>
   keyAlias=<YOUR_KEY_ALIAS>
   storeFile=<PATH_TO_KEYSTORE_JKS>
   ```
4. **Flutter Runtime Defines (Optional):**
   - `--dart-define=CLOUDFLARE_API_URL=https://<your-worker>.workers.dev`
   - `--dart-define=CLOUDFLARE_STAGE1_ENABLED=true`

---

## Running & Building

### Install Dependencies
```powershell
flutter pub get
npm.cmd ci --prefix workers/blood-connect-api
```

### Run on Android
```powershell
flutter run
```

### Run on Web (Chrome)
```powershell
flutter run -d chrome --web-port 5000
```
*(If your network/ISP blocks HTTP/3 UDP 443 and Chrome reports `net::ERR_QUIC_PROTOCOL_ERROR`, disable QUIC at `chrome://flags/#enable-quic` or pass `--web-browser-flag="--disable-quic"`.)*

### Build Android APKs
```powershell
# Debug APK
flutter build apk --debug

# Release APK (requires android/key.properties for release signing)
flutter build apk --release
```
Generated APK output path: `build/app/outputs/flutter-apk/app-release.apk`

---

## Testing & Verification

### Automated Checks
```powershell
# Flutter static analysis and widget/unit tests
flutter analyze
flutter test

# Cloudflare Worker unit & workflow tests
npm.cmd --prefix workers/blood-connect-api test
```

### Verified Results
- **Flutter `flutter test`:** `71` passed, `0` failed (validators, eligibility intervals, localization, form themes, narrow-screen accessibility at 200% text scale, Agora mic-permission guards, location bounds).
- **Cloudflare Worker `npm test`:** `55` passed, `0` failed (auth token verification, CORS, Firestore REST transactions/queries, request matching, appointment/hospital/reward/travel/certificate workflows, call sessions, and pre-accept chat tests).
- **Real-Device Testing (TECNO CK6n + Samsung A15):**
  - **Verified Working:** App startup & Firebase initialization, blood request creation (`createBloodRequest`), donor location sharing & matching, request acceptance (`acceptDonation`), donation confirmation (`confirmDonation`), real-time post-accept chat, and Agora call signaling (outgoing/incoming UI, RTC engine initialization, timeout/disconnect cleanup).
  - **Pending Deployment / Further Verification:** `startPreAcceptChat` and `sendPreAcceptMessage` are implemented and unit-tested locally (`workers/blood-connect-api`) but have not yet been deployed to the live Cloudflare Worker; live post-answer two-way Agora audio audibility requires an additional connected-call check.

---

## Security & Deployment Notes

- **Firestore Security (`firestore.rules`):**
  - Top-level `users/{uid}` documents omit sensitive contact fields; phone numbers and CNICs are stored under `users/{uid}/private/contact`.
  - `conversations/{conversationId}` disables client creation/deletion (`allow create, update, delete: if false;`), and message writes require active 2-participant membership and `liveChat(conversationId)`.
- **Cloudflare Worker Deployment:**
  ```powershell
  cd workers/blood-connect-api
  npx wrangler deploy
  ```
- **Firestore Rules / Indexes Deployment:**
  ```powershell
  firebase deploy --only firestore:rules,firestore:indexes
  ```

---

## Screenshots

*Screenshots are not stored in the repository. Add captures of the Donor Home, Receiver Blood Request Form, Find Nearby Donors Map, Real-Time Chat, Agora Voice Call, and Admin Analytics screens here once finalized:*

- `docs/screenshots/donor-home.png` *(placeholder)*
- `docs/screenshots/receiver-request-form.png` *(placeholder)*
- `docs/screenshots/nearby-donors-map.png` *(placeholder)*
- `docs/screenshots/admin-analytics.png` *(placeholder)*

---

## Team & Contributors

- **Muhammad Usman**
- **Hassan**

---

## Repository & License

- **Repository:** [https://github.com/usmanch-15/blood-bank](https://github.com/usmanch-15/blood-bank)
- **Contributions:** Open an issue or submit a pull request against `main` with clear reproduction steps and passing `flutter test` / `npm test` results.
- **License:** No `LICENSE` file is currently present in this repository. All rights remain with the project authors until a license is added.
