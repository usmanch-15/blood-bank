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

Private chat per (request, committed donor). Voice calls: see v4 (Agora); in v3 "Call" opens the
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
`donationUpdates` (= rewards) and `bloodDrives` (= announcements) are mirrored. Turning `enabled` off writes
every category false. Server enforcement: see "v5 — Notification preferences" (master off = no push of any
notification type; inbox documents are still written).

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

## v4 — Certificates, disputes, rewards (spec 6.2, 6.10, 7, 11 P3)

Server: `functions/src/callables/donations.ts`, `functions/src/callables/rewards.ts`, pure logic
`functions/src/domain/rewards.ts`. Dart: `lib/services/certificate_service.dart`, `lib/services/rewards_service.dart`.

**Points.** `users.rewardPoints` = spendable balance. New server-only `users.lifetimePoints` = all points
ever earned; **the tier is computed from lifetimePoints**, so redeeming never drops a tier. A missing
`lifetimePoints` (users from before v4) means `lifetimePoints = rewardPoints`. `confirmDonation` now also
sets `lifetimePoints = (lifetimePoints ?? rewardPoints) + 50`; `redeemReward` freezes it before spending.
Clients can never write it (not in `userEditableFields`).

**Certificates.** Generated on the device (PDF "Donation Acknowledgement") for each `completed` donation:
app name, donor name, blood group, date, hospital, donation id, points, QR code with exactly
`BLOODBANK-CERT:<donationId>`, disclaimer "not a medical record". Download / print / share via `printing`.

| Callable | Payload | Returns | Rules |
|---|---|---|---|
| verifyCertificate | donationId (bare id or `BLOODBANK-CERT:<id>`) | valid → {valid:true, status, bloodGroup, donationDate (ISO), hospitalName, donorFirstName}; else {valid:false, reason not_found\|cancelled\|disputed\|invalid, status?} | **any signed-in user** (profile not required). Never returns uids, full name, request id or points. |
| verifyCertificateHttp (HTTP GET `?id=`) | — | same JSON | public, CORS on |
| acknowledgeDonation | donationId | {alreadyAcknowledged} | donor only; status completed; sets `acknowledgedAt` once |
| disputeDonation | donationId, reason `did_not_happen`\|`wrong_details`\|`blood_not_received`\|`other`, details? (≤2000, required for other) | {reportId} | donor or requester; **rate limit 5/hour/user** (`rate_limits/{uid}_dispute`, every validated attempt counts); status must be completed and never admin-reviewed. Donation → `status 'disputed'`, statusBeforeDispute, disputedAt, disputedBy, disputedByRole donor\|requester, disputeReason, disputeDetails, disputeReportId. Creates `misuse_reports` {reporterId, reportedUserId = other party, requestId, donationId, reportType **`donation_dispute`**, title "Donation dispute", description, disputeReason, evidence `donations/{id}`, status pending, createdAt}. Notifies the other party and admins (`donation_dispute`). Points stay until an admin decides. |
| adminResolveDispute | donationId, outcome `completed`\|`cancelled`, note | {status, pointsReversed} | admin; donation must be `disputed`. Sets status, disputeOutcome, disputeResolvedAt/By, disputeResolutionNote; linked report → resolved. `cancelled` reverses `pointsEarned` from rewardPoints and lifetimePoints and 1 from totalDonations (each floored at 0) **once** (`pointsReversed: true`). `lastDonationDate` is kept (donor safety). Audit `resolve_dispute`; notifies donor + requester. |
| manageRewardItem | action create\|update\|delete, itemId?, item? {title 1–100, titleUr? ≤100, description? ≤500, costPoints int 1–100000, stock int ≥0 or null = unlimited, active (default true)} | {itemId} | admin; audit `<action>_reward_item` |
| redeemReward | itemId | {redemptionId, rewardPoints} | active user; transaction: item exists + active, stock null or > 0, rewardPoints ≥ costPoints → rewardPoints −cost, lifetimePoints frozen, stock −1 (if limited), creates redemption. Errors `failed-precondition`. |
| adminUpdateRedemption | redemptionId, status fulfilled\|cancelled, note? | {status, refunded} | admin; redemption must be pending; cancel refunds costPoints (+1 stock) once; audit `redemption_<status>`; notifies user (`redemption_update`) |

Collections (server-written only):
- `reward_items/{id}` {title, titleUr, description, costPoints, stock (null = unlimited), active, createdAt,
  createdBy, updatedAt, updatedBy} — readable by signed-in users.
- `redemptions/{id}` {userId, userName, itemId, title, costPoints, status `pending`\|`fulfilled`\|`cancelled`,
  adminNote?, handledBy?, handledAt?, refunded?, createdAt, updatedAt} — owner + admin read.
- `donations` extra fields: acknowledgedAt, the dispute fields above, pointsReversed, pointsReversedAt.
- `misuse_reports.reportType` gains `donation_dispute` (server-created only; the client create rule is unchanged).
- Notification types added: `donation_dispute` (data donationId, requestId, reportId?), `redemption_update` (data redemptionId).
- Indexes: redemptions (userId, createdAt desc) and (status, createdAt desc); reward_items (active, costPoints asc).

## v4 — Live location (spec 6.7, 11: "the receiver sees the donor on the way, with a route and an arrival time")

Commitment fields (server-written by `updateTravelStatus`; missing = `none`):
`travelStatus` `none` | `on_the_way` | `arrived`, `onTheWayAt`, `arrivedAt` (Timestamps). `acceptRequest`
overwrites the commitment, so a re-accept starts again at `none`.

| Callable | Payload | Returns | Rules |
|---|---|---|---|
| updateTravelStatus | requestId, status `on_the_way`\|`arrived` | {travelStatus, changed} | caller's commitment must be `agreed`/`awaiting_confirmation` (else `failed-precondition`; none → `permission-denied`), request open. none → on_the_way → arrived (none → arrived allowed). Same status again = no-op (`changed:false`, no notification); arrived → on_the_way refused. Writes `events` {type: status}. Notifies requester `donor_on_the_way` ("Donor is on the way") / `donor_arrived` ("Donor has arrived"), data {requestId, donorId}. |

`live_locations/{requestId}_{donorId}` — **written by the donor client** (exact coordinates; the donor
consented and only this requester sees them):

| Field | Type |
|---|---|
| requestId, donorId (= auth uid), requesterId (= request.requesterId) | string |
| lat, lng | number (valid ranges) |
| accuracy, heading, speed | number? (metres, degrees, m/s) |
| updatedAt | `request.time` (serverTimestamp) |
| active | bool — client writes `true` with a position, or `{active:false, updatedAt}` to stop |
| stoppedReason, stoppedAt | server only: `arrived` `commitment_withdrawn` `commitment_released` `commitment_completed` `commitment_inactive` `request_closed` |

Rules: create/update with a position only when the request is open, the caller's commitment is
`agreed`/`awaiting_confirmation` with `travelStatus == 'on_the_way'`, `requesterId` matches the request, keys
limited to the table above, full `set` (no merge). The donor may always set `active:false`. Read: that donor,
that requester, admins (a missing doc reads as empty). No delete.

Client (`lib/services/live_location_service.dart`): consent dialog first (who sees it, when it stops);
writes at most every 10 s and only after moving ≥ 25 m, plus a 30 s heartbeat while stationary; Android uses
geolocator's location foreground service (ongoing notification, `FOREGROUND_SERVICE` +
`FOREGROUND_SERVICE_LOCATION`; no `ACCESS_BACKGROUND_LOCATION`). iOS shares only while the app is open.
Stops locally on "I've arrived", "Stop sharing", commitment/travel change, server deactivation, or a rules denial.

Triggers: `onCommitmentWrittenTravel` (commitment status / travelStatus change) and `onRequestClosedTravel`
(request leaves pending/accepted/partially_fulfilled) re-read the live commitment + request and set
`active:false` + `stoppedReason` when sharing is no longer allowed.

Route / ETA (`lib/services/route_service.dart`): public OSRM demo server
`/route/v1/driving/{lng},{lat};{lng},{lat}?overview=full&geometries=geojson`, 8 s timeout, re-route at most
when moved > 150 m (≥ 5 s apart) or every 30 s if moved ≥ 25 m / last attempt failed; failure → straight-line
distance + "ETA unavailable". No uptime guarantee (shown as a disclaimer). Requester UI: hospital + animated
donor marker + polyline, "Arrives in ~X min · Y km", "Updated … ago", stale warning after 2 min. Donor UI:
same route from their own position.

Notification types added: `donor_on_the_way`, `donor_arrived` (tap → request tracking).

## v4 — Voice calls & pre-accept chat (spec 6.6, 7)

In-app audio calls over **Agora RTC** (supersedes the v3 note "voice calls are out of scope"; the `tel:`
option stays in the chat menu when the other party shared a number). Server: `functions/src/callables/calls.ts`,
`triggers/calls.ts`, pure rules `domain/calls.ts`. App: `lib/services/call_service.dart`,
`lib/screens/communication/{voice_call_screen,call_history_screen,incoming_call_handler}.dart`.

`callSessions/{callId}` (callId = UUID, also the CallKit id) — **server-written only**; readable by
`callerId` / `calleeId` only.

| Field | Type |
|---|---|
| requestId, callerId, calleeId, donorId | string (one party is the request's requester, `donorId` the other) |
| participants | [callerId, calleeId] |
| callerName, calleeName, requestBloodGroup | string (display) |
| channel | `bc_{callId without dashes}` (Agora channel) |
| status | `ringing` `accepted` `rejected` `missed` `cancelled` `ended` |
| createdAt, expiresAt (= createdAt + 45 s), acceptedAt?, endedAt? | Timestamp |
| endedBy | uid? (null for timeouts) |
| durationSec | int (accept → end) |

Who may call: requester ↔ donor of an **open** request where the donor has an active commitment
(accepted/agreed/awaiting_confirmation) **or** an open pre-accept chat exists; never when the conversation's
`blockedBy` is non-empty. **Busy**: neither party may be in a ringing (not expired) or accepted (< 2 h) call.

| Callable | Payload | Returns | Rules |
|---|---|---|---|
| createVoiceCallSession | requestId, calleeId | {callId, channel, status:'ringing', expiresAt} | rules above; callee active; `failed-precondition` "Voice calling is not configured yet" when the Agora secrets are missing/empty (checked first, nobody rings). Sends the callee a **data-only, high-priority** FCM `{type:'incoming_call', callId, callerId, callerName, requestId, requestBloodGroup, expiresAt(ms)}` directly (no `notifications` doc). |
| getVoiceCallToken | callId | {appId, token, channel, uid, expiresAt} | participants only (`permission-denied`); call ringing (not expired) or accepted; RTC publisher token (agora-token `RtcTokenBuilder.buildTokenWithUid`), 1 h; `uid` = first 32 bits of SHA-256(firebase uid), never 0 (deterministic). The app renews on `onTokenPrivilegeWillExpire`. |
| updateVoiceCallSession | callId, action accept\|reject\|end | {status} | accept/reject: callee only, while ringing. end: either; ringing + caller → `cancelled` (callee gets `missed_call`), ringing + callee → `rejected`, accepted → `ended` (+durationSec). Terminal sessions: end/reject are no-ops. Accept after 45 s → status `missed` + `failed-precondition`. |

Timeouts: `expireVoiceCalls` (every minute) — ringing past `expiresAt` → `missed`, `missed_call` to both
(callee "You missed a call from X", caller "X did not answer"); accepted calls older than 2 h → `ended`. The
caller's app also hangs up at 45 s (→ missed immediately).

Notification type added: `missed_call` (data {callId, requestId}; tap → Call history). Indexes: callSessions
(callerId, createdAt desc), (calleeId, createdAt desc), (status, expiresAt), (status, acceptedAt).
Call history = the two queries merged client-side (inbox AppBar → "Calls").

Incoming calls (app): FCM background handler and foreground `onMessage` show the flutter_callkit_incoming
full-screen UI with ringtone; in the foreground the in-app incoming screen opens too. Accept →
`VoiceCallScreen` (accept + token + join); Decline → `reject`. When the app was killed, Accept relaunches it and
`activeCalls()` opens the call; a Decline while killed is sent by the CallKit background handler (v5). iOS
background ringing needs PushKit/VoIP (not set up). Android manifest: RECORD_AUDIO, MODIFY_AUDIO_SETTINGS,
BLUETOOTH_CONNECT, USE_FULL_SCREEN_INTENT, FOREGROUND_SERVICE_PHONE_CALL/MICROPHONE (CAMERA from the plugin is
stripped).

### Pre-accept chat

`startPreAcceptChat({requestId, donorId})` → {conversationId, created}. Caller = the requester (request open,
not expired, reviewStatus not_required/approved; donor active, has not declined, and is invited **or**
compatible) **or** the invited donor themselves. Creates `conversations/{requestId}_{donorId}` with the v3 shape
plus `preAccept: true`, `startedBy`, and a system message; if it exists, returns it (participants only).
Max 20 pre-accept chats per request (`resource-exhausted`). Messaging rules are unchanged (participants, open,
unblocked). When the donor accepts, `reconcileConversation` sets `preAccept:false` (reopens if closed) and posts
"X accepted the request."; `onDeclineClosePreAcceptChat` (declines/{uid} create) closes a pre-accept chat without
a commitment with `closedReason: 'donor_declined'`. Either side can block (v3 `blockUser`). UI: "Message" on
nearby-donor map tiles and donor invitation cards; Call + Chat on map tiles, request-tracking commitments,
chat AppBar and call history.

### Setup (Agora)

1. Create an Agora project (Console → Project Management) with **App Certificate** enabled ("Secured mode").
2. `firebase functions:secrets:set AGORA_APP_ID` and `firebase functions:secrets:set AGORA_APP_CERTIFICATE`.
3. Deploy functions + `firestore.rules` + `firestore.indexes.json`.
4. Emulator: `functions/.secret.local` (gitignored by `*.local`) holds fake values for tests.
Real calls can only be verified with an Agora account and two physical phones.

## v4 — Platform hardening (spec 6.4, 6.8, 6.10, 7)

**Blood requests are created server-side only.** `firestore.rules` now deny client `create` on
`blood_requests/{id}` and `blood_requests/{id}/private/details` (SOS already used `createSosAlert`).
`FirestoreService.createBloodRequest` (same Dart signature) calls the callable; refusals surface as
`FirestoreServiceException` (code = callable error code).

| Callable | Payload | Returns | Notes |
|---|---|---|---|
| createBloodRequest | requestId (client-generated, reused on retry), requesterName?, patientName (1–100), patientAge? (int 0–130), patientGender? (≤20), bloodGroup, urgency critical\|urgent\|normal\|low, unitsNeeded (int 1–10), hospitalName (1–200), hospitalAddress? (≤500), hospitalLat+hospitalLng? (both or neither), notes? (≤1000), requiredBy (epoch ms or ISO, future), contactPhone? (03XXXXXXXXX / +923XXXXXXXXX → stored normalised) | {requestId, created} | Same validation as the former create rule. Server sets status `pending`, unitsFulfilled 0, reviewStatus `pending_review` for critical/urgent else `not_required`, isSos false, timestamps. **20 per hour per user** (`rate_limits/{uid}_blood_request`). Idempotent: an existing request owned by the caller → `{created:false}`, not counted; someone else's id → `already-exists`. `onRequestCreated` unchanged |
| markDonorNotReady | requestId, donorId, reason? (≤200) | {released} | **requester only**, open requests, not self. Writes `notReadyDonors/{donorId}` {donorId, reason (default `not_ready`), markedBy, createdAt}; if the donor has an active commitment it becomes `released` (`releaseReason: 'not_ready'`), the donor's `activeCommitmentRequestId` is cleared, request status recomputed, donor notified (`donor_released`); event `not_ready`. **One mark per 5 s per requester** (`rate_limits/{uid}_not_ready`) → `resource-exhausted`. `findDonors` excludes not-ready donors and `acceptRequest` refuses them (also when they never committed) |

UI: request tracking → commitment overflow "Mark not ready" (confirm); nearby donors map opened with a
`requestId` → donor overflow "Mark not ready" (confirm; donor removed from the list).

**SMS fallback (Twilio, `functions/src/lib/sms.ts`) — disabled by default.**
- Enabled only when `SMS_FALLBACK_ENABLED=true` (param, `functions/.env`) **and** secrets
  `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER` are set
  (`firebase functions:secrets:set …`). Secrets are bound to `onNotificationCreated` only when the flag is
  `true` at deploy time, so a default deploy needs no Twilio secrets.
- In `onNotificationCreated`: for `sos_alert`, and `new_request` whose request urgency is `critical`, when
  the user has no FCM tokens or every token failed → SMS to `users/{uid}/private/contact.phone` only if
  `phoneVerified == true` and the phone is `+923XXXXXXXXX`. Max **5 SMS/hour/user**
  (`rate_limits/{uid}_sms`). Body: `Blood Connect: <title>. Open the app to respond.` (≤160 chars, no names/address).
- `sms_log/{notificationId}` (server-only, rules deny all; doc id makes it idempotent):
  {userId, notificationId, type, phoneHash (sha256 prefix), phoneLast2, status sending\|sent\|failed,
  providerId?, error? (code only), createdAt, sentAt?/failedAt?}. Phone numbers are never logged in plain text.
- Real delivery is untested (needs a Twilio account).

**App Check + Crashlytics.**
- Client (`lib/services/platform_hardening.dart`, called from `main()`): App Check `AndroidProvider.debug`
  in debug, `playIntegrity` in release; web only with `--dart-define=RECAPTCHA_SITE_KEY=…`
  (ReCaptchaV3Provider), otherwise skipped. Crashlytics: `FlutterError.onError` +
  `PlatformDispatcher.onError` → recordError; off on web, off in debug unless `--dart-define=CRASHLYTICS_IN_DEBUG=true`.
- Android: `com.google.firebase.crashlytics` Gradle plugin (settings + app).
- Functions: `setGlobalOptions({ enforceAppCheck })` from param `ENFORCE_APP_CHECK` (default **false**,
  `functions/src/lib/appCheck.ts`). Review App Check metrics in the console before setting it to `true`
  (debug builds must register their debug token in the console first).

**Analytics (6.10).** `adminAnalytics` adds `response: {overall, byUrgency: {critical, urgent, normal, low}}`,
each {requests, withAcceptance, responseRate (0–1), avg/medianMinutesToFirstAcceptance, fulfilled,
fulfilmentRate (0–1), avg/medianMinutesToFulfilment}, for requests created in the range (blood-group filter
applies). First acceptance = earliest commitment `acceptedAt` (collection-group query on
`commitments.acceptedAt >= from`, field override in `firestore.indexes.json`). `confirmDonation` now writes
`blood_requests.fulfilledAt` when a request first becomes `fulfilled` (older requests have none → excluded
from fulfilment timing). Shown on the admin Analytics page (`ResponseAnalyticsCard`).

## v5 — Chat & calls polish, notification preferences, location policy (agent R)

**Chat.**
- Message types: `text` | `phone_share` | `image` | `system`. Client may also create `{senderId, type:'image',
  imagePath, createdAt}` where `imagePath == 'chat/{conversationId}/{messageId}.jpg'` (same open / unblocked /
  active-participant conditions as text). Storage `chat/{conversationId}/{file}.jpg`: participants (+ admin)
  read; a participant of an open, unblocked chat creates once (`image/*`, < 5 MB); no update/delete.
- System messages carry `code` + `params` (app shows `chat.sys.{code}` in the reader's language; `text` is the
  English fallback): `closed.{closedReason}`, `reopened`, `donor_accepted` {name}, `pre_accept_requester`
  {name, group}, `pre_accept_donor` {name}.
- Conversation adds `lastMessageType`, `lastMessageCode`, `lastMessageParams` (localised inbox preview; image
  preview "📷 Photo") and `typing` map uid → Timestamp. Typing: a participant may update **only**
  `typing.{ownUid} = request.time`, chat open and unblocked, at most every 2 s (app pings ≤ 1 per 3 s and shows
  "typing…" while < 6 s old). `onChatMessageCreated` deletes the sender's typing key; `image` counts as a user
  message (unread + `chat_message` push).
- `reportConversation`: at most 10 per user per hour (`rate_limits/{uid}_chat_report`, `resource-exhausted`).
- Voice notes: not implemented.

**Calls.**
- `onRequestClosedCalls` (request leaves the open set) and `onConversationClosedCalls` (conversation `closed`
  false→true → `chat_closed`; `blockedBy` empty→non-empty → `blocked`) set live sessions to `status:'ended'`,
  `endReason` `request_closed` | `chat_closed` | `blocked`, `endedBy:null`, `durationSec`; no missed-call
  notice. The call screen shows the reason.
- Missed calls: the server `missed_call` notification is the only notice (CallKit's own missed-call
  notification is disabled).
- Decline while the app is killed: flutter_callkit_incoming background handler initialises Firebase and calls
  `updateVoiceCallSession {action:'reject'}`.
- Android: channels `sos` (high importance, alarm-like sound) and `default` are created in `MainActivity`;
  `default` is the FCM fallback channel. Android 14+: when `canUseFullScreenIntent()` is false the app explains
  and opens the full-screen-intent settings page (re-asked at most every 14 days), after the Android 13
  notification permission.

### v5 — Notification preferences
Applied by `onNotificationCreated` (`domain/notificationPrefs.ts pushAllowed`) before the push / SMS fallback;
the `notifications` doc (inbox) is still written:

| Pref false | No push for |
|---|---|
| `enabled` (master) | every notification type (incoming voice calls are not notifications and still ring) |
| `rewards` / `donationUpdates` | `donation_confirmed`, `redemption_update`, `eligible_again` |
| `sos` / `bloodRequests` / `announcements` / `bloodDrives` | as v3: `sos_alert` / `new_request` / `admin_broadcast` — these are not written at all (lib/notify.ts) |

Tap routing adds `report_update` → My reports, `verification_update` → verification screen,
`redemption_update` → Rewards, `sos_update` → SOS status (sosId).

### v5 — Location policy (spec contradiction note)
The PDF mentions showing donors/requests on a map with location. Blood Connect deliberately uses **approximate
locations everywhere** (about 1 km rounding; users/{uid} never holds exact coordinates). The **only** exact
location is the donor's consented live trip (`live_locations/{requestId}_{donorId}`), visible only to that
request's requester and stopped automatically when the trip ends (arrived, withdrawn, request closed). The
in-app privacy policy states the same, plus: phone numbers are shared only by explicit action (including in
a pre-accept chat), Agora carries call audio (not recorded), Twilio is the SMS fallback, Firebase / Crashlytics
host data and crash reports, and data export / account deletion are in Settings.
