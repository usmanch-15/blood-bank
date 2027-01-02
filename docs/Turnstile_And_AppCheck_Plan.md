# Turnstile & Firebase App Check — Safe Frontend Integration Plan

*(Local preparation guide — external services and live console enforcement are NOT enabled yet.)*

---

## 1. Cloudflare Turnstile Frontend Integration Plan

### Backend Support Already Ready
- Worker middleware (`workers/blood-connect-api/src/turnstile.js`) enforces `X-Turnstile-Token` / `turnstileToken` verification against Cloudflare `siteverify` on:
  - `createBloodRequest`
  - `createSosAlert`
  - `submitReport`
  - `suggestHospital`
- Enforcement activates **only** when Cloudflare Worker secret `TURNSTILE_SECRET_KEY` is configured (`npx wrangler secret put TURNSTILE_SECRET_KEY`).
- Flutter `ApiClient` (`lib/core/api/api_client.dart`) already accepts an optional `turnstileTokenProvider` hook that injects `X-Turnstile-Token` headers, and Worker CORS allows `X-Turnstile-Token`.

### Planned Web Frontend Integration (Flutter Web)
1. **Add Turnstile API Script to `web/index.html`** (only when ready to enforce):
   ```html
   <script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit" async defer></script>
   ```
2. **Build-Time Configuration Flag:**
   - Pass `--dart-define=TURNSTILE_SITE_KEY=<public_site_key>` without hardcoding production keys in source defaults.
3. **Challenge Helper (`kIsWeb`):**
   - When `TURNSTILE_SITE_KEY` is non-empty, mount an invisible/managed Turnstile container via JS interop (`dart:js_interop` / `web`) before invoking protected write workflows (`createBloodRequest`, `createSosAlert`, `submitReport`, `suggestHospital`) and pass the one-time token through `ApiClient(turnstileTokenProvider: ...)`.
   - Reset the Turnstile widget immediately after each submission (Turnstile tokens are single-use with 300s expiry).

### Planned Android Native Strategy
- Rather than injecting an interactive Turnstile WebView into urgent mobile SOS flows, use **Firebase App Check (Play Integrity)** for seamless native attestation on Android and reserve Turnstile primarily for Web forms.

---

## 2. Firebase App Check Integration Plan

### Existing Code Ready (Gated Behind Build Flag)
- Dependency `firebase_app_check: ^0.3.2+10` is already present in `pubspec.yaml`.
- `lib/services/firebase_runtime.dart` activates `FirebaseAppCheck.instance.activate(...)` only when `--dart-define=ENABLE_APP_CHECK=true` is passed:
  - Android: `AndroidProvider.debug` (debug) / `AndroidProvider.playIntegrity` (release)
  - Web: `ReCaptchaV3Provider(RECAPTCHA_SITE_KEY)`
- `ApiClient` (`getOptionalAppCheckToken()`) attaches `X-Firebase-AppCheck` automatically when `ENABLE_APP_CHECK=true`.
- Worker `verifyAppCheckIfConfigured` (`workers/blood-connect-api/src/app_check.js`) verifies `X-Firebase-AppCheck` JWTs via Firebase App Check JWKS when Worker env `ENFORCE_APP_CHECK=true` and `FIREBASE_PROJECT_NUMBER` are configured.

### Console Steps Before Enabling Flags
1. Register Android release & debug SHA-256 certificates in **Firebase Console -> App Check** with **Play Integrity**.
2. Register the Web domain with reCAPTCHA v3 / Enterprise and obtain `RECAPTCHA_SITE_KEY`.
3. Test in **Monitoring (unenforced)** mode first before switching Firebase services to **Enforced** and setting `ENFORCE_APP_CHECK=true` in `wrangler.toml` / secrets.
