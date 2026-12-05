# Blood Connect – Data Contract (v1)

Single source of truth for Firestore shapes, enum values and trust boundaries.
Every screen, model, rule and Cloud Function must follow this file. Change it first, then the code.

## Trust boundary

- The client may only write data the user owns and that cannot be used to cheat.
- **Server-only (Cloud Functions, Admin SDK):** accepting/confirming donations, awarding points,
  changing `lastDonationDate`, `totalDonations`, `rewardPoints`, `role`, `accountStatus`,
  `verificationStatus`, request `status` transitions beyond owner cancel, creating `donations` docs.
- Admin = `users/{uid}.role == 'admin'`, set only from the Firebase console / Admin SDK.

## Enums (lowercase snake_case strings everywhere)

| Name | Values |
|---|---|
| bloodGroup | `A+` `A-` `B+` `B-` `AB+` `AB-` `O+` `O-` |
| role | `user` `admin` |
| accountStatus | `active` `suspended` |
| verificationStatus | `unverified` `pending` `verified` `rejected` `revoked` |
| urgency | `critical` `urgent` `normal` `low` (weights 4/3/2/1) |
| requestStatus | `pending` `accepted` `partially_fulfilled` `fulfilled` `cancelled` `expired` |
| reviewStatus | `not_required` `pending_review` `approved` `rejected` `flagged` `clarification` |
| commitmentStatus | `accepted` `agreed` `awaiting_confirmation` `completed` `declined` `withdrawn` `released` |
| donationStatus | `accepted` `completed` `cancelled` `disputed` |
| appMode (local only) | `donor` `receiver` |

## Collections

### `users/{uid}` — readable by any signed-in user (contains NO phone/CNIC/exact location)
| Field | Type | Client writable |
|---|---|---|
| uid, email | string | create only |
| name | string | yes |
| bloodGroup | bloodGroup | yes |
| role | role | create only, must be `user` |
| isDonor, isReceiver | bool | yes |
| isAvailable | bool | yes |
| shareLocation | bool | yes |
| approxLat, approxLng | double? (rounded to 2 decimals ≈ 1 km) | yes |
| city | string? | yes |
| profileImageUrl | string? | yes |
| lastDonationDate | Timestamp? | **no** (null at create) |
| totalDonations | int | **no** (0 at create) |
| rewardPoints | int | **no** (0 at create) |
| accountStatus | accountStatus | **no** (`active` at create) |
| verificationStatus | verificationStatus | **no** (`unverified` at create) |
| notificationPrefs | map<string,bool> | yes |
| createdAt | Timestamp | create only |
| lastLoginAt | Timestamp | yes |

### `users/{uid}/private/contact` — owner + admin only
| Field | Type |
|---|---|
| phone | string, normalized `+923XXXXXXXXX` |
| cnic | string? 13 digits, no dashes |
| phoneVerified | bool |

### `blood_requests/{requestId}` — doc id = client-generated idempotency key
Fields: requesterId, requesterName, patientName, patientAge, patientGender, bloodGroup, urgency,
unitsNeeded (1–10), unitsFulfilled (server), hospitalName, hospitalAddress, hospitalLat, hospitalLng,
notes, requiredBy (Timestamp), status, reviewStatus, isSos, createdAt, updatedAt.
Create rule: `status == 'pending'`, `unitsFulfilled == 0`, `requesterId == auth.uid`,
`reviewStatus == (urgency in [critical, urgent] ? 'pending_review' : 'not_required')`.
Owner may only change `status` to `cancelled` (plus `updatedAt`).

`blood_requests/{id}/private/details` — contactPhone; readable by requester, admin, and donors with a commitment (server-shared).
`blood_requests/{id}/commitments/{donorId}` — status (commitmentStatus), timestamps. Server-written.

### `donations/{requestId}_{donorId}` — server-written only (fixed ID prevents double credit)
donorId, requesterId, requestId, bloodGroup, hospitalName, donationDate, pointsEarned (50), status.

### `notifications/{id}` — userId, title, body, type, data map, read bool, createdAt. Owner may set `read` only.

## Business rules
- Points per confirmed donation: 50. Tiers: Bronze 0, Silver 1000, Gold 3000, Platinum 5000.
- Donation interval: 90 days, computed in UTC.
- Ranking score: urgencyWeight × 100 − distanceKm (Haversine).
- Compatibility (patient ← donors): A+ ← A+,A-,O+,O- · A- ← A-,O- · B+ ← B+,B-,O+,O- · B- ← B-,O- ·
  AB+ ← all · AB- ← A-,B-,AB-,O- · O+ ← O+,O- · O- ← O-.
- Password: ≥10 chars with upper, lower, digit, symbol. Phone: `03XXXXXXXXX` or `+923XXXXXXXXX`.

## v1.1 refinements (enforced by firestore.rules / storage.rules)
- `users/{uid}` create: keys limited to the table above; `createdAt` must be `serverTimestamp()`.
  Update: only client-writable fields may be added/changed; legacy fields
  (`phoneNumber`, `location`, `latitude`, `longitude`, `isEligible`) may only be deleted.
- `users/{uid}/private/contact.phoneVerified` may be `true` only when the caller's Auth token
  `phone_number` equals `phone` (i.e. after linking the phone credential and refreshing the token).
- `blood_requests` create: `createdAt == updatedAt == serverTimestamp()`, `requiredBy` in the future,
  `hospitalLat/Lng` optional (null/absent allowed), `isSos == false` (SOS requests are created only
  by the `createSosAlert` Cloud Function, which rate-limits 3/hour), caller's `accountStatus == 'active'`.
- `blood_requests/{id}/private/details` = `{requesterId, contactPhone}`, written in the same batch as
  the request; readable by requester, admin, or a donor whose commitment status is
  accepted/agreed/awaiting_confirmation/completed.
- Requests in `pending_review`/`rejected`/`flagged`/`clarification` are hidden from donor discovery
  client-side (docs remain readable by signed-in users; contact phone is never in them).
- Legacy request docs without `reviewStatus` are treated as `not_required`.
- `misuse_reports/{id}`: reporterId, reportedUserId?, requestId?, reportType
  (`fraud` `misuse` `fake_profile` `harassment` `other`), title, description, evidence?,
  status (`pending` `investigating` `resolved` `dismissed`), createdAt. Client creates with
  `status == 'pending'`; reporter + admin read; updates server-only.
- `blood_drives/{id}`: read by signed-in users, write server-only.
- Storage: `users/{uid}/profile/*` owner write, `image/*`, < 5 MB, signed-in read. Everything else denied.

## v2 — Cloud Functions API (region `asia-south1`, Node 22, TypeScript, `functions/`)

Dart client: `lib/services/functions_service.dart` (this is the binding signature list).
Every callable: require auth, caller `accountStatus == 'active'`; errors use HttpsError codes
(`unauthenticated`, `permission-denied`, `failed-precondition`, `resource-exhausted`, `not-found`,
`invalid-argument`) with a user-friendly English message.

| Callable | Payload | Returns | Rules |
|---|---|---|---|
| acceptRequest | requestId | {} | donor compatible + eligible (90 d UTC) + available; ≤1 active commitment across all requests; request status pending/accepted/partially_fulfilled, reviewStatus not_required/approved, not expired; active commitments < unitsNeeded−unitsFulfilled. Creates commitment (status accepted), request status → accepted, notifies requester. Transaction. |
| declineRequest | requestId | {} | writes `blood_requests/{id}/declines/{uid}`; also marks a pending invite declined |
| updateCommitment | requestId, action agree\|ready\|withdraw | {} | accepted→agreed→awaiting_confirmation; withdraw from accepted/agreed/awaiting_confirmation; notifies requester |
| releaseDonor | requestId, donorId | {} | requester only; active commitment → released |
| confirmDonation | requestId, donorId | {donationId} | requester or admin; commitment must be awaiting_confirmation; donor re-checked eligible+compatible; creates `donations/{requestId}_{donorId}` (idempotent); donor rewardPoints +50, totalDonations +1, lastDonationDate = now; request unitsFulfilled +1, status partially_fulfilled/fulfilled; commitment completed. Single transaction. |
| discoverRequests | lat,lng,radiusKm(5–1000),urgency?,cursor?,limit | {requests:[request fields + id, distanceKm], nextCursor} | only compatible with caller's group, open, not expired, reviewStatus not_required/approved, not declined by caller, not own. Ranked by score. Hospital coords rounded 2dp. |
| findDonors | lat,lng,bloodGroup,radiusKm,urgency,requestId?,cursor?,limit | {donors:[{uid,name,bloodGroup,approxLat,approxLng,distanceKm,profileImageUrl,verified}], nextCursor} | available, active, shareLocation, eligible, compatible, within radius, not caller, not in `notReadyDonors` of requestId. |
| inviteDonor | requestId, donorId | {} | requester only; writes `blood_requests/{id}/invites/{donorId}` {donorId, requesterName, status:'pending', createdAt} + notification. |
| createSosAlert | lat,lng,bloodGroup,hospitalName,hospitalAddress,unitsNeeded,patientName,contactPhone | {sosId, requestId} | rate limit 3/hour/user (`rate_limits`). Creates linked request (urgency critical, isSos true, reviewStatus approved) + private details + `sosRequests/{id}` {requesterId, requestId, lat, lng, bloodGroup, status:'active', radiusStepKm, notifiedDonorIds, createdAt}. Notifies donors at 5 km immediately; scheduled job widens 10/25/50 km every 5 min while active. |
| resolveSos | sosId | {} | owner; status resolved; cancels linked request if not fulfilled |
| reviewEmergencyRequest | requestId, decision approve\|reject\|flag\|clarification, note | {} | admin only; reject releases donors + resolves linked SOS; audit_logs entry |

Triggers / schedules:
- `onRequestCreated` (blood_requests create): if reviewStatus in not_required/approved → notify compatible eligible available donors within 25 km (max 100); pending_review → notify admins.
- `onRequestReviewed` (update to approved) → notify donors as above.
- `onNotificationCreated` (notifications create) → FCM to tokens in `devices/{uid}.tokens`; prune invalid tokens.
- `expireRequests` every 30 min → open requests past requiredBy → expired; active commitments → released.
- `escalateEmergencyReviews` every 15 min → pending_review older than 2 h → notify admins once.
- `dailyEligibilityCheck` 09:00 Asia/Karachi → donors whose 90 days ended yesterday→today get a notification.
- `sosWidenRadius` every 5 min.

New collections:
- `devices/{uid}` {tokens: string[], updatedAt} — owner read/write (only these keys).
- `blood_requests/{id}/invites/{donorId}`, `/declines/{uid}`, `/notReadyDonors/{donorId}`, `/events/{id}` — server-written; invites readable by requester + that donor.
- `sosRequests/{id}` — server-written; readable by owner, admin, notified donors.
- `rate_limits/{uid}_{action}`, `audit_logs/{id}` — server only (admin read audit_logs).
- Commitment docs carry `donorId`, `requestId`, `updatedAt` (needed for collection-group queries).
- Notification `type` values: new_request, invitation, donor_accepted, donor_agreed, donor_ready, donor_withdrew, donor_released, donation_confirmed, request_review, request_expired, sos_alert, eligible_again, admin_broadcast, chat_message (v3). `data` carries `requestId` / `sosId` (chat: `conversationId` + `requestId`) for tap routing.

## v3 — Chat (spec 6.6)

Private chat per (request, committed donor). Voice calls are out of scope (need Agora); "Call" opens the
dialer (`tel:`) with a number the other party chose to share.

`conversations/{requestId}_{donorId}` — **server-written only**; readable by participants (+ admin, for
misuse investigation).

| Field | Type |
|---|---|
| requestId, requesterId, donorId | string |
| participants | [requesterId, donorId] |
| participantNames | map uid → name (requester from request.requesterName, donor from commitment.donorName) |
| requestBloodGroup, hospitalName | string (inbox display) |
| lastMessage | string preview (≤120 chars; phone share → "Shared a phone number") |
| lastMessageAt | Timestamp (= createdAt until the first message; inbox order) |
| lastSenderId | string? (null for system messages) |
| unread | map uid → int |
| lastReadAt | map uid → Timestamp (seen ticks: ✓✓ when other's lastReadAt ≥ message createdAt) |
| sharedPhones | map uid → `+923XXXXXXXXX` (set by sharePhoneNumber) |
| blockedBy | uid[] — any entry blocks sending for both sides; only the blocker can remove it |
| closed, closedReason | bool, `request_fulfilled` `request_cancelled` `request_expired` `commitment_withdrawn` `commitment_released` … |
| createdAt | Timestamp |

Open iff commitment status ∈ accepted/agreed/awaiting_confirmation/completed **and** request status ∈
pending/accepted/partially_fulfilled. A closed chat is read-only; it reopens if the donor re-accepts.

`conversations/{id}/messages/{mid}`: senderId, type `text` | `phone_share` | `system`, text (≤2000),
createdAt (serverTimestamp). Client may create only `{senderId == auth.uid, type 'text', text 1–2000
non-blank, createdAt == request.time}` when an active participant, chat not closed, `blockedBy` empty.
No client update/delete. `phone_share` and `system` (senderId `system`) are server-written.

Triggers:
- `onCommitmentWrittenChat` (blood_requests/{rid}/commitments/{did} write, status change) → reconcile:
  create the conversation when the commitment becomes active; close / reopen with a system message.
- `onRequestClosedChat` (request status leaves the open set) → close all its conversations.
- `onChatMessageCreated` → lastMessage/lastMessageAt/lastSenderId; for text/phone_share increment the
  other participant's `unread` and write a `chat_message` notification (title = sender name,
  data {conversationId, requestId}) → push via onNotificationCreated.

Callables (all: active caller, participant, payload `{conversationId}` unless noted):

| Callable | Payload | Returns | Effect |
|---|---|---|---|
| markConversationRead | conversationId | {} | unread[uid]=0, lastReadAt[uid]=now; marks this chat's unread `chat_message` notifications read |
| blockUser / unblockUser | conversationId | {} | add / remove caller in blockedBy |
| reportConversation | conversationId, reason (`fraud` `misuse` `fake_profile` `harassment` `other`), details? (≤2000) | {reportId} | `misuse_reports` doc {reporterId, reportedUserId = other party, requestId, conversationId, reportType = reason, title "Chat report", description, evidence `conversations/{id}`, status pending, createdAt} |
| sharePhoneNumber | conversationId | {shared, alreadyShared} | reads `users/{uid}/private/contact.phone` (failed-precondition if none); chat must be open and unblocked; sets sharedPhones[uid] and posts a `phone_share` message (once per number) |

Index: `conversations` participants CONTAINS + lastMessageAt DESC (inbox:
`where participants array-contains uid orderBy lastMessageAt desc`).

## v3 — Account & settings

Callables (functions/src/callables/account.ts; Dart client `lib/services/account_service.dart`).
Both require sign-in only (the profile doc may be missing).

| Callable | Payload | Returns | Rules |
|---|---|---|---|
| exportMyData | {} | {exportedAt, format:'blood-connect-export/v1', uid, email, profile, privateContact, requests[] (+contactPhone), commitments[] (+requestId), donations[], donationsReceived[], misuseReports[], registeredDevices} | Own data only; timestamps as ISO strings. |
| deleteAccount | {confirm:'DELETE'} | {requestsClosed, commitmentsWithdrawn} | Token `auth_time` ≤ 15 min old (client re-auths first) else `failed-precondition`; suspended → `permission-denied`. Withdraws the caller's active commitments (requester notified `donor_withdrew`); own requests: `requesterName` → `"Deleted user"`, `private/details` deleted, open ones → `cancelled` with donors released; active `sosRequests` → resolved; deletes `users/{uid}`, `private/contact`, `devices/{uid}`, own `notifications`, Storage `users/{uid}/`; `audit_logs` {action:'delete_account', actorId, targetType:'user', targetId, counts}; deletes the Auth user last. Donations, commitments and misuse reports are kept. Chat data (if any) is not touched by this callable. |

`users/{uid}.notificationPrefs` keys written by Settings (all bool, missing = on):
`enabled` (UI master switch only), `sos`, `bloodRequests`, `rewards`, `announcements`; the legacy keys
`donationUpdates` (= rewards) and `bloodDrives` (= announcements) are mirrored. The backend has no master
switch, so turning `enabled` off writes every category false. Transactional notifications are always sent.

Settings → "Share my approximate location" off writes `{shareLocation:false, approxLat:null, approxLng:null}`.

Local-only (SharedPreferences): `theme_mode` (`light|dark|system`), `app_locale` (`en|ur`; Urdu is RTL), `app_mode`.

## v3 — Admin (spec 4.3, 6.10, 6.2 verification + banners)

Web panel: Flutter Web route `/admin/login` (email + password, then `role == 'admin'` check; non-admins
are signed out). `/admin` is wrapped in `AdminGuard` (signed out → admin login). Code:
`lib/screens/admin/**`, client `lib/services/admin_service.dart`, server `functions/src/callables/adminPanel.ts`
(+ pure logic `functions/src/services/adminLogic.ts`).

Every admin callable: signed in, `accountStatus == 'active'`, `users/{uid}.role == 'admin'` (server-read,
never an email list), and writes `audit_logs/{id}` {action, actorId, targetType, targetId, …, createdAt}.

| Callable | Payload | Returns | Notes |
|---|---|---|---|
| adminAnalytics | from?, to? (ISO, ≤366 d, default last 30 d), bloodGroup?, refresh? | {totals{users,requests,donations,activeUsers30d}, requestsByStatus, requestsByBloodGroup, requestsByUrgency, donationsDisputed, donors{total,available,verified,active30d,byBloodGroup}, queues{pendingReviews,pendingVerifications,openReports}, range, bloodGroup, computedAt, cached, truncated} | cached in `admin_cache/{key}` for 5 min; breakdowns read ≤5000 docs |
| adminSetUserStatus | uid, status active\|suspended, note? | {previousStatus,status} | not self / not admins; also disables the Auth user + revokes tokens |
| adminDeleteUser | uid, note (required) | {requestsCancelled, commitmentsWithdrawn} | not self / not admins; withdraws active commitments, cancels open requests (donors released, SOS closed), deletes users doc + private/contact + devices + notifications, then the Auth user. Donations/reports kept |
| replyEmergencyClarification | requestId, note | {} | **requester** (not admin); reviewStatus clarification → pending_review, stores `clarificationReply`, notifies admins |
| adminRequestAction | requestId, action close\|cancel, note | {status} | open requests only; close → `fulfilled`, cancel → `cancelled`; sets adminAction/adminNote; releases donors; notifies requester |
| submitVerification | documentType cnic\|donor_card\|medical_report\|other, filePaths[1..3] (`verification/{callerUid}/{file}`), note? | {verificationId} | **donor**; refused when status pending/verified; creates `verification_requests/{id}`, users.verificationStatus → pending; notifies admins |
| reviewVerification | verificationId, decision approve\|reject\|more_info_needed, note | {status} | request must be pending; user → verified / rejected / unverified; notifies donor |
| revokeVerification | uid, note | {} | user must be verified → revoked; approved requests → revoked; notifies donor |
| adminUpdateReport | reportId, status pending\|investigating\|resolved\|dismissed, note | {} | sets adminNotes, adminReviewedBy, reviewedAt, resolvedAt; notifies reporter (`report_update`) |
| sendBroadcast | title (≤100), body (≤1000), audience all\|donors\|receivers | {broadcastId, recipientCount, mutedCount} | writes `broadcasts/{id}`; fans out `admin_broadcast` notifications in batches of 400; skips suspended users and users with `notificationPrefs.announcements == false` |
| manageAwarenessBanner | action create\|update\|delete, bannerId?, banner? | {bannerId} | banner: titleEn (1–120), titleUr?, bodyEn (1–500), bodyUr?, imageUrl? (https), priority 0–100 (default 50), startAt?, endAt? (ISO), active (default true) |
| recordBannerEvent | bannerId, event view\|click | {counted} | **any active user**; live banners only; counted once per user/banner/day via marker `awareness_banners/{id}/events/{uid}_{yyyymmdd}_{event}` |
| exportPage | collection, cursor? (last doc id) | {collection, rows[≤500], count, nextCursor} | allowlist: users, blood_requests, donations, misuse_reports, verification_requests, awareness_banners, broadcasts, audit_logs. Strips phone/CNIC/token-like keys, legacy location, approxLat/Lng, notificationPrefs. Timestamps → ISO |

New collections (all server-written):
- `verification_requests/{id}` {userId, userName, bloodGroup, documentType, filePaths[], note, status
  pending\|more_info_needed\|approved\|rejected\|revoked, previousUserStatus, adminNote?, reviewedBy?, reviewedAt?,
  revokeNote?, createdAt, updatedAt} — owner reads own, admin reads all.
- `awareness_banners/{id}` {titleEn, titleUr, bodyEn, bodyUr, imageUrl, priority, startAt, endAt, active, viewCount,
  clickCount, createdBy, createdAt, updatedAt, updatedBy} — readable by signed-in users; `/events/*` not readable.
- `broadcasts/{id}` {title, body, audience, sentBy, status sending\|sent, recipientCount, matchedCount, createdAt, sentAt} — admin read.
- `admin_cache/{id}` — no client access.
- Extra fields: `blood_requests` clarificationReply, clarificationRepliedAt, adminAction, adminNote, adminActionBy,
  adminActionAt; `users` statusNote, statusChangedAt, statusChangedBy (server-only, like accountStatus);
  `misuse_reports` adminNotes, adminReviewedBy, reviewedAt, resolvedAt.
- Notification types added: `verification_update`, `report_update` (always delivered; inbox only, no tap target).
- Storage: `verification/{uid}/{file}` — owner create (no overwrite) image/* or application/pdf < 5 MB; owner + admin read.
- Indexes: blood_requests (reviewStatus, createdAt desc); verification_requests (status, createdAt desc) and
  (userId, createdAt desc); misuse_reports (status, createdAt desc).
- Donor app: profile "Get verified" → `VerificationUploadScreen`; donor home shows `AwarenessBanners`
  (active == true query, start/end/priority filtered client-side, Urdu text when the app locale is `ur`).
