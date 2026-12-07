# Re-audit vs spec (2026-12-06) — full evidence

Four independent read-only audits. Tests at audit time: flutter analyze 0 issues; flutter test 276; functions unit 57; emulator integration 53; rules 260 (6 suites).

---

# Re-audit: Auth, Roles, Donor journey/features, Matching, Donor-side lifecycle

Repo: /Users/mc/Developer/BB/blood-bank (feature/blood-connect-core). Spec: PDF sections 4, 4.5, 5.1, 6.1, 6.2, 6.4, 6.5 (donor side).
Evidence comes only from code paths I traced (UI → service → callable/rule). No files were modified.
Sanity runs: `flutter analyze` showed no issues. `flutter test` passed all 276 tests. `functions npm test` passed 57/57.

## Totals
41 DONE, 9 PARTIAL, 0 MISSING, 10 DONE-NEEDS-CONFIG (60 rows). No feature row is fully missing. Two sub-requirements are missing: the "inside Pakistan" limit and the actual scheduling in "Schedule donation".

## 4 / 4.4 / 4.5 Roles and capabilities (donor and auth columns)

| Requirement | Verdict | Evidence | Missing | Config |
|---|---|---|---|---|
| Sign up, log in, reset password | DONE | lib/screens/auth/signup_screen.dart:61-93, lib/services/auth_service.dart:83-185, login_screen.dart:76-90 | – | Email/Password provider enabled |
| Set "Available to donate" and share approximate location | DONE | donor_dashboard_screen.dart:262-275 (switch), donor_profile_screen.dart:295-320, settings_screen.dart:65-83, location_helper.dart:37-41 (2-dp rounding) | – | none |
| See and accept compatible requests | PARTIAL | functions/src/callables/donor.ts:47-148, 245-314 | Patient details and the exact location are visible **before** accepting (see bug B1) | none |
| Chat with the other person on a request (assigned) | DONE | triggers/chat.ts (onCommitmentWrittenChat), firestore.rules:412-437 | – | none |
| In-app voice call | DONE-NEEDS-CONFIG | callables/calls.ts:37-38 | – | Secrets `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` |
| Earn points, tiers and certificates | DONE | receiver.ts:219-258, utils/reward_tiers.dart, certificate_service.dart | – | none |
| Report misuse, block a user | DONE | chat_screen.dart → chat_service.dart / firestore_service.dart:371; callables/chat.ts blockUser/reportConversation | Only reachable from the chat screen | none |
| Admin role in a protected DB field (not an email list) | DONE-NEEDS-CONFIG | firestore.rules:100 (create forces role=='user'), :60-63 (role is not client-editable); auth_gate.dart:75,104-166 | – | The first admin must be set by hand: `users/{uid}.role='admin'` in the console |

## 5.1 Donor journey

| Step | Verdict | Evidence | Missing | Config |
|---|---|---|---|---|
| 1 Sign up: name, email, PK phone, optional CNIC, blood group, type Donor | DONE | signup_screen.dart:61-93; validators.dart:18-19,111-130; rules :119-127 (phone `^\+923[0-9]{9}$`, CNIC `^[0-9]{13}$`) | – | none |
| 2 Verify phone by SMS, update location, "Share My Location" in Settings | DONE-NEEDS-CONFIG | otp_verification_screen.dart:33-90, auth_service.dart:281-343, settings_screen.dart:65-83 | – | Phone provider, SHA-1/SHA-256, Play Integrity, APNs, Blaze |
| 3 Availability toggle hides the donor from searches | DONE | donorSearch.ts:33 (`isAvailable==true`), donor.ts:76 | – | none |
| 4 Push alerts + 4 tabs (For you / Invitations / My responses / Active donation) | DONE-NEEDS-CONFIG | triggers/requests.ts:15-38, triggers/notifications.ts:14-40, blood_requests_hub.dart:119,681,758,812 | – | FCM files + APNs key |
| 5 Review and accept. Details only after accepting. One unit per acceptance | PARTIAL | donor.ts:115-117 (one unit) | Patient name, age, gender, address, notes and exact map pin are shown before accepting (B1) | none |
| 6 Coordinate by chat or call, then agree | DONE | blood_requests_hub.dart:986-991, donor.ts:174-239, workflow.ts:34-43 | – | Agora for calls |
| 7 Donate, then tap "ready" | DONE | blood_requests_hub.dart:992-997, workflow.ts:38-39 | – | none |
| 8 +50 points, certificate, 90-day wait starts, eligibility reminder | DONE-NEEDS-CONFIG | receiver.ts:227-237, workflow.ts:5, schedules.ts:72-99 | – | Cloud Scheduler (Blaze) + FCM |

## 6.1 Authentication and account

| Feature | Verdict | Evidence | Missing | Config |
|---|---|---|---|---|
| Sign-up (password 10+ characters with upper, lower, digit and symbol; PK phone; CNIC 13; 8 groups; active immediately) | DONE-NEEDS-CONFIG | validators.dart:9-69, rules :93-107 | The password policy is **client-only**. Firebase Auth still accepts 6+ characters through the REST API. | Turn on the Firebase Auth / Identity Platform password policy (min 10, upper/lower/number/symbol) |
| Email verification (sent, not required) | DONE | auth_service.dart:141-145 | – | Email templates / authorized domain |
| Login (rechecks active status and role, records lastLoginAt) | DONE | auth_service.dart:155-175, 212-272; user_model.dart:128-131 | `isSuspended` only matches 'suspended' (user_model.dart:82). That is fine today because admins only set active or suspended. | none |
| Forgot / reset password | DONE | login_screen.dart:76-90,233-330; auth_service.dart:177-185 | – | none |
| Phone OTP with 60 s resend; phone can be changed later | DONE-NEEDS-CONFIG | otp_verification_screen.dart:33,60-90; donor_profile_screen.dart:226-290; rules :125-127 | – | Phone provider, SHA keys, APNs, Play Integrity |
| Role selection and mode switch | PARTIAL | role_selection_screen.dart:22-37; app_mode_service.dart:67-77; donor_dashboard_screen.dart:54-80 | The PDF says "Switch mode" returns to the role selection screen. The code goes straight to the other dashboard. Small difference. | none |
| Session safety | DONE | auth_service.dart:212-272, auth_gate.dart:68-85 | – | none |
| Change email / password (re-auth) | DONE | account_service.dart:33-73; account_security.dart:109-156,229-270 | Bug B6: `users.email` is never updated after an email change | none |
| Download my data | DONE | account.ts:183-218; account_security.dart:307-328 | – | none |
| Delete account (self + admin) | DONE | account.ts:57-175 (recent login, "DELETE"); account_service.dart:102-107 | – | none |
| Admin login at /admin/login, role from Firestore | DONE-NEEDS-CONFIG | admin_login_screen.dart:9, auth_gate.dart:104-166 | – | Bootstrap the first admin by hand; web hosting |

## 6.2 Donor features

| Feature | Verdict | Evidence | Missing | Config |
|---|---|---|---|---|
| Donor home (switch, badge, greeting, next step, invites, nearby, contribution, banners, 4 tabs) | DONE | donor_dashboard_screen.dart:190-210, 292-420 | – | none |
| Blood requests hub, 4 tabs | DONE | blood_requests_hub.dart:119,681,758,812 | – | none |
| Discover requests (radius **starts at 5 km**, expandable; filter All/Critical/Urgent/Normal; load more; list and map) | PARTIAL | blood_requests_hub.dart:132 (`_radius = 10`), donor_logic.dart:13 (`[5,10,25,50,100]`), donor.ts:249 (server 5-1000) | The default radius is 10 km, not 5. The UI cannot go past 100 km (spec: up to 1,000 km). There is no inside-Pakistan limit. | OSM tile usage policy (production tile provider) |
| Accept / decline (one unit, one active request, eligible + compatible, decline hides) | DONE | donor.ts:73-118,151-169,281-290 | – | none |
| Agree → ready flow, withdraw | DONE | donor.ts:174-239; blood_requests_hub.dart:978-997 | – | none |
| Direct invitations (push + Invitations tab) | DONE-NEEDS-CONFIG | receiver.ts:83-125; functions_service.dart:190; hub :681 | Bug B4 | FCM/APNs |
| Eligibility status (UTC 90-day) | DONE | eligibility_checker.dart:13-45; eligibility.ts:9-38; eligibility_status_screen.dart:68-146 | – | none |
| "Schedule Donation" button | PARTIAL | eligibility_status_screen.dart:158-185 | There is no schedule button and no scheduling, only a self-check list. Age 18-65 and weight 50 kg+ are self-declared checkboxes, never checked against stored data (no DOB or weight fields). | none |
| Donation history (statuses, acknowledge, dispute → admin report, certificates) | DONE | donation_history_screen.dart:16-234; donations.ts:82-172 | The "accepted" donation status is never written (records are created as completed, receiver.ts:228) | none |
| Rewards and tiers (50 points; Bronze/Silver 1000/Gold 3000/Platinum 5000; progress bar; how-to-earn) | DONE | workflow.ts:5; rewards.ts:10-15; reward_tiers.dart:2-58; rewards_screen.dart:86-170 | – | none |
| Certificates (PDF, QR `BLOODBANK-CERT:<id>`, download/share, verify) | DONE | certificate_service.dart:12,107-165; donations.ts:40-79 | – | none |
| Use of points | DONE | rewards.ts (callable) 53-86; rewards_screen.dart:231-270; admin_rewards_screen.dart | It only works once an admin creates catalog items | Add `reward_items` data |
| Donor profile (name, group, private phone + CNIC, SMS change, location, photo, badge, unsaved warning) | DONE | donor_profile_screen.dart:159,209-371,427-445 | – | Storage bucket |
| Profile verification, donor side (upload) | DONE | verification_upload_screen.dart:72-116; adminPanel.ts:341-376; storage.rules verification/{uid} | – | Storage rules need the Firestore cross-service permission (`firestore.get`) |
| Eligibility reminder, daily 9:00 PKT | DONE-NEEDS-CONFIG | schedules.ts:72-99 (`0 9 * * *`, TZ Asia/Karachi admin.ts:12) | – | Cloud Scheduler (Blaze), FCM |
| Awareness banners (bilingual, views/clicks counted) | DONE | widgets/awareness_banners.dart:28-110; adminPanel recordBannerEvent | – | none |

## 6.4 Smart donor matching

| Requirement | Verdict | Evidence | Missing | Config |
|---|---|---|---|---|
| Runs on the server | DONE | donorSearch.ts, donor.ts discoverRequests, receiver.ts findDonors | – | Deploy firestore.indexes.json |
| Account approved (active) and donor available | DONE | donorSearch.ts:33,41-42 | – | none |
| Compatible group (table matches the PDF exactly) | DONE | compatibility.ts:9-18; blood_compatibility.dart:13-20 | – | none |
| Eligible (no donation in last 90 days, UTC) | DONE | donorSearch.ts:43 | – | none |
| Location sharing + radius **5 km up to 1,000 km, inside Pakistan** | PARTIAL | donorSearch.ts:34,44-45; receiver.ts:41 (`radiusKm` min **1**, not 5); guard.ts:108-110 | No Pakistan bounding-box check anywhere (searched with grep). findDonors accepts a 1 km radius. | none |
| Not declined that request, not marked "not ready" | PARTIAL | receiver.ts:52-61 excludes notReadyDonors only | `declines/{uid}` is not excluded in findDonors or in the new-request push (triggers/requests.ts:20-27) | none |
| Ranking: urgency weight × 100 − km (4/3/2/1), Haversine | DONE | ranking.ts:5,30-47; geo.ts:6-12 | – | none |
| Feature: compatibility / 90-day / ranking with cursor paging, expandable radius | DONE | cursor.ts; donor.ts:296-313; receiver.ts:63-79 | – | none |
| Privacy-rounded donor locations; sharing can be turned off | PARTIAL | receiver.ts:72-73 (callable rounds output); location_helper.dart:37-41 | Rounding is only done by the client. firestore.rules:82-83 accept any-precision approxLat/Lng, and `users` is readable by every signed-in user (rules:91). A modified client can store exact coordinates that anyone can read. | none |
| "Not ready" marking, 5 s cooldown | DONE | notReady.ts:17,51-92 | – | none |

## 6.5 Lifecycle (donor side)

| Requirement | Verdict | Evidence | Missing |
|---|---|---|---|
| Two-sided confirmation (ready + "Blood received") | DONE | receiver.ts:196-198 |
| Commitment states accepted→agreed→awaiting_confirmation→completed; withdrawn/released | DONE | workflow.ts:4,34-43; receiver.ts:150,248 | "declined" is stored as `declines/` and not as a commitment status (fine) |
| One active request per donor | DONE | donor.ts:67-71,109-114,134 (marker cleared in donor.ts:210, receiver.ts:151,239, commitments.ts:27, notReady.ts:71) |
| Donation credited once (fixed ID) | DONE | receiver.ts:175,194 (`${requestId}_${donorId}`, idempotent) |
| Closed, expired or rejected requests cannot be accepted or confirmed | PARTIAL | donor.ts:89-96 (accept checks all three) | confirmDonation (receiver.ts:211) and updateCommitment agree/ready (donor.ts:199) do not check `requiredBy`. A request past its deadline but not yet swept by the 30-minute expireRequests job can still be confirmed. |
| Eligible and compatible at confirmation | DONE | receiver.ts:201-210 |
| +50 points, lastDonationDate, 90-day wait | DONE | receiver.ts:232-240 |

## Bugs / spec contradictions

- **B1 (privacy, high)**: Patient details and the exact meeting location are shared before acceptance. Spec 5.1 step 5 says this must not happen.
  - firestore.rules:143 lets any signed-in user read `blood_requests/*`, including patientName, patientAge, patientGender, hospitalAddress, notes and exact hospitalLat/Lng.
  - discoverRequests returns the full document (donor.ts:304). Only lat/lng are rounded.
  - The For You card shows the patient name (blood_requests_hub.dart:399-401). "Details" opens RequestTrackingScreen for a donor who has not committed, and it renders name, age, gender, address, notes, an exact pin and directions (request_tracking_screen.dart:138-147, 749-760, 882-919).
- **B2 (privacy, high)**: `users/{uid}` is readable by any signed-in user (firestore.rules:91). This exposes every user's **email**, lastDonationDate, notificationPrefs and approxLat/Lng. Approx-location rounding is not enforced by the rules (rules:82-83).
- **B3**: findDonors and the new-request push do not exclude donors who declined (receiver.ts:52-61, triggers/requests.ts:20-27). This contradicts 6.4 bullet 5.
- **B4**: inviteDonor (receiver.ts:104-116) overwrites a `declined` invite back to `pending`, so a donor can be re-invited and re-notified after declining. It also does not check whether the donor is in `notReadyDonors`, available, eligible, or the request's review status or requiredBy.
- **B5**: confirmDonation and updateCommitment do not check `requiredBy` (receiver.ts:211, donor.ts:199). This contradicts "past required-by are treated as expired everywhere". confirmDonation also does not check the donor's accountStatus, so a suspended donor can still be credited.
- **B6**: Changing email (account_service.dart:69, verifyBeforeUpdateEmail) never updates `users.email`. Clients cannot write that field (rules:60-63) and no function syncs it, so the admin panel and export show the stale email (adminPanel.ts:259).
- **B7 (numbers)**: The discovery radius starts at 10 km, not 5 (blood_requests_hub.dart:132). The UI maximum is 100 km, not 1,000 (donor_logic.dart:13). findDonors allows a 1 km minimum (receiver.ts:41). No inside-Pakistan restriction exists anywhere.
- **B8 (numbers)**: The 10+ character complex password rule is enforced only in Flutter (validators.dart). The server-side Firebase Auth policy is not configured, so the default minimum of 6 characters applies.
- **B9**: The "Switch mode" button bypasses the role selection screen (app_mode_service.dart:67-77). The spec says it returns there.
- **B10**: The "Schedule Donation" button does not exist. The age (18-65) and weight (50 kg) criteria are self-attested checkboxes and are not stored.

Numbers verified as matching the PDF:
- PK phone `03XXXXXXXXX` / `+923XXXXXXXXX` (client, rules and server)
- CNIC 13 digits (client and rules)
- 8 blood groups
- 90-day rule on UTC days (Dart and TS)
- 50 points
- Tiers 0 / 1000 / 3000 / 5000
- Compatibility table
- Weights 4/3/2/1, score = w×100 − km
- One active commitment
- OTP resend after 60 s
- 5 s not-ready cooldown
- Reminder at `0 9 * * *` Asia/Karachi

## Keys / config needed for production

1. Firebase Auth
   - Enable the Email/Password and Phone providers.
   - Add Android SHA-1/SHA-256 fingerprints and set up Play Integrity / reCAPTCHA.
   - Upload the iOS APNs key (needed for phone auth and FCM).
   - The Blaze plan is required for SMS.
   - Optionally configure the Identity Platform password policy (min 10, upper, lower, number, symbol).
2. Email action templates and authorized domains (verification, reset, verifyBeforeUpdateEmail).
3. FCM: google-services.json / GoogleService-Info.plist and the APNs auth key.
4. Blaze plan and Cloud Scheduler for `dailyEligibilityCheck` (09:00 Asia/Karachi), `expireRequests`, `escalateEmergencyReviews` and `sosWidenRadius`.
5. Deploy functions (asia-south1), `firestore.rules`, `firestore.indexes.json` and `storage.rules`. Grant the Storage→Firestore cross-service rules permission.
6. Secrets `AGORA_APP_ID` and `AGORA_APP_CERTIFICATE` (voice calls). Twilio secrets plus `SMS_FALLBACK_ENABLED` are optional.
7. Optional: `ENFORCE_APP_CHECK=true` in functions/.env, plus App Check providers.
8. Bootstrap the first admin with `users/{uid}.role = 'admin'` in the console.
9. Seed `reward_items` through the admin panel so points can be redeemed.
10. OSM tiles: production use should move to a tile provider that allows app traffic (tile.openstreetmap.org usage policy).

---

# Re-audit: receiver journey, SOS, receiver features, lifecycle, location and maps

Scope: PDF 5.2, 5.3 (p7), 6.3 (p9-10), 6.5 (p12), 6.7 (p13-14), 12 receiver-related (p20).
Repo: /Users/mc/Developer/BB/blood-bank (feature/blood-connect-core). Read-only audit.
Checks run: `cd functions && npm test` gave 57/57 passing. `flutter analyze` found no issues.
Evidence below comes only from code paths (UI, then service, then callable, rule or trigger). Docs and comments were not used as evidence.

## Verdict table

| # | Requirement | Verdict | Evidence (file:line) | Missing / notes | Prod keys/config |
|---|---|---|---|---|---|
| 5.2.1 | Sign up as Receiver / switch mode | DONE | lib/screens/receiver/receiver_dashboard_screen.dart:50-55,75-79 (AppModeService.switchMode) | Signup itself belongs to the auth area | none |
| 5.2.2 | Create request (patient name, age, gender, group, urgency, units, hospital on map, contact, notes, required-by) | DONE | blood_request_form_screen.dart:31-49,89-189; firestore_service.dart:118-165; functions/src/callables/requests.ts:47-144 | Client limits differ from server limits: name 60 vs 100, notes 500 vs 1000, age 120 vs 130 (receiver_logic.dart:12-20 vs requests.ts:68-76). Harmless. | none |
| 5.2.3 | Donors notified automatically (group, availability, 90-day rule, distance); urgent/critical reviewed first | DONE | triggers/requests.ts:15-67; services/donorSearch.ts:18-50 | Broadcast radius is fixed at 25 km and capped at 100 donors (requests.ts:11-12). A request without coordinates notifies nobody (requests.ts:16-19), but the UI requires a hospital pin. | Firebase Blaze plan (functions + triggers) |
| 5.2.4 | Track request: status, units received/remaining, every committed donor | DONE | request_tracking_screen.dart:241-327, 795-842 | none | none |
| 5.2.5 | Talk to donors by call or chat; directions | DONE-NEEDS-CONFIG | request_tracking_screen.dart:395-407 (call/chat), 906-920 (directions); widgets/osm_map.dart:46-60 | Voice calls need Agora secrets (callables/calls.ts:37-38) | AGORA_APP_ID, AGORA_APP_CERTIFICATE (Secret Manager) |
| 5.2.6 | Confirm "Blood received" per donor, giving partially_fulfilled or fulfilled | DONE | request_tracking_screen.dart:432-454; callables/receiver.ts:170-261; domain/workflow.ts:46-48 | none | none |
| 5.2.7 | Close or cancel; auto-expiry after required-by | PARTIAL | firestore.rules:149-154 (owner cancel); firestore_service.dart:195-202; triggers/requests.ts:70-82; triggers/schedules.ts:15-43 | The owner can only cancel. There is no owner action to close a request (for example "got blood elsewhere"); only an admin can close one (adminPanel.ts:305; adminLogic.ts:296). Expiry works. | Cloud Scheduler (comes with Blaze) |
| 5.3.1 | Start SOS from Receiver home | DONE | receiver_dashboard_screen.dart:152-179 | none | none |
| 5.3.2 | Choose hospital or meeting point on map, then countdown | DONE | sos_emergency_screen.dart:85-153 (GPS or picker, 10 s countdown, cancellable) | none | none |
| 5.3.3 | Server creates SOS plus linked urgent request; widening alerts 5/10/25/50 km | DONE | callables/sos.ts:26-103; domain/workflow.ts:73-79; services/sos.ts:14-49; triggers/schedules.ts:102-124 | Steps fire about 0, 5, 10 and 15 minutes after creation (5-minute cron with a 4.5-minute guard). The linked request is stored as `critical`, not "urgent", and skips admin review (`reviewStatus:'approved'`, sos.ts:69,79). The PDF implies immediate alerts, so this is probably intended. | Cloud Scheduler |
| 5.3.4 | SOS status: timeline, responses, fulfilment, open request, cancel | PARTIAL | sos_status_screen.dart:149-386 | The screen is complete. However, the receiver can only reach it right after creating the SOS (sos_emergency_screen.dart:181-185) or from a notification (notification_navigation.dart:22). The SOS owner never gets an `sos_alert` notification, and the request tracking and dashboard screens have no link to the SOS (only a "SOS" pill at request_tracking_screen.dart:771). Once the receiver leaves the screen, it cannot be reopened. | none |
| 5.3.5 | Max 3 SOS per hour | DONE | callables/sos.ts:21,49-61; workflow.ts:61-70 (sliding window inside a transaction) | none | none |
| 6.3 | Receiver home (greeting, create, SOS card, find donors, my requests; tabs Home/Requests/Donors/Settings) | DONE | receiver_dashboard_screen.dart:82-245 | none | none |
| 6.3 | Blood request form, incl. Low urgency, duplicate-safe retry | DONE | blood_request_form_screen.dart:52-56 (id fixed in initState), 163-188; requests.ts:101-142 (idempotent on requestId, 20/h) | A new id is generated if the user closes and reopens the form (acceptable) | none |
| 6.3 | Admin review of urgent/critical (approve/reject/flag/clarify, requester reply, 2 h reminder, reject releases donors and closes SOS) | DONE | requests.ts:26-28; callables/admin.ts:25-76; adminPanel.ts:276-302; schedules.ts:46-69; request_tracking_screen.dart:244-251; admin_emergency_review_screen.dart:110 | See bugs B3, B4 and B5 (re-broadcast, escalation starvation, reminders for closed requests) | Cloud Scheduler |
| 6.3 | SOS emergency (location, countdown, linked urgent request, widening, dialer, 3/h) | DONE | as 5.3; 1122 dialer at sos_emergency_screen.dart:18-25,215-219 | Not duplicate-safe (B1) | none |
| 6.3 | SOS status screen | PARTIAL | as 5.3.4 | Cannot be reopened by the receiver | none |
| 6.3 | Find nearby donors map (radius circle, markers with badge or photo, rounded distance, send request / call / report) | DONE-NEEDS-CONFIG | nearby_donors_map_screen.dart:250-290 (findDonors, paging), 296-330 (invite), 448-480 (pre-accept chat/call), 482-506 (report), 690-700 (CircleLayer); receiver.ts:36-80 (rounded coordinates) | The call action needs Agora. findDonors does not exclude donors who declined the request (B7). | AGORA_*; OSM tile User-Agent (see config) |
| 6.3 | Request tracking (units, deadline, hospital address, donor actions call/chat/received/release) | DONE | request_tracking_screen.dart:241-497, 795-927 | none | AGORA_* for calls |
| 6.3 | Confirm "Blood received" only by requester/admin after donor ready; creates donation, +50, lastDonationDate | DONE | receiver.ts:190-197, 219-248; workflow.ts:5 | Does not reject requests past requiredBy that the expiry job has not processed yet (B6) | none |
| 6.3 | Multi-unit requests | DONE | donor.ts:115-118 (accept capped at remaining units); workflow.ts:46-58; receiver.ts:215-217 | none | none |
| 6.3 | Cancel, close and expiry | DONE | rules:149-154; triggers/requests.ts:70-82; schedules.ts:15-43; request_tracking_logic.dart:11-13 (client treats past deadline as expired) | The SOS linked to a cancelled request stays `active` for up to 5 minutes until runSosWiden closes it (schedules.ts:106-110) | Cloud Scheduler |
| 6.3 | Receiver sees only safe donor data (no exact location, no private phone; phone only via explicit share) | PARTIAL | findDonors rounds to 2 dp (receiver.ts:72-73); phone kept in users/{uid}/private/contact, readable only by owner and admin (rules:118-131); shared only through the sharePhoneNumber callable (chat.ts:101) | (a) The `users/{uid}` read rule is `signedIn()` (rules:91), so any user can read every user's **email**, approxLat/Lng and availability directly. Rounding is done by the client only (location_helper.dart:37-41) and the rules do not enforce it. (b) Live trip sharing gives the requester **exact** GPS (live_location_service.dart ~320-330; rules:353-405), which contradicts the PDF ("never sees exact location"). Sharing is opt-in by the donor. | none |
| 6.5 | Two-sided confirmation (ready + received) | DONE | workflow.ts:34-43; donor.ts:174-243; receiver.ts:196 | none | none |
| 6.5 | Request status: pending, accepted, partially_fulfilled, fulfilled, cancelled, expired | DONE | workflow.ts:2,46-58; donor.ts:131; rules:149-154; schedules.ts:23; adminLogic.ts:296-298 | Admin "close" maps to `fulfilled` | none |
| 6.5 | Admin review status: pending_review, approved, rejected, flagged, clarification | DONE | requests.ts:26-28; admin.ts:9-16; adminPanel.ts:286-290 | Normal and low requests get `not_required` (extra state, fine) | none |
| 6.5 | Donor commitment: accepted, agreed, awaiting_confirmation, completed; declined, withdrawn, released | PARTIAL | workflow.ts:34-43; donor.ts:119-131; receiver.ts:150,248; notReady.ts:69; commitments.ts:26 | The commitment state `declined` is never written. declineRequest writes `declines/{uid}` and updates the invite (donor.ts:151-171). The Dart enum has `declined` (enums.dart:135) but the server never produces it. | none |
| 6.5 | Donation record: accepted, completed, cancelled, disputed | PARTIAL | receiver.ts:219-231 (created as `completed`); donations.ts:146,191-207 | No donation record is ever created in the `accepted` state. Records only exist after confirmation. | none |
| 6.5 | Call session: ringing, accepted, ended, rejected, missed | DONE | functions/src/domain/calls.ts:15,54-56 | Extra state `cancelled` | AGORA_* |
| 6.5 | Report/dispute: pending, investigating, resolved, dismissed | DONE | adminLogic.ts:288; adminPanel.ts:424-445 | none | none |
| 6.5 | Verification: pending, approved, rejected, more_info_needed, revoked | DONE | adminLogic.ts:237,262; adminPanel.ts:403-416 | none | none |
| 6.5 | Safety: one active request per donor | DONE | donor.ts:65-70,108-113,129 (activeCommitmentRequestId marker checked in a transaction) | none | none |
| 6.5 | Safety: donation credited once (fixed id) | DONE | receiver.ts:175,181-194 (`{requestId}_{donorId}`, exists returns no-op) | none | none |
| 6.5 | Safety: closed/expired/rejected cannot be accepted or confirmed | PARTIAL | accept: donor.ts:87-94 (status, review, requiredBy); confirm: receiver.ts:196,211 | confirm checks only `isOpenStatus`, not `requiredBy` or `reviewStatus`. A past-deadline request can be confirmed until the 30-minute job runs. A request flagged after approval keeps its commitments and can still be confirmed. A rejected request is protected only because its commitments are released outside the transaction (admin.ts:66-74). | none |
| 6.5 | Safety: donor eligible + compatible at moment of confirmation | DONE | receiver.ts:199-210 | none | none |
| 6.7 | OpenStreetMap via flutter_map (no Google key) | DONE-NEEDS-CONFIG | widgets/osm_map.dart:13-23 | `userAgentPackageName: 'com.example.bloodbank'` (also at blood_requests_hub.dart:539). The OSM tile policy needs a real identifying UA. Heavy production use needs a commercial or self-hosted tile server. | Real package id / UA; optional tile provider URL |
| 6.7 | Nearby donors map | DONE | nearby_donors_map_screen.dart:680-850 | none | as above |
| 6.7 | Blood requests map (donor) | DONE | blood_requests_hub.dart:~520-560 (TileLayer and markers); donor.ts:245-314 rounds hospital coordinates | Raw `blood_requests` docs (exact hospital lat/lng, patient name) are readable by any signed-in user (rules:143), so the rounding can be bypassed | none |
| 6.7 | Hospital / location picker (search by name or pin) | PARTIAL | hospital_location_picker_screen.dart:85-110, 215 | Name search uses `geocoding` ^3.0.0 `locationFromAddress`, which has no Web implementation. On Web (a supported platform per §12) search always shows "search unavailable", and only tapping the map works. SOS reverse-geocoding has the same gap. Works on Android (platform geocoder). | none (Android); a geocoding HTTP service (e.g. Nominatim) for Web |
| 6.7 | Donor approximate location (opt-in, rounded) | DONE | donor_profile_screen.dart:290-335; settings_screen.dart:70-82; location_helper.dart:37-41 | Rounding is not enforced in the rules | none |
| 6.7 | Directions to hospital | DONE | request_tracking_screen.dart:906-920; osm_map.dart:46-60 (`geo:` intent, falls back to the osm.org directions URL) | none | none |
| 6.7 | Live location tracking | DONE | live_location_service.dart:75-113 (throttle), 240+ (startSharing); donor_travel_panel.dart:114-166; live_donor_tracker.dart:39-104; rules:353-405; triggers/travel.ts:52-111 | iOS shares only in the foreground (comment at live_location_service.dart ~225) | none |
| 6.7 | Route line and ETA | DONE-NEEDS-CONFIG | route_service.dart:36-112 (OSRM, 8 s timeout, straight-line fallback); live_tracking_map.dart:107-120, 241-316 | Uses the public `router.project-osrm.org` demo server, which has a fair-use policy and no SLA | Self-hosted or commercial OSRM base URL for production |
| 6.7 | Map on request tracking screen | DONE | request_tracking_screen.dart:895-905 (StaticPinMap of hospital); live map via LiveDonorTracker at :490 | none | none |
| 6.7 | "On the way / arrived" status | DONE | callables/travel.ts:41-99; donor_travel_panel.dart:141,166; live_donor_tracker.dart:45-54; notify types donor_on_the_way/arrived | none | none |
| 6.7 | Background location | DONE | AndroidManifest.xml:12-14 (FOREGROUND_SERVICE(_LOCATION), no ACCESS_BACKGROUND_LOCATION); live_location_service.dart ~207-220 (ForegroundNotificationConfig) | Android only. Not on Web or iOS. | none |
| 12 | Coordination tool / not emergency dispatch; 1122 shortcut | DONE | sos_emergency_screen.dart:18-25; receiver_logic.dart:74-95 | none | none |
| 12 | Donor locations approximate; exact never shown to receivers | PARTIAL (contradiction) | see the "safe donor data" row | Live trip sharing shows exact GPS to the requester | none |
| 12 | Depends on public OSM/OSRM; Agora not configured | DONE-NEEDS-CONFIG | as above | none | Agora secrets, OSRM/tiles |

### Counts
49 rows in total:
- DONE: 35
- DONE-NEEDS-CONFIG: 5 (5.2.5 talk/call, find-donors map, OSM tiles, route/ETA, §12 OSM/OSRM/Agora)
- PARTIAL: 9 (5.2.7 no owner close, 5.3.4 and 6.3 SOS status cannot be reopened, 6.3 safe donor data, commitment `declined`, donation `accepted`, the confirm-on-closed/expired safety rule, hospital search on Web, §12 exact location)
- MISSING: 0

## Bugs

- **B1 (medium): createSosAlert is not idempotent.** Location: functions/src/callables/sos.ts:48 (`col.requests().doc().id` is generated on the server per call) and sos_emergency_screen.dart:163-199. If a response is lost (timeout or network) after the server commits, the user sees "Could not reach the server" and presses SOS again. That creates a second SOS and a second linked request, alerts the same donors again and uses up the 3/hour quota. The PDF calls for duplicate-safe retries; createBloodRequest has them, SOS does not.
- **B2 (medium): inviteDonor skips the review gate and donor state checks.** Location: callables/receiver.ts:90-123. It checks only `isOpenStatus` and compatibility. It does not check `reviewStatus` (a receiver can push-invite donors to a pending_review, rejected or flagged critical request, which bypasses admin review), `requiredBy`, donor `isAvailable`, eligibility, `accountStatus`, or `notReadyDonors`.
- **B3 (medium): onRequestReviewed re-broadcasts in the wrong cases.** Location: triggers/requests.ts:60-67. It fires on any transition to `approved` and does not check that the request is still open. reviewEmergencyRequest (admin.ts:34-45) also does not check the current status or reviewStatus. As a result, approving a cancelled or expired request notifies up to 100 donors, and approve → flag → approve notifies them twice.
- **B4 (low): escalation can starve.** Location: schedules.ts:48-55. The query is limited to 200 (oldest first) and filters out `escalatedAt` only after the limit is applied. Once more than 200 old pending_review requests have already been escalated, newer ones never escalate.
- **B5 (low): escalation reminders for closed requests.** Location: schedules.ts:48-53. The query does not filter by status, so admins get "review overdue" reminders for cancelled or expired requests that are still `pending_review`.
- **B6 (low): confirm and travel actions ignore the deadline.** confirmDonation (receiver.ts:211) and updateCommitment agree/ready (donor.ts:200-202) do not check `requiredBy`. This contradicts "treated as expired everywhere" for up to 30 minutes.
- **B7 (low): findDonors ignores declines.** Location: receiver.ts:52-61. With a requestId it excludes only `notReadyDonors`, not `declines/{uid}`. PDF 6.4 says donors who declined must not be shown.
- **B8 (privacy, medium): over-broad read rules.** `users/{uid}` is readable by any signed-in user (rules:91), which exposes every user's email and approximate location. `blood_requests/{id}` is also readable by everyone (rules:143), including pending_review or rejected requests with patient name, age, gender and exact hospital coordinates. This bypasses discoverRequests rounding and the "patient details only after accept" rule (PDF 5.1).
- **B9 (low): SOS status for alerted donors.** sos_status_screen.dart:56 streams all commitments of the request. The rules (rules:183) deny that list query for non-owners, so the error is swallowed and alerted donors always see 0 responders.
- **B10 (low): SOS donor IDs exposed.** `notifiedDonorIds` (up to 500 uids) is readable by every alerted donor (rules:283-287).
- **Dead code:** `FirestoreService.acceptRequest/withdrawCommitment/markDonationReady/confirmDonationReceived` (firestore_service.dart:303-329) are stubs that throw "not available yet". Nothing calls them (all screens use FunctionsService), but they and the `TODO(wave2-functions)` comments are stale.

## Contradictions with the PDF
1. "Receiver never sees a donor's exact location" (6.3, §12) is contradicted by live trip sharing, which writes exact GPS readable by the requester (rules:345-405). 6.7 asks for the Uber-style goal, so the PDF contradicts itself. The code picks live exact sharing with donor opt-in.
2. 5.3 says "linked urgent request", but the code creates `urgency:'critical'` and auto-approves it (sos.ts:69,79), so admin review is skipped. That fits the SOS intent but differs from the 6.3 "urgent and critical start pending review" rule.
3. The 6.5 state table lists commitment `declined` and donation `accepted`. Neither is ever produced by the server.
4. 5.2 step 7 says "Close or cancel"; the receiver can only cancel.
5. 6.7 hospital search does not work on Web, although §12 lists Web as supported.

## External keys / config for production (this area)
- Firebase Blaze plan (Cloud Functions, Firestore triggers, Cloud Scheduler for expireRequests/escalateEmergencyReviews/sosWidenRadius/dailyEligibilityCheck); deploy `firestore.rules` + `firestore.indexes.json` (needed composite indexes are present: status+requiredBy, reviewStatus+createdAt, requesterId+createdAt).
- AGORA_APP_ID, AGORA_APP_CERTIFICATE secrets (calls from tracking screen and donors map).
- OSM tiles: replace `com.example.bloodbank` UA/applicationId (osm_map.dart:13, blood_requests_hub.dart:539, android/app/build.gradle applicationId); a tile provider for real traffic.
- OSRM: self-hosted or commercial routing base URL (route_service.dart:46) instead of the public demo server.
- Web geocoding service (e.g. Nominatim with UA, or a paid geocoder) if hospital search must work on Web.
- Optional: ENFORCE_APP_CHECK=true (index.ts:11) with App Check keys.

---

# Re-audit: Communication (6.6), Notifications (6.8), Settings/Privacy/Language (6.9)

Repo: /Users/mc/Developer/BB/blood-bank (feature/blood-connect-core). Read-only audit. Evidence is code paths only; the PDF status labels, docs and code comments were not used as evidence.

Checks run: `flutter analyze` (no issues), `flutter test` (276 passed), `cd functions && npm test` (57 passed).

Verdict counts (27 rows): DONE 19, PARTIAL 5, DONE-NEEDS-CONFIG 3, MISSING 0.

## 6.6 Communication

| # | Requirement | Verdict | Evidence | What is missing | Prod keys/config |
|---|---|---|---|---|---|
| 1 | Private chat per request (requester + accepted donor, 2,000 chars) | DONE | functions/src/triggers/chat.ts:27-116 (conversation created/closed from commitment state); firestore.rules:412-437 (participants only, `text.size() <= 2000`, type=='text'); lib/services/chat_service.dart:54-75; lib/screens/communication/chat_screen.dart:420 (`maxLength: maxChatMessageLength`=2000, lib/models/conversation_model.dart:220); opened from lib/screens/requests/request_tracking_screen.dart:57 | - | none (deploy rules and functions) |
| 2 | Share my phone number (confirm dialog, special message, not public) | DONE | chat_screen.dart:169-182 (confirm dialog), functions/src/callables/chat.ts:101-132 (reads private/contact, writes `phone_share` message), chat_screen.dart:488-513 (special bubble + call button); private/contact is owner/admin only, firestore.rules:118-131 | - | none |
| 3 | Block and report | DONE | chat.ts:59-98 (blockUser/unblockUser/reportConversation into misuse_reports); rules:426 (no client send while `blockedBy` is non-empty); chat_screen.dart:183-210, 604-670 | No rate limit on reportConversation, so a user can file many reports | none |
| 4 | Read-only after close/cancel/expire | DONE | triggers/chat.ts:118-134 + domain/chat.ts:29-60; rules:425 `conv().closed == false`; chat_screen.dart:378-407 (locked composer) | Closure system messages appear in English to Urdu users (see bug B3) | none |
| 5 | Unread counters + push for new messages | DONE | triggers/chat.ts:136-173 (`unread.{uid}` increment + `chat_message` notify); callables/chat.ts:33-56 (markConversationRead, also clears bell items); chat_inbox_screen.dart:121-130, 146+ (badges) | - | none |
| 6 | Chat inbox (list of chats) | DONE | lib/screens/communication/chat_inbox_screen.dart:13-143; ChatInboxButton used in donor_dashboard_screen.dart:60 and receiver_dashboard_screen.dart:74; index conversations(participants CONTAINS, lastMessageAt DESC) | Previews of system and phone-share messages are English only (bug B3) | none |
| 7 | Chat before donor accepts | DONE | functions/src/callables/preAcceptChat.ts:70-161 (requester to a compatible or invited donor, 20 per request cap); closes on decline :164-188; promoted on accept triggers/chat.ts:74-83; UI nearby_donors_map_screen.dart:457, blood_requests_hub.dart:670 | No push to the donor when a pre-accept chat opens (only a system message, and system messages never notify) | none |
| 8 | Chat polish (auto-scroll, seen ticks, typing, image/voice) | PARTIAL | auto-scroll chat_screen.dart:79-93; seen ticks chat_screen.dart:367, 570-602 + conversation_model.dart:128-138, 214-217 | **No typing indicator. No image or voice messages** (rules allow only `type=='text'`; MESSAGE_TYPES = text/phone_share/system) | none |
| 9 | In-app voice call (Agora): ringing/answer/reject/mute/speaker/end, 45 s timeout, busy check, mic permission, token renewal, incoming push opens call screen | DONE | callables/calls.ts:137-285; domain/calls.ts:9 (`RING_TIMEOUT_MS = 45_000`), :69-100 state machine; busy calls.ts:102-109, 172-174; scheduler triggers/calls.ts:58-64 (every minute) + client ring timer voice_call_screen.dart:168-178; mic call_service.dart:164-168 and voice_call_screen.dart:30, 245; token renewal call_service.dart:208-209, 235-242; mute/speaker call_service.dart:244-254; incoming push calls.ts:116-134, then push_service.dart:18-28, 170-175, then incoming_call_handler.dart:35-171; entry points request_tracking_screen.dart:398/555, nearby_donors_map_screen.dart:478, chat_screen.dart:271-276 | See bug B1 (mute or speaker set before join is lost) | AGORA_APP_ID, AGORA_APP_CERTIFICATE (row 10) |
| 10 | Voice call provider setup | DONE-NEEDS-CONFIG | calls.ts:37-40 `defineSecret('AGORA_APP_ID')`, `defineSecret('AGORA_APP_CERTIFICATE')`; requireAgora returns failed-precondition "Voice calling is not configured yet" (calls.ts:61-76, domain/calls.ts:122-134) | Real secrets must be set and functions deployed. The functions need the Blaze plan (Secret Manager + Cloud Scheduler for expireVoiceCalls) | `firebase functions:secrets:set AGORA_APP_ID`, `AGORA_APP_CERTIFICATE`; Blaze plan; Cloud Scheduler API |
| 11 | Call button inside chat | DONE | chat_screen.dart:270-276 (AppBar `Icons.call`, hidden while sending is blocked); phone-dialer item :282-290 | - | none |
| 12 | Full-screen incoming call (ringtone, call UI, works when app closed) | PARTIAL | flutter_callkit_incoming: incoming_call_handler.dart:35-92 (ringtone, `isShowFullLockedScreen`), launch-on-accept :134-148; manifest USE_FULL_SCREEN_INTENT, FOREGROUND_SERVICE_PHONE_CALL | (a) Android 14+: full-screen-intent permission is never checked or requested (no `canUseFullScreenIntent`/`requestFullIntentPermission`), so on many devices it shows only a heads-up notification. (b) Decline tapped while the app is killed is not sent to the server (listener attached only after sign-in, incoming_call_handler.dart:112-132), so the caller keeps ringing until 45 s and gets "No answer"/missed instead of "declined". (c) iOS: no PushKit/VoIP, `apns-push-type: background` (calls.ts:126) is throttled, Info.plist has no NSMicrophoneUsageDescription or UIBackgroundModes, and firebase_options.dart has no iOS config. In practice the feature is Android-only | Play Console full-screen-intent declaration for Android 14+ |
| 13 | Call history / missed calls | DONE | lib/screens/communication/call_history_screen.dart (made + received, missed highlighted, call back, open chat); call_service.dart:85-133; reached from chat_inbox_screen.dart:31-36 and the `missed_call` tap (notification_navigation.dart:29-30); missed notifications calls.ts:82-99 | - | none |

## 6.8 Notifications

| # | Requirement | Verdict | Evidence | What is missing | Prod keys/config |
|---|---|---|---|---|---|
| 14 | Push (FCM) for new requests, invitations, donor accepted/agreed/ready, confirmed, chat, incoming calls, review, verification, reports | DONE | lib/notify.ts:6-27 types; triggers/notifications.ts:14-56 (notifications doc becomes a multicast, bad tokens pruned); call push calls.ts:116-134; senders: triggers/requests.ts:28, commitments.ts:30, donor.ts:140/216-230, receiver.ts:117/159/253, adminPanel.ts:219/321/397/418/439, triggers/chat.ts:166 | Bug B2: Android channels `sos`/`default` are never created, so the SOS high-importance channel does not exist | google-services.json (present); FCM enabled |
| 15 | Notification inbox (incl. SOS) | DONE | lib/screens/notification/notification_list_screen.dart (stream, mark read, mark all, tap routing); firestore_service.dart:351-356 | Titles/bodies are server English and shown raw (Urdu gap) | none |
| 16 | Tap routing (foreground/background/terminated) to tracking, chat, call, reports, SOS | PARTIAL | foreground snackbar push_service.dart:170-204; background `onMessageOpenedApp` :131; terminated `getInitialMessage` :135-147; mapping notification_routing.dart:56-108; navigation notification_navigation.dart:13-38 | **`report_update` (data {reportId}), `verification_update` and `redemption_update` resolve to `none`** (notification_routing.dart:95-107). There is no route to MyReportsScreen or the verification/rewards screens, though the spec lists "reports" | none |
| 17 | Preferences: master + SOS + rewards + announcements honoured server-side | PARTIAL | client settings_screen.dart:193-208, settings_logic.dart:54-74; server domain/workflow.ts:82-101 (`prefKeysFor`: sos, bloodRequests, rewards/donationUpdates for `eligible_again` only, announcements/bloodDrives); applied in notify.ts:53-88, notifyUsers used by SOS (services/sos.ts:30), new requests (triggers/requests.ts:28), eligible (schedules.ts:88), broadcast (adminPanel.ts:468) | No master key on the server: `enabled=false` only clears the four categories, so chat, call, missed-call and other pushes still arrive. The UI subtitle says so (strings_en.dart:130-131). The "Rewards" switch ("points and badges", strings_en.dart:137) mutes only `eligible_again`; `redemption_update` and point/badge news are never muted (no such notification type exists) | none |
| 18 | Admin broadcasts | DONE | callables/adminPanel.ts:446-475 (`sendBroadcast`, audience all/donors/receivers, respects muted announcements, audit log); UI lib/screens/admin/admin_broadcasts_screen.dart | Synchronous fan-out with a 300 s timeout; may time out at very large user counts | none |
| 19 | SMS fallback (Twilio) | DONE-NEEDS-CONFIG | lib/sms.ts:20-197 (off by default; SOS + critical new_request only; push failed or no tokens; verified phone; 5/h rate limit; idempotent sms_log; hashed phone); wired triggers/notifications.ts:15, 21-25, 44; `twilio` ^5.13.1 in functions/package.json | Not tested against real Twilio. Needs a verified phone (OTP flow auth_service.dart:280-342). Fires only when FCM failed completely, not when the user muted | Param `SMS_FALLBACK_ENABLED=true` in functions/.env (only .env.local exists, set false) **at deploy time**; secrets `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER` |
| 20 | Token refresh + cleared on logout | DONE | push_service.dart:67-89 (getToken + onTokenRefresh into devices/{uid}.tokens), :93-113 (arrayRemove + deleteToken), called by auth_service.dart:198-203; startForUser from auth_gate.dart:74; deleteAccount removes devices doc account.ts:146 | admin_login_screen.dart:50/55/64 calls `auth.signOut()` directly (probably AuthService, worth confirming) | none |

## 6.9 Settings, privacy, language

| # | Requirement | Verdict | Evidence | What is missing | Prod keys/config |
|---|---|---|---|---|---|
| 21 | Settings screen sections | DONE | settings_screen.dart:180-321: Profile, Notifications, Availability, Location & Privacy (share location, clears coords on off, settings_logic.dart:78-88), Appearance (theme, language), Support (Help, My reports, About, Terms, Privacy), Account & Security (password, email, download data, delete), mode switch, sign out | - | none |
| 22 | Theme Light/Dark/System saved on device | DONE | theme_controller.dart:10, 22-37 (SharedPreferences `theme_mode`); loaded before first frame main.dart:40-43; MaterialApp themeMode main.dart:98 | - | none |
| 23 | Language EN/UR switch | DONE | locale_controller.dart (SharedPreferences `app_locale`); main.dart:99-101; settings_screen.dart:105-123; RTL via GlobalWidgetsLocalizations | - | none |
| 24 | Complete Urdu coverage + RTL | PARTIAL | UI literals are almost fully localised (grep of screens finds no English `Text('...')` in scope; l10n_test/l10n_coverage_test pass); directional insets used in chat | English still reaches Urdu users: (a) chat system messages are rendered raw, chat_screen.dart:470-471 (`Text(m.text)`), although translations exist in server_errors.dart:188-198 / comms.dart; (b) inbox preview chat_inbox_screen.dart:77-81 (system and "Shared a phone number" previews, domain/chat.ts:85); (c) every notification title/body (inbox notification_list_screen.dart:181-190 and push) is English text built on the server; (d) push_service.dart:181 `'Blood Connect'` and :199 `'View'` hardcoded; (e) untranslated client/server messages: "You cannot send messages in this chat right now." / "Message not sent. Check your connection and try again." (chat_service.dart:72-73), "Messages can be at most 2000 characters." (:59), "Voice calling is not configured yet" (domain/calls.ts:124), dynamic system texts like "X accepted the request." / "The chat is open again." / pre-accept intro (triggers/chat.ts:79, 90; preAcceptChat.ts:153-154); (f) main.dart:134-137 Firebase error screen English | none |
| 25 | Help & support (FAQs: eligibility, phone privacy, SOS, hiding, rewards; contact; my reports) | DONE-NEEDS-CONFIG | help_screen.dart:17-25 (eligibility, phone, sos, hide, rewards, verify, delete), :62-74 (email + My reports); my_reports_screen.dart | **Support email is a placeholder `support@bloodconnect.example`** (help_screen.dart:12-14). The "Emergency" tile has no action (no dial) | Real support address (code constant `HelpScreen.supportEmail`) |
| 26 | About and legal | DONE | about_screen.dart (PackageInfo version, licenses); legal_screens.dart (6-section Terms and Privacy, both localised) | Privacy text contradicts code: it says the phone is shared "only with the other side of a donation you have committed to" (strings_en.dart privacy.s2), but sharePhoneNumber also works in pre-accept chats. It does not mention voice calls (Agora), live location tracking or SMS via Twilio as processors | none |
| 27 | Offline banner | DONE | lib/widgets/offline_banner.dart (connectivity_plus, `offline.banner` localised), wrapped app-wide main.dart:102-103 | Detects no network interface only, not "connected but no internet" | none |

## Bugs (file:line)

- **B1 (privacy, medium)** lib/services/call_service.dart:244-254 vs :212-224: `toggleMute`/`toggleSpeaker` before the engine exists (outgoing ringing or connecting) only flip the flag. `join()` then publishes the mic (`publishMicrophoneTrack: true`) and forces earpiece (`setDefaultAudioRouteToSpeakerphone(false)`) without re-applying `muted`/`speaker`. The UI shows "muted" while the mic is live.
- **B2 (medium)** functions/src/triggers/notifications.ts:39-42 sends `channelId: 'sos'`/`'default'`, but the app creates no Android notification channels (no flutter_local_notifications, no `default_notification_channel_id` meta-data in AndroidManifest). SOS alerts land in the FCM fallback "Miscellaneous" channel at normal importance.
- **B3 (medium, i18n)** chat_screen.dart:470-471 shows system messages without `l.m()`, so translated closure notices never show. The same applies to chat_inbox_screen.dart:77-81 previews.
- **B4 (medium)** notification_routing.dart:95-107: `report_update`, `verification_update` and `redemption_update` taps do nothing (spec requires reports routing).
- **B5 (low-medium)** incoming_call_handler.dart:112-132: CallKit Decline while the app is killed, or before sign-in completes, is never sent to `updateVoiceCallSession`. The caller hears ringing for the full 45 s and both get "missed" notifications.
- **B6 (low)** Duplicate missed-call notices: CallKit `missedCallNotification.showNotification: true` (incoming_call_handler.dart:52-56) plus the server `missed_call` push (calls.ts:86-91).
- **B7 (low)** push_service.dart:170-204: a chat push still shows a foreground snackbar while that same chat is open.
- **B8 (low)** chat_screen.dart:246: `_maybeMarkRead` is a side effect inside `build` (fires a callable per rebuild when unread>0; guarded by `_marking`, so acceptable).
- **B9 (low)** callables/chat.ts:77-98: reportConversation has no rate limit or duplicate guard.
- **B10 (config)** android/app/build.gradle.kts:28 `applicationId = "com.example.bloodbank"`, and the manifest label is "bloodbank". Play Store rejects `com.example`, and FCM/App Check (Play Integrity) are tied to the package.
- **B11 (platform)** iOS is not configured (firebase_options.dart throws for iOS; Info.plist lacks NSMicrophoneUsageDescription, UIBackgroundModes, PushKit), yet `CallEngine.supported` (call_service.dart:154-157) and the error text claim iOS support.

## Contradictions with the PDF

- The PDF says "Notification preferences: master switch". The server has no master key, and transactional notifications (chat, calls, request updates) always arrive. This is disclosed in the UI subtitle but is weaker than the spec wording.
- The PDF says "Reward updates" switch. It mutes only the 90-day eligibility reminder.
- The PDF says "Tap routing ... reports". Not implemented for `report_update`.
- PDF 6.6 says "Chat and calls are closed when the request is closed". True for chat. Calls are blocked by `requestOpen` (domain/calls.ts:158), but a call already ringing or connected is not ended when the request closes.
- The PDF lists "Chat polish" items. Typing indicator and image/voice messages are absent.
- The privacy policy text in the app does not match phone-sharing behaviour (pre-accept chats) or the processors in use.

## Production keys / config (exact names)

- Secrets: `AGORA_APP_ID`, `AGORA_APP_CERTIFICATE` (calls.ts:37-38).
- Secrets: `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER` (sms.ts:24-26), bound only if `SMS_FALLBACK_ENABLED=true` in functions/.env at deploy (sms.ts:20, 29-33).
- Param: `ENFORCE_APP_CHECK` (lib/appCheck.ts:9; default false; functions/index.ts:11) plus Play Integrity registration.
- Blaze plan, Secret Manager, Cloud Scheduler (expireVoiceCalls every minute), deploy firestore.rules and firestore.indexes.json.
- Support email constant `HelpScreen.supportEmail` (help_screen.dart:14).
- Android: Play Console full-screen-intent declaration; real applicationId.

---

# Re-audit: Admin, backend, security, data model, quality (read-only)

Repo: /Users/mc/Developer/BB/blood-bank @ feature/blood-connect-core (HEAD 44b3662), `git status --short` clean.
Source tracking: `git ls-files functions/src | wc -l` = 41, `find functions/src -type f | wc -l` = 41 (all tracked). functions/.gitignore ignores only node_modules, /lib, build-test, *.log, *.local.

## Test results (run during this audit)
| Suite | Result |
|---|---|
| `flutter analyze` | No issues found (exit 0) |
| `flutter test` | 276 passed, 0 failed |
| `functions: npm run build` | OK (tsc, 0 errors) |
| `functions: npm test` (unit) | 57/57 pass |
| `functions: npm run test:integration` (auth+firestore+functions emulators) | 53/53 pass |
| firebase_tests/rules.test.mjs | 101 passed, 0 failed |
| firebase_tests/admin.rules.test.mjs | 44 passed, 0 failed |
| firebase_tests/chat.rules.test.mjs | 33 passed, 0 failed |
| firebase_tests/location.rules.test.mjs | 35 passed, 0 failed |
| firebase_tests/rewards.rules.test.mjs | 24 passed, 0 failed |
| firebase_tests/calls.rules.test.mjs | 23 passed, 0 failed |
Total: 276 Flutter + 110 functions + 260 rules = 646 tests, 0 failures.

CI gap: .github/workflows/flutter.yml:63 runs only `firebase_tests/rules.test.mjs` (101 of 260 rules tests); the other 5 rules suites are never run in CI. The workflow triggers only on push/PR to `main` (flutter.yml:4-7), so the feature branch is not CI-checked.

---

## 3.1 / 3.2 Technology stack and architecture
| Item | Verdict | Evidence | Missing | Prod config |
|---|---|---|---|---|
| Flutter + Provider + named routes | DONE | lib/main.dart:76-115 (MultiProvider, `routes:`) | – | none |
| Google Fonts | MISSING | not in pubspec.yaml; no `GoogleFonts` usage | package + usage (cosmetic) | none |
| Firebase Auth email/password + phone OTP | DONE-NEEDS-CONFIG | lib/services/auth_service.dart, lib/screens/auth/otp_verification_screen.dart | – | Enable Email/Password + Phone providers; add release SHA-1/SHA-256 to the Firebase Android app; **regenerate lib/firebase_options.dart** (all values are `'XXX'`, lib/firebase_options.dart:21-36, and main.dart:27 passes these options, so the committed app cannot reach Firebase until `flutterfire configure` is run) |
| Firestore + rules + composite indexes | DONE | firestore.rules (450 lines), firestore.indexes.json (22 composite + 1 field override) | see the index risk below | deploy rules + indexes |
| Cloud Functions Node 22 | DONE-NEEDS-CONFIG | functions/package.json:6 `"node": "22"`; 58 exports in functions/src/index.ts | – | Blaze plan; region asia-south1 (index.ts:10); Secret Manager API, Cloud Scheduler, Eventarc enabled |
| FCM push | DONE-NEEDS-CONFIG | lib/services/push_service.dart; functions/src/triggers/notifications.ts:14 | No web push (push_service.dart:52,68,100 return early on web; no firebase-messaging-sw.js, no VAPID key), so admins on the web panel get only the in-app inbox | Android: POST_NOTIFICATIONS is declared; nothing else |
| Firebase Storage + rules | DONE | storage.rules | – | deploy storage rules; bucket exists |
| flutter_map + latlong2 (OSM), geolocator, geocoding | DONE | pubspec.yaml:30-31,47-48; lib/widgets/osm_map.dart; maps/*.dart | – | none (public OSM tiles, no uptime guarantee) |
| Agora RTC + token server | DONE-NEEDS-CONFIG | pubspec agora_rtc_engine; functions/src/callables/calls.ts:37-40 `defineSecret('AGORA_APP_ID')`, `defineSecret('AGORA_APP_CERTIFICATE')` | – | `firebase functions:secrets:set AGORA_APP_ID` and `AGORA_APP_CERTIFICATE`. These secrets are bound unconditionally (calls.ts:40), so **`firebase deploy --only functions` fails until both exist** (placeholders are enough to deploy) |
| Twilio SMS fallback | DONE-NEEDS-CONFIG | functions/src/lib/sms.ts:20-33,115 | – | `SMS_FALLBACK_ENABLED=true` in functions/.env + secrets `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER` (bound only when the flag is true at deploy time) |
| OSRM route/ETA | DONE | lib/services/route_service.dart:46 (`router.project-osrm.org`), live_tracking_map.dart:12,213 | – | none (public demo server, fair-use policy) |
| Crashlytics | DONE-NEEDS-CONFIG | android/build.gradle.kts:4, android/app/build.gradle.kts:7; lib/services/platform_hardening.dart:49-63 | Off on web and in debug unless `--dart-define=CRASHLYTICS_IN_DEBUG=true` | Enable Crashlytics in the console |
| App Check | DONE-NEEDS-CONFIG | platform_hardening.dart:30-46; functions/src/lib/appCheck.ts:9-19, index.ts:10 | Not enforced (default false); on web, App Check is skipped without a site key | Register the Android app with Play Integrity (SHA-256); register debug tokens for debug builds; web: reCAPTCHA v3 key via `--dart-define=RECAPTCHA_SITE_KEY=...`; then `ENFORCE_APP_CHECK=true` in functions/.env and enforce in the console for Firestore/Storage |
| Rate limiter | DONE | sos.ts:21,53; requests.ts:22,110; donations.ts:113; notReady.ts:17,51; sms.ts SMS_MAX_PER_HOUR | – | none |
| Extras (pdf, fl_chart, share_plus, shared_preferences, connectivity_plus, image_picker, url_launcher, permission_handler) | DONE (with an equivalent for fl_chart) | pubspec.yaml:35-58 | fl_chart is not used; a custom `AdminBarChart` stands in (lib/screens/admin/widgets/admin_widgets.dart:88) | none |
| Cloudflare Worker (optional pilot, stages 1-3, off by default) | MISSING | no worker code, no wrangler config, no client switch anywhere | whole optional layer | (would need a Cloudflare account + worker URL) |
| Architecture: sensitive actions server-only | DONE | rules: donations/commitments/callSessions/blood_requests create `allow write: if false`; points awarded only in receiver.ts:233 | – | – |

## 4.3 Administrator
| Item | Verdict | Evidence | Missing | Prod config |
|---|---|---|---|---|
| Admin role in a protected DB field, not an email list | DONE | firestore.rules:68-90,94 (`role == 'user'` on create; role not in userEditableFields); guard.ts:22 `user.role === 'admin'`; storage.rules:7-10 | No callable or script to grant admin | Bootstrap the first admin by hand: set `users/{uid}.role = 'admin'` in the console or with the Admin SDK |
| Admin reviews urgent requests, reports, disputes, users, banners, announcements, analytics | DONE | admin_dashboard_screen.dart:66-93 (13 sections) | – | – |

## 6.10 Administrator web panel
| Feature | Verdict | Evidence | Missing | Prod config |
|---|---|---|---|---|
| Panel at /admin/login + dashboard (Total Users, Requests, Donations, Active Users) | DONE-NEEDS-CONFIG | admin_login_screen.dart:9 `kAdminLoginRoute='/admin/login'`, :47-55 role check + signOut; main.dart:110-112 AdminGuard; adminPanel.ts:137 totals | firebase.json has no `hosting` block, so there is no deploy target for the web build; web FirebaseOptions are `'XXX'` | Add a hosting config (public: build/web, SPA rewrite to /index.html), `flutter build web`, `firebase deploy --only hosting`; add the hosting domain to Auth authorized domains |
| Users | PARTIAL | admin_users_screen.dart:33-39 (name/email prefix search), :78-83 status filter, details dialog, suspend/reactivate (adminPanel.ts:156), revoke, delete (adminPanel.ts:187), last login shown (:95) | No "update details" (an admin cannot edit name/blood group/etc.; only status). The status filter runs client-side on each page (admin_users_screen.dart:83), so pages can come out sparse or empty | none |
| Blood requests (view, close/archive) | DONE | admin_requests_screen.dart:34-36; adminPanel.ts:305 adminRequestAction (close/cancel + note + audit) | – | – |
| Emergency review (approve/reject/flag/clarification, required note, 2h escalation) | DONE | admin.ts:9-31 DECISIONS + `reqString(note,1,…)`; adminPanel.ts:276 replyEmergencyClarification; schedules.ts:45-67 (2h cutoff, every 15 min) | – | Cloud Scheduler (Blaze) |
| Donor verification review (approve/reject/more info, revoke) | DONE | adminPanel.ts:341,378,403; donor_verification_screen.dart | – | – |
| Donations with dispute info | DONE | admin_donations_screen.dart:41-71; donations.ts:101,180 | – | – |
| Reports & flagged reports (pending/investigating/resolved/dismissed, admin notes) | DONE | misuse_reports_screen.dart:26-28; adminPanel.ts:424 | – | – |
| Notifications & broadcasts | DONE | adminPanel.ts:446 sendBroadcast (audience, mute-aware, counts); admin_broadcasts_screen.dart:111 history | "Review notification activity" means broadcast history only | – |
| Awareness banners (EN/UR, priority 0-100, start/end, image) | DONE | adminPanel.ts:479; adminLogic.ts:146-190 validateBanner; admin_banners_screen.dart | – | – |
| Analytics (status/blood group, donor totals, date range + group filters, 5-min cache, response-rate/timing) | DONE | adminPanel.ts:77-153 (cache via admin_cache, `response` summary); response_analytics_card.dart | Capped at 5000 requests/donations; a `truncated` flag is shown | composite + CG field override on commitments.acceptedAt (present) |
| Audit log | DONE | admin_audit_log_screen.dart:46; auditIn() across adminPanel.ts, admin.ts:46, donations.ts, rewards.ts | Admin `confirmDonation` (receiver.ts:190) and admin reads of private contact (admin_service.dart:159) are not audit-logged | – |
| Exports (paginated, selected collections) | DONE | adminPanel.ts:543-556; adminLogic.ts:112-142 whitelist + stripPrivate | – | – |

## 7 Security, privacy and abuse prevention
| Feature | Verdict | Evidence | Missing | Prod config |
|---|---|---|---|---|
| Firestore & Storage rules | PARTIAL | firestore.rules (deny-by-default; callSessions/donations/commitments `write: if false`) | `users/{uid}` `allow read: if signedIn()` (firestore.rules:93) exposes every user's **email**, lastLoginAt, accountStatus and verificationStatus to any signed-in user. A modified client can list the whole collection. See security bug S1 | deploy rules |
| Authorized server workflows (signed-in, active, role) | DONE | guard.ts:14-24; every onCall uses requireActiveCaller/requireAdmin except deleteAccount/exportMyData (requireSignedIn, account.ts:26, intentional) and verifyCertificate (auth only) / verifyCertificateHttp (public by design) | – | – |
| Private contact data | DONE | firestore.rules:112-127 (owner+admin), :160-174 request private/details; chat.ts:101 sharePhoneNumber | – | – |
| Location privacy (opt-in, approximate) | DONE | donor_profile_screen.dart:299-313 (clears coords when off); geo.ts:15 rounding; live_locations owner/requester-only (rules:346-409) | Approximation is client-side only; rules do not enforce 2 dp (affects only the user's own data) | – |
| Rate limits (SOS 3/h, requests 20/h, disputes 5/h, not-ready 5s) | DONE | sos.ts:21; requests.ts:22; donations.ts:113 (DISPUTE_MAX_PER_HOUR); notReady.ts:17 | misuse_reports client create has no rate limit (rules:235-247) | – |
| Block, report, misuse reports | DONE | chat.ts:59,67,77; rules:232-248 | No throttle on reports (see above) | – |
| Two-sided confirmation, no double credit | DONE | receiver.ts:194-197 (idempotent on donations/{requestId}_{donorId}, requires `awaiting_confirmation`) | – | – |
| Admin role protection | DONE | see 4.3 | – | – |
| Secrets on the server | DONE-NEEDS-CONFIG | calls.ts:37-38; sms.ts:24-26; no keys in lib/ (grep) | – | AGORA_APP_ID, AGORA_APP_CERTIFICATE, TWILIO_* secrets |
| App Check and Crashlytics | DONE-NEEDS-CONFIG | see 3.1 | – | see 3.1 |
| Password policy (min 10, upper, lower, number, symbol) | DONE-NEEDS-CONFIG | lib/utils/validators.dart:60-69 (client only) | A REST/modified client can create weak passwords | Set the Firebase Auth password policy (Authentication > Settings > Password policy: enforce, min 10, require upper/lower/numeric/special) |
| Account deletion & data export | PARTIAL | account.ts:57-180 deleteAccount, :183 exportMyData | deleteAccount removes Storage only under `users/{uid}/` (account.ts:162). **Verification evidence in `verification/{uid}/` (ID documents) and `verification_requests` docs are kept.** adminDeleteUser (adminPanel.ts:187-272) deletes no Storage files and does not close/anonymise conversations or live_locations | – |

## 8.1 Cloud Functions by area (spec name → this repo)
| Spec name | Verdict | Repo function / equivalent (file:line) |
|---|---|---|
| createBloodRequest | DONE | callables/requests.ts:47 |
| acceptDonation | DONE (renamed) | acceptRequest, donor.ts:47 |
| declineRequest | DONE | donor.ts:151 |
| updateAssignment (agree, ready, withdraw, release, decline) | DONE (split) | updateCommitment agree/ready/withdraw donor.ts:172-174; releaseDonor receiver.ts:128; declineRequest donor.ts:151 |
| closeRequest | DONE (equiv.) | owner cancel through rules (firestore.rules:144-150) + onRequestCancelled triggers/requests.ts:70; auto-fulfil in confirmDonation; admin close: adminRequestAction adminPanel.ts:305 |
| getRequest | DONE (equiv.) | direct Firestore read (rules:136 read signedIn; private/details rules:160-170) |
| participantRequests | DONE (equiv.) | collection-group streams functions_service.dart:178 (commitments) + requesterId query (index present) |
| discoverRequests | DONE | donor.ts:245 |
| findDonors | DONE | receiver.ts:36 |
| notifyRequest | DONE (equiv.) | notifyDonorsForRequest triggers/requests.ts:15 (25 km, max 100) |
| donorInvitations | DONE (equiv.) | invites CG stream functions_service.dart:192; inviteDonor receiver.ts:83 |
| createSosAlert | DONE | sos.ts:26 |
| getSos | DONE (equiv.) | sosRequests doc stream functions_service.dart:210 (rules:265-270) |
| resolveSos | DONE | sos.ts:132 |
| notifyNearbyDonorsOnSOS | DONE (equiv.) | alertSosDonors services/sos.ts + sosWidenRadius schedules.ts:122 (5→10→25→50 km) |
| notifyPendingEmergency | DONE (equiv.) | onRequestCreated → notifyAdmins triggers/requests.ts:47-54 |
| onBloodRequestCreated | DONE (renamed) | onRequestCreated triggers/requests.ts:42 (+onRequestReviewed :60) |
| reviewEmergencyRequest | DONE | admin.ts:25 |
| replyEmergencyClarification | DONE | adminPanel.ts:276 |
| escalateEmergencyReviews (15 min) | DONE | schedules.ts:67 |
| confirmDonation | DONE | receiver.ts:170 |
| donationHistory | DONE (equiv.) | client query donations where donorId orderBy donationDate (index present) |
| acknowledgeDonation | DONE | donations.ts:82 |
| disputeDonation / submitDonationDispute | DONE (merged) | disputeDonation donations.ts:101; adminResolveDispute :180 |
| getDonorContact | DONE (equiv.) | sharePhoneNumber chat.ts:101 (explicit share) + request private/details for committed donors |
| dailyEligibilityCheck (9:00 PKT) | DONE | schedules.ts:97 `'0 9 * * *'` with timeZone TIME_ZONE (schedules.ts:12) |
| markConversationRead, blockUser, unblockUser, reportConversation, sharePhoneNumber | DONE | chat.ts:33,59,67,77,101 |
| onChatMessageCreated | DONE | triggers/chat.ts:136 |
| createVoiceCallSession, getVoiceCallToken, updateVoiceCallSession | DONE-NEEDS-CONFIG | calls.ts:137,215,247 (Agora secrets) |
| inviteDonor | DONE | receiver.ts:83 |
| markDonorNotReady | DONE | notReady.ts:25 |
| sendPushNotification | DONE (equiv.) | onNotificationCreated triggers/notifications.ts:14 |
| onBroadcastCreated | DONE (equiv.) | sendBroadcast callable adminPanel.ts:446 |
| SMS fallback (Twilio) | DONE-NEEDS-CONFIG | lib/sms.ts maybeSendSmsFallback |
| submitVerification, reviewVerification, revokeVerification | DONE | adminPanel.ts:341,378,403 |
| adminAction | DONE (split) | adminSetUserStatus :156, adminUpdateReport :424 (+ adminRequestAction) |
| adminRequestAction, adminAnalytics, exportPage, adminDeleteUser | DONE | adminPanel.ts:305,77,543,187 |
| submitReport | DONE (equiv.) | direct client create misuse_reports (rules:235-247) + reportConversation chat.ts:77 |
| deleteAccount | DONE | account.ts:57 (+exportMyData :183) |
| manageAwarenessBanner, recordBannerEvent | DONE | adminPanel.ts:479,521 |
| donorAwarenessBanners | DONE (equiv.) | client query awareness_banners active==true + isBannerLive filter (donor/widgets/awareness_banners.dart:31; admin_logic.dart:66) |
Extras not in the spec: expireRequests, expireVoiceCalls, startPreAcceptChat, onDeclineClosePreAcceptChat, updateTravelStatus, onCommitmentWritten{Chat,Travel}, onRequestClosed{Chat,Travel}, verifyCertificate(+Http), manageRewardItem, redeemReward, adminUpdateRedemption, adminResolveDispute.
Area-row verdicts: Requests DONE, Emergency/SOS DONE, Donations/rewards DONE, Chat & calls DONE-NEEDS-CONFIG (Agora), Notifications DONE-NEEDS-CONFIG (Twilio optional), Verification DONE, Admin & account DONE.

## 8.2 Firestore collections
| Collection | Verdict | Evidence |
|---|---|---|
| users (+private/contact) | DONE | rules:88-128; auth_service.dart:73-76 |
| blood_requests (+invites, notReadyDonors, events, commitments, declines, private/details) | DONE | rules:134-210; lib/admin.ts col helpers |
| donations | DONE | rules:229; receiver.ts:218 |
| sosRequests | DONE | rules:265; sos.ts |
| notifications | DONE | rules:220; notify.ts |
| conversations / messages | DONE | rules:416-440; triggers/chat.ts |
| callSessions | DONE | rules:445-450; calls.ts:42 |
| misuse_reports | DONE | rules:232; chat.ts:77 |
| verification_requests | DONE | rules:302; adminPanel.ts:48 |
| awareness_banners (+events) | DONE | rules:290; adminPanel.ts:479 |
| audit_logs | DONE | rules:279 |
| rate_limits | DONE | rules:272; lib/admin.ts:35 |
| hospitals | MISSING | No collection anywhere (grep). Hospitals are picked on the map + geocoding (maps/hospital_location_picker_screen.dart) instead of lookup data |
| devices | DONE | rules:252; push_service.dart:58 |
| rewards (legacy) | DONE (equiv.) | reward_items + redemptions (rules:313-323; rewards.ts) |
| broadcasts | DONE | rules:298; adminPanel.ts:446 |
| admin_cache | DONE | rules:306; adminPanel.ts:88 |
Extra collections: live_locations, sms_log, blood_drives (read-only; **no writer exists**: no callable or admin UI creates drives, so lib/screens/notification/blood_drive_alerts_screen.dart is always empty).

Index risk (needs staging verification; emulators do not enforce indexes): equality-only collection-group queries `collectionGroup('commitments').where('donorId','==',uid)` in account.ts:67, account.ts:189 and adminPanel.ts:200 rely on a COLLECTION_GROUP single-field index on commitments.donorId. Only the composite (donorId, updatedAt) is declared, and the fieldOverride covers only acceptedAt. If production returns FAILED_PRECONDITION, deleteAccount, exportMyData and adminDeleteUser break. Add a fieldOverride for commitments.donorId (COLLECTION_GROUP ASC).

## 9 Quality, testing and deployment
| Feature | Verdict | Evidence | Missing | Config |
|---|---|---|---|---|
| Automated tests | DONE | 646 tests pass (see top) | CI runs 1 of 6 rules suites and only on main | – |
| Real-device testing | MISSING | no evidence in repo (cannot be verified from code) | two-phone test of push, OTP, calls (background/killed), location, mic | real Firebase project + Agora |
| Staging and production rollout | MISSING | no .firebaserc, no hosting block, no deploy workflow; firebase_options.dart is placeholders; applicationId `com.example.bloodbank` (android/app/build.gradle.kts:27), release signed with **debug keys** (:39) | staging project, deploy runbook execution, scheduler check | `firebase use --add` (staging + prod aliases); release keystore + key.properties signingConfig; real applicationId (and a matching google-services.json; the current one is for project blood-bank-98037 / com.example.bloodbank) |
| Accessibility & visual polish | PARTIAL | test/accessibility_test.dart, l10n coverage tests pass | Visual light/dark/RTL review cannot be verified from code | – |
| iOS app | MISSING (out of scope per spec 2.4) | ios/ folder exists but firebase_options.dart:15-18 throws on iOS | – | – |

## 10 / 11 / 12 Summary, plan, limitations (re-checked against code)
| Plan item | Verdict | Evidence |
|---|---|---|
| P1 Turn on voice calling | DONE-NEEDS-CONFIG | calls.ts; voice_call_screen.dart (Agora secrets) |
| P1 Live location tracking + route/ETA | DONE | live_locations rules; live_tracking_map.dart; route_service.dart (OSRM); travel.ts |
| P1 Call icon in chat | DONE | chat_screen.dart:274,509 |
| P1 Real-device test round | MISSING | – |
| P2 Chat inbox, auto-scroll, unread, chat before accept | DONE | chat_inbox_screen.dart; preAcceptChat.ts:70 |
| P2 Full-screen incoming call, call history | DONE (needs device test) | flutter_callkit_incoming; incoming_call_handler.dart; call_history_screen.dart |
| P2 Donor verification upload | DONE | verification_upload_screen.dart; submitVerification |
| P2 Replace "Schedule Donation" placeholder | DONE | button removed; age/weight self-check in eligibility_status_screen.dart:29-30 |
| P2 Finish Urdu/RTL | DONE (per l10n tests) | test/l10n_coverage_test.dart |
| P3 Staging then production | MISSING | see 9 |
| P3 Enable SMS fallback | DONE-NEEDS-CONFIG | sms.ts |
| P3 Rewards redemption + response analytics | DONE | rewards.ts; response_analytics_card.dart |
| P3 Accessibility polish, iOS | PARTIAL / MISSING | see 9 |
| 12 Limitations / disclaimers in-app | DONE | donor_main.dart:97 (staff make the medical decision); sos.ts:57 ("call emergency services") |

## Appendix A — screen index
| Screen | Verdict | Repo file |
|---|---|---|
| Splash | DONE | splash_screen.dart |
| Login / Sign up / OTP | DONE | auth/login_screen.dart, signup_screen.dart, otp_verification_screen.dart |
| Role selection | DONE | role_selection_screen.dart |
| Donor dashboard | DONE | donor/donor_dashboard_screen.dart |
| Blood requests hub (4 tabs) | DONE | donor/blood_requests_hub.dart:92-96 |
| Request list / discover | DONE (equiv.) | inside blood_requests_hub.dart (no requests/request_list_screen.dart) |
| Request tracking | DONE | requests/request_tracking_screen.dart |
| Eligibility status, Donation history, Rewards & certificates, Donor profile | DONE | donor/*.dart (+certificate_screen.dart, certificate_verify_screen.dart) |
| Receiver dashboard, Blood request form, SOS emergency, SOS status | DONE | receiver/*.dart |
| SOS alert detail (donor) | DONE (equiv.) | SOS notification opens SosStatusScreen (notification_navigation.dart:21-22); no dedicated sos_alert_detail_screen |
| Nearby donors map | DONE | maps/nearby_donors_map_screen.dart |
| Blood requests map (donor) | DONE (equiv.) | `_RequestsMap` in blood_requests_hub.dart:483 |
| Hospital location picker | DONE | maps/hospital_location_picker_screen.dart |
| Chat, Voice call | DONE | communication/chat_screen.dart, voice_call_screen.dart (+chat_inbox, call_history) |
| Notification history | DONE (renamed) | notification/notification_list_screen.dart |
| Settings | DONE | settings/settings_screen.dart |
| Phone settings, change email | DONE (equiv.) | settings/account_security.dart (`_ChangeEmailDialog`:202, password dialog); phone handled in profile/OTP flow |
| Help & support, About, Legal | DONE | settings/help_screen.dart, about_screen.dart, legal/legal_screens.dart |
| My reports | DONE | settings/my_reports_screen.dart |
| Admin panel (login, dashboard, users, requests, donations, analytics, reports, notifications, audit, banners, reviews) | DONE | lib/screens/admin/*.dart (path differs: no admin/web/ folder) |

---

## Security bugs / issues
- **S1 (Medium, PII): any signed-in user can read every user's email.** firestore.rules:93 `match /users/{uid} { allow read: if signedIn(); }`, and the users doc stores `email` (rules:96-99 require it). A modified client can list the whole collection (email, name, bloodGroup, approxLat/Lng of sharing donors, lastLoginAt, accountStatus, verificationStatus). Fix: move email to private/contact, or restrict list queries and serve public profiles through callables.
- **S2 (Medium, privacy): deleted accounts keep their ID evidence.** deleteAccount deletes Storage only under `users/{uid}/` (account.ts:162); `verification/{uid}/*` files and verification_requests docs stay. adminDeleteUser (adminPanel.ts:187-272) deletes no Storage at all, does not close or anonymise conversations, and leaves live_locations docs.
- **S3 (Low-Med, config): the committed Firebase config is placeholders** (lib/firebase_options.dart all `'XXX'`), and release builds are signed with debug keys under `com.example.bloodbank` (android/app/build.gradle.kts:27,39).
- **S4 (Low, policy only on the client): the password policy is client-side** (validators.dart:60-69); without the Auth password policy, direct REST sign-up bypasses it.
- **S5 (Low, abuse): no rate limit or size controls on misuse_reports create beyond field lengths** (rules:235-247); `reportedUserId`/`requestId` are not type-checked, so the admin queue can be spammed.
- **S6 (Low): App Check is not enforced** (appCheck.ts default false; index.ts:10), so callables accept requests without an App Check token (the integration logs show `"app":"MISSING"` accepted).
- **S7 (Low): users can still edit their profile while suspended.** The users update rule (rules:105-109) does not require isActiveUser. `lastLoginAt` is client-writable and drives the "active users" analytics (adminPanel.ts:96).
- **S8 (Info): admin reads of private phone/CNIC are not audit-logged** (admin_service.dart:159 reads Firestore directly); admin confirmDonation has no audit entry (receiver.ts:170-260).
- **S9 (Info): the public endpoint verifyCertificateHttp** (donations.ts:63) reveals donor first name, blood group, hospital and date for a known `{requestId}_{donorId}`. This is intended for QR verification, and the ids are not guessable.

## Production keys / config checklist
1. Run `flutterfire configure` for the real project (Android + Web) to replace lib/firebase_options.dart placeholders; keep google-services.json consistent with the final applicationId.
2. Change applicationId/namespace from `com.example.bloodbank`; create a release keystore + signingConfig; add release SHA-1/SHA-256 in the Firebase console (Phone Auth + Play Integrity).
3. Blaze plan; enable Cloud Functions, Secret Manager, Cloud Scheduler, Eventarc, Pub/Sub, Artifact Registry, Cloud Build; region asia-south1.
4. Secrets: `AGORA_APP_ID`, `AGORA_APP_CERTIFICATE` (required before any functions deploy); optional `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER`.
5. functions/.env params: `SMS_FALLBACK_ENABLED` (default false), `ENFORCE_APP_CHECK` (default false; set true after reviewing metrics).
6. Auth console: enable Email/Password and Phone providers; set the password policy (min 10, upper/lower/number/symbol, enforce); add the hosting domain to authorized domains.
7. App Check console: register Android (Play Integrity) and Web (reCAPTCHA v3); build web with `--dart-define=RECAPTCHA_SITE_KEY=<key>`; register debug tokens; later enforce for Firestore/Storage/Functions.
8. Crashlytics: enable in the console (optional `--dart-define=CRASHLYTICS_IN_DEBUG=true`).
9. Hosting for the admin panel: add a `hosting` block to firebase.json (public build/web, SPA rewrite), `flutter build web`, deploy.
10. Deploy firestore.rules, storage.rules, firestore.indexes.json; consider adding a fieldOverride for the `commitments.donorId` COLLECTION_GROUP index.
11. Bootstrap the admin: set `users/{uid}.role='admin'` manually.
12. Agora console project (App ID + Certificate, token auth enabled); Twilio account + sender number (optional).
13. `.firebaserc` with staging and prod aliases; extend CI to run all 6 rules suites and to trigger on the feature branch.

## Verdict counts (rows above)
DONE 108 (incl. named equivalents) · DONE-NEEDS-CONFIG 16 · PARTIAL 6 · MISSING 7
PARTIAL: Admin Users (no detail edit), Security rules (email leak), Account deletion (evidence retained), Accessibility polish, Collections row hospitals/devices/… (hospitals missing), P3 a11y/iOS.
MISSING: Google Fonts, Cloudflare Worker pilot, hospitals collection, Real-device testing, Staging/production rollout (x2 rows: section 9 + plan P3), iOS app (out of scope), P1 real-device test round.
