# In-app Agora calling

The Flutter call service uses the Cloudflare Worker for session creation, Agora token refresh, call state updates, and incoming-call push delivery when `CLOUDFLARE_STAGE3_ENABLED=true`. The Worker creates Agora legacy `006` RTC tokens with Web Crypto HMAC-SHA256; it does not use an Agora server SDK or Firebase Functions. It permits only a call between the blood request's requester and a donor with an accepted assignment, and checks that relationship again before issuing refreshed tokens.

The Worker still uses Firebase Authentication, Firestore, and FCM. Configure the existing `FIREBASE_SERVICE_ACCOUNT` Worker secret with access to the project's Firestore database and Firebase Cloud Messaging, and set `FIREBASE_PROJECT_ID` in `workers/blood-connect-api/wrangler.toml`. The Worker writes the incoming-call inbox record and sends its push directly, suppressing the Firebase notification trigger to avoid duplicate pushes.

## Agora credentials

1. Sign in to the [Agora Console](https://console.agora.io/).
2. Open **Project Management → Project List** and select the project used by the Flutter app.
3. Copy the project's **App ID**.
4. In that project's **App Certificate** section, enable the certificate if it is not already enabled, then copy the **Primary Certificate**.
5. From `workers/blood-connect-api`, configure the exact Worker secret names below. Wrangler prompts for the value; do not include the value in the command, source code, `wrangler.toml`, or logs.

```powershell
npx wrangler secret put AGORA_APP_ID
npx wrangler secret put AGORA_APP_CERTIFICATE
```

The Worker expects both `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` to be 32-character hexadecimal values. The App Certificate is server-only. These secret commands do not deploy the Worker.

## Enable the Worker call path

Run or build Flutter with the Stage 3 flag and the Worker URL:

```powershell
flutter run --dart-define=CLOUDFLARE_STAGE3_ENABLED=true --dart-define=CLOUDFLARE_API_URL=https://blood-connect-api.<your-subdomain>.workers.dev
```

For web builds, add the app's origin to `ALLOWED_ORIGINS` in the Worker configuration. The Worker call endpoint also requires Firebase ID-token authentication and a configured Firebase project/service account.

When Stage 3 is `false` or omitted, Flutter continues using the Firebase callable fallback. When it is `true`, call session creation, token refresh, call state updates, and incoming-call push delivery use the Worker. Other Firebase-backed app services are not moved by this call change.

## Validation and operational notes

- The requester can call only a donor whose assignment is accepted; a donor can call only the request's requester. The Worker enforces this on session creation and token refresh.
- Both participants must have active accounts. Sessions and Agora token privileges expire after one hour.
- The incoming-call notification contains no phone number. Worker logs contain only the workflow name and sanitized error type.
- The Worker and Firebase project must already be configured and available. This setup avoids Firebase Functions for in-app call workflows; Firebase Authentication, Firestore, and FCM remain dependencies.
- No production deployment is performed by these instructions. Deploy only after confirming the target project, Worker URL, secrets, allowed origins, and approval.
