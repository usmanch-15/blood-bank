# Blood Connect — Performance, Security & Infrastructure Notes

## Implemented Locally (Codebase Ready, Not Yet Deployed)

- **Cloudflare Worker (`workers/blood-connect-api/src/`)**
  - **Circuit Breaker (`circuit_breaker.js`, `fcm.js`)**: Protects outbound FCM requests (`failureThreshold = 5`, `resetTimeoutMs = 30s`) while preserving 4xx `UNREGISTERED`/`NOT_FOUND` token invalidation.
  - **Cloudflare Turnstile Gate (`turnstile.js`, `index.js`)**: Validates `X-Turnstile-Token` / `turnstileToken` on `createBloodRequest`, `createSosAlert`, `submitReport`, and `suggestHospital` whenever `TURNSTILE_SECRET_KEY` is configured.
  - **Edge / Optional Redis Cache (`cache.js`)**: Short-TTL read-through cache for active awareness banners (`donorAwarenessBanners`), invalidated on `manageAwarenessBanner` writes. Uses Upstash Redis REST when configured; falls back to bounded per-isolate memory otherwise.
  - **Idempotency Keys (`workflows.js`, `index.js`, Flutter `ApiClient` / `WorkflowService`)**: Accepts `X-Idempotency-Key` and persists 24-hour transaction-guarded replay entries in `idempotency_keys` for retry-prone workflows (`createSosAlert`, `confirmDonation`, `createVoiceCallSession`, `redeemReward`, `submitReport`, `notifyRequest`).
  - **Expanded Rate Limiting & Sanitization (`workflows.js`, `index.js`)**: Adds throttling on `startPreAcceptChat` (`30/hr`), `sendPreAcceptMessage` (`60/5min`), `createVoiceCallSession` (`20/hr`), and `redeemReward` (`10/hr`), returns `429 Retry-After: 60`, strips ASCII control characters/`<`/`>`, and adds `X-Content-Type-Options: nosniff` + `Cache-Control: no-store`.

- **Flutter Client (`lib/`)**
  - **Search Debounce**: 250ms timer debounce on donor search (`nearby_donors_map_screen.dart`) and admin user search (`admin_web_users.dart`), plus existing hospital search debounce (`hospital_location_screen.dart`).
  - **Lazy Images & Skeleton Shimmers (`loading_shimmer.dart`, `awareness_banner_card.dart`)**: `LazyNetworkImage` uses bounded `cacheHeight`, `LoadingShimmer` placeholders, reduced-motion awareness, and error-safe `onBackgroundImageError` avatar fallbacks.
  - **Auto-Pagination (`paged_records.dart`)**: Configurable `pageSize`, custom empty icon, and automatic bottom-edge prefetch via `NotificationListener<ScrollNotification>`.
  - **Optimistic UI (`donor_dashboard_screen.dart`, `settings_screen.dart`)**: Immediate switch state feedback with automatic rollback and error reporting on Firestore failure.

---

## External Infrastructure Not Provisioned Yet (Do Not Assume Active in Production)

1. **Upstash Redis (Distributed Edge Cache)**: Set Cloudflare Worker secrets `UPSTASH_REDIS_REST_URL` and `UPSTASH_REDIS_REST_TOKEN` if global cross-isolate caching is required. Until set, caching remains per-isolate memory only.
2. **Cloudflare Turnstile**: Provision a Turnstile widget + set `TURNSTILE_SECRET_KEY` via Wrangler secrets and send the client widget token in `X-Turnstile-Token` / `turnstileToken`. Until configured, Turnstile enforcement is bypassed for local/dev workflows.
3. **Cloudflare Queues (Durable Background Fan-out)**: `wrangler.toml` does not bind a paid Cloudflare Queues producer; once upgraded to a paid Workers plan and bound as `BACKGROUND_QUEUE`, `callWorkflow` will enqueue post-commit events asynchronously.
4. **Firebase App Check**: Enable Play Integrity (Android) and reCAPTCHA Enterprise (Web) in the Firebase Console and initialize `FirebaseAppCheck.instance.activate(...)` before production hardening.
5. **Cloudflare Workers Global Anycast Routing**: Already provides edge distribution; traditional origin load balancers are not applicable unless a custom stateful origin server is added later.
