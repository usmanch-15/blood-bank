/**
 * Admin web panel callables (docs/DATA_CONTRACT.md "v3 — Admin", spec 6.10).
 * Every admin callable: signed in + active + users/{uid}.role == 'admin'
 * (server-checked), and writes an audit_logs entry.
 */
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { FieldPath, FieldValue, Timestamp, Transaction, WriteBatch, DocumentData } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { Caller, requireActiveCaller, payload, bad, reqId, reqEnum, reqString, optString } from '../lib/guard';
import { notifyAdmins, notifyInTx, notifyUsers } from '../lib/notify';
import { toPlain } from '../lib/serialize';
import { releaseActiveCommitments } from '../services/commitments';
import { ACTIVE_COMMITMENT_STATUSES, isActiveCommitment, isOpenStatus, statusAfterRelease } from '../domain/workflow';
import { closeSos } from './sos';
import { publicProfileOf } from '../triggers/publicProfile';
import { DELETED_USER_NAME, purgeUserData } from '../services/accountCleanup';
import { firstAcceptances, summarizeResponse } from '../domain/responseStats';
import {
  ADMIN_REQUEST_ACTIONS,
  AUDIENCES,
  BLOOD_GROUPS,
  DOCUMENT_TYPES,
  EXPORT_PAGE_SIZE,
  REPORT_STATUSES,
  VERIFICATION_DECISIONS,
  analyticsCacheKey,
  audienceMatches,
  bannerEventKey,
  canSubmitVerification,
  isBannerLive,
  isExportable,
  isFresh,
  isOwnEvidencePath,
  parseRange,
  statusForAdminAction,
  stripPrivate,
  summarizeDonors,
  summarizeRequests,
  validateBanner,
  verificationOutcome,
  DAY_MS,
} from '../services/adminLogic';

const opts = { region: REGION };

const adminCol = {
  cache: (id: string) => db.collection('admin_cache').doc(id),
  verifications: () => db.collection('verification_requests'),
  banners: () => db.collection('awareness_banners'),
  broadcasts: () => db.collection('broadcasts'),
  reports: () => db.collection('misuse_reports'),
};

async function requireAdmin(req: CallableRequest<unknown>): Promise<Caller> {
  const caller = await requireActiveCaller(req);
  if (!caller.isAdmin) throw new HttpsError('permission-denied', 'Only admins can do this.');
  return caller;
}

type AuditEntry = { action: string; targetType: string; targetId: string | null } & Record<string, unknown>;

function auditDoc(actorId: string, e: AuditEntry) {
  return { ...e, actorId, createdAt: FieldValue.serverTimestamp() };
}
function auditIn(w: Transaction | WriteBatch, actorId: string, e: AuditEntry): void {
  // Transaction.create and WriteBatch.create share the same signature.
  (w as WriteBatch).create(col.auditLogs().doc(), auditDoc(actorId, e));
}
async function audit(actorId: string, e: AuditEntry): Promise<void> {
  await col.auditLogs().add(auditDoc(actorId, e));
}

const count = async (q: FirebaseFirestore.Query) => (await q.count().get()).data().count;
const ms = (v: unknown): number | null => (v instanceof Timestamp ? v.toMillis() : null);

// ---------------------------------------------------------------- analytics
/** Max Auth users scanned for activity (pages of 1000). */
const AUTH_SCAN_PAGES = 50;

/**
 * uid → last activity (ms) from Firebase Auth metadata: the later of the last
 * sign-in and the last ID-token refresh. Both are written by Firebase Auth,
 * so a modified client cannot fake them (unlike users.lastLoginAt).
 */
async function authLastActive(): Promise<Map<string, number>> {
  const out = new Map<string, number>();
  let token: string | undefined;
  for (let i = 0; i < AUTH_SCAN_PAGES; i++) {
    const page = await getAuth().listUsers(1000, token);
    for (const u of page.users) {
      const t = lastActiveMs(u.metadata.lastSignInTime, u.metadata.lastRefreshTime);
      if (t !== null) out.set(u.uid, t);
    }
    token = page.pageToken;
    if (!token) break;
  }
  return out;
}

/** Later of two Auth metadata date strings, in ms; null if neither parses. */
export function lastActiveMs(signIn?: string | null, refresh?: string | null): number | null {
  const ts = [signIn, refresh].map((v) => (v ? Date.parse(v) : NaN)).filter((n) => Number.isFinite(n));
  return ts.length ? Math.max(...ts) : null;
}

export function countActiveSince(activity: Map<string, number>, sinceMs: number): number {
  let n = 0;
  for (const t of activity.values()) if (t >= sinceMs) n++;
  return n;
}

export const adminAnalytics = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data ?? {}, ['from', 'to', 'bloodGroup', 'refresh']);
  const range = parseRange(p.from, p.to);
  if (!range) throw bad('Date range is invalid (max 366 days, from before to).');
  let bloodGroup: string | null = null;
  if (p.bloodGroup != null && p.bloodGroup !== '') {
    bloodGroup = reqEnum(p, 'bloodGroup', BLOOD_GROUPS);
  }
  const nowMs = Date.now();
  const key = analyticsCacheKey(range, bloodGroup);
  const cacheRef = adminCol.cache(key);
  if (p.refresh !== true) {
    const cached = await cacheRef.get();
    if (cached.exists && isFresh(cached.get('computedAtMs'), nowMs)) {
      return { ...(cached.get('data') as Record<string, unknown>), cached: true };
    }
  }

  const from = Timestamp.fromDate(range.from);
  const to = Timestamp.fromDate(range.to);
  const since30 = Timestamp.fromMillis(nowMs - 30 * DAY_MS);
  const [users, activity, reqSnap, donSnap, donors, pendingReviews, pendingVerifications, openReports, acceptSnap] = await Promise.all([
    count(col.users()),
    // v5: activity comes from Firebase Auth metadata (server-maintained), not
    // the client-written users.lastLoginAt.
    authLastActive(),
    col.requests().where('createdAt', '>=', from).where('createdAt', '<=', to)
      .select('status', 'bloodGroup', 'urgency', 'reviewStatus', 'createdAt', 'fulfilledAt').limit(5000).get(),
    db.collection('donations').where('donationDate', '>=', from).where('donationDate', '<=', to)
      .select('bloodGroup', 'status').limit(5000).get(),
    col.users().where('isDonor', '==', true)
      .select('bloodGroup', 'isAvailable', 'verificationStatus', 'accountStatus').limit(10000).get(),
    count(col.requests().where('reviewStatus', '==', 'pending_review')),
    count(adminCol.verifications().where('status', '==', 'pending')),
    count(adminCol.reports().where('status', 'in', ['pending', 'investigating'])),
    // Response timing: acceptances since the range start (collection-group index on acceptedAt).
    db.collectionGroup('commitments').where('acceptedAt', '>=', from)
      .select('requestId', 'acceptedAt').limit(20000).get(),
  ]);
  const activeUsers = countActiveSince(activity, since30.toMillis());
  const response = summarizeResponse(
    reqSnap.docs.map((d) => ({
      id: d.id,
      urgency: d.get('urgency'),
      bloodGroup: d.get('bloodGroup'),
      status: d.get('status'),
      createdAtMs: ms(d.get('createdAt')),
      fulfilledAtMs: ms(d.get('fulfilledAt')),
    })),
    firstAcceptances(acceptSnap.docs.map((c) => ({ requestId: c.get('requestId') ?? c.ref.parent.parent?.id, acceptedAtMs: ms(c.get('acceptedAt')) }))),
    bloodGroup,
  );
  const requests = summarizeRequests(reqSnap.docs.map((d) => d.data()), bloodGroup);
  const donations = donSnap.docs.filter((d) => !bloodGroup || d.get('bloodGroup') === bloodGroup);
  const donorSummary = summarizeDonors(
    donors.docs.map((d) => ({ ...d.data(), lastLoginAtMs: activity.get(d.id) ?? null })),
    bloodGroup,
    nowMs,
  );
  const data = {
    totals: { users, requests: requests.total, donations: donations.length, activeUsers30d: activeUsers },
    requestsByStatus: requests.byStatus,
    requestsByBloodGroup: requests.byBloodGroup,
    requestsByUrgency: requests.byUrgency,
    donationsDisputed: donations.filter((d) => d.get('status') === 'disputed').length,
    donors: donorSummary,
    response,
    queues: { pendingReviews, pendingVerifications, openReports },
    range: { from: range.from.toISOString(), to: range.to.toISOString() },
    bloodGroup,
    computedAt: new Date(nowMs).toISOString(),
    truncated: reqSnap.size >= 5000 || donSnap.size >= 5000 || acceptSnap.size >= 20000,
  };
  const batch = db.batch();
  batch.set(cacheRef, { data, computedAtMs: nowMs, computedAt: FieldValue.serverTimestamp() });
  auditIn(batch, caller.uid, { action: 'view_analytics', targetType: 'analytics', targetId: key });
  await batch.commit();
  return { ...data, cached: false };
});

// ------------------------------------------------------------------- users
export const adminSetUserStatus = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['uid', 'status', 'note']);
  const uid = reqId(p, 'uid');
  const status = reqEnum(p, 'status', ['active', 'suspended'] as const);
  const note = optString(p, 'note', 1000);
  if (uid === caller.uid) throw new HttpsError('failed-precondition', 'You cannot change your own account status.');
  const ref = col.users().doc(uid);
  const prev = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'User not found.');
    if (snap.get('role') === 'admin') throw new HttpsError('failed-precondition', 'Admin accounts cannot be suspended here.');
    const previous = snap.get('accountStatus') ?? 'active';
    tx.update(ref, { accountStatus: status, statusNote: note || null, statusChangedAt: FieldValue.serverTimestamp(), statusChangedBy: caller.uid });
    auditIn(tx, caller.uid, { action: 'set_user_status', targetType: 'user', targetId: uid, previousStatus: previous, newStatus: status, note });
    return previous;
  });
  try {
    await getAuth().updateUser(uid, { disabled: status === 'suspended' });
    if (status === 'suspended') await getAuth().revokeRefreshTokens(uid);
  } catch (e) {
    if ((e as { code?: string }).code !== 'auth/user-not-found') throw e;
  }
  return { previousStatus: prev, status };
});

/**
 * Deletes another user's account: withdraws their active commitments, cancels
 * their open requests (donors released) and anonymises all of them, then
 * purgeUserData (same as deleteAccount: chats closed + anonymised,
 * verification evidence, public profile, live locations, devices,
 * notifications, contact, profile, Storage), then the Auth user.
 * Donations/reports are kept.
 */
export const adminDeleteUser = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['uid', 'note']);
  const uid = reqId(p, 'uid');
  const note = reqString(p, 'note', 1, 1000);
  if (uid === caller.uid) throw new HttpsError('failed-precondition', 'You cannot delete your own account here.');
  const userRef = col.users().doc(uid);
  const user = await userRef.get();
  if (user.exists && user.get('role') === 'admin') {
    throw new HttpsError('failed-precondition', 'Admin accounts cannot be deleted here.');
  }

  let withdrawn = 0;
  const commitments = await db.collectionGroup('commitments').where('donorId', '==', uid).get();
  for (const c of commitments.docs) {
    if (!isActiveCommitment(c.get('status'))) continue;
    const requestId = c.ref.parent.parent!.id;
    await db.runTransaction(async (tx) => {
      const reqRef = col.request(requestId);
      const [cSnap, reqSnap, active] = await Promise.all([
        tx.get(c.ref),
        tx.get(reqRef),
        tx.get(col.commitments(requestId).where('status', 'in', [...ACTIVE_COMMITMENT_STATUSES])),
      ]);
      if (!cSnap.exists || !isActiveCommitment(cSnap.get('status'))) return;
      const now = FieldValue.serverTimestamp();
      tx.update(c.ref, { status: 'withdrawn', withdrawnAt: now, updatedAt: now });
      if (reqSnap.exists) {
        const r = reqSnap.data()!;
        const left = active.docs.filter((d) => d.id !== uid).length;
        const status = statusAfterRelease(r.status, left, Number(r.unitsFulfilled) || 0);
        if (status !== r.status) tx.update(reqRef, { status, updatedAt: now });
        notifyInTx(tx, r.requesterId, {
          title: 'A donor withdrew',
          body: 'A donor on your request is no longer available. We will keep looking for donors.',
          type: 'donor_withdrew',
          data: { requestId },
        });
      }
      withdrawn++;
    });
  }

  let cancelled = 0;
  const requests = await col.requests().where('requesterId', '==', uid).get();
  for (const r of requests.docs) {
    const open = isOpenStatus(r.get('status'));
    const now = FieldValue.serverTimestamp();
    // Anonymise every request (as deleteAccount does) and drop contact details.
    const batch = db.batch();
    batch.update(r.ref, {
      requesterName: DELETED_USER_NAME,
      updatedAt: now,
      ...(open ? { status: 'cancelled', cancelledBy: caller.uid } : {}),
    });
    batch.delete(col.details(r.id));
    await batch.commit();
    if (!open) continue;
    await releaseActiveCommitments(r.id, () => ({
      title: 'Request cancelled',
      body: 'A request you committed to was closed by an admin. Thank you for offering to help!',
      type: 'donor_released',
      data: { requestId: r.id },
    }));
    if (r.get('isSos') === true) await closeSos(r.id, { cancelRequest: false });
    cancelled++;
  }

  // Shared with deleteAccount: chats, verification evidence (docs + Storage),
  // public profile, live locations, devices, notifications, contact, profile.
  const purged = await purgeUserData(uid);
  await audit(caller.uid, {
    action: 'admin_delete_user',
    targetType: 'user',
    targetId: uid,
    email: user.get('email') ?? null,
    requestsCancelled: cancelled,
    commitmentsWithdrawn: withdrawn,
    ...purged,
    note,
  });
  try {
    await getAuth().deleteUser(uid);
  } catch (e) {
    if ((e as { code?: string }).code !== 'auth/user-not-found') throw e;
  }
  logger.info('admin deleted user', { uid, by: caller.uid });
  return { requestsCancelled: cancelled, commitmentsWithdrawn: withdrawn };
});

/**
 * v5: an admin reads a user's private contact (phone, CNIC) only through this
 * callable, which writes an audit_logs entry first. Rules deny admins a direct
 * read of users/{uid}/private/contact.
 */
export const adminGetUserContact = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['uid', 'reason']);
  const uid = reqId(p, 'uid');
  const reason = optString(p, 'reason', 500);
  await audit(caller.uid, { action: 'view_user_contact', targetType: 'user', targetId: uid, reason: reason || null });
  const snap = await col.users().doc(uid).collection('private').doc('contact').get();
  if (!snap.exists) return { contact: null };
  const d = snap.data()!;
  return {
    contact: {
      phone: typeof d.phone === 'string' ? d.phone : null,
      cnic: typeof d.cnic === 'string' ? d.cnic : null,
      phoneVerified: d.phoneVerified === true,
    },
  };
});

/** Profile fields an admin may correct with adminUpdateUser. */
export const ADMIN_EDITABLE_USER_FIELDS = ['name', 'bloodGroup', 'city', 'isDonor', 'isReceiver', 'isAvailable'] as const;

/**
 * Validates an adminUpdateUser `changes` object. Returns the cleaned update
 * or an error message. Unknown keys are rejected; at least one field.
 */
export function validateAdminUserChanges(raw: unknown): Record<string, unknown> | string {
  if (raw == null || typeof raw !== 'object' || Array.isArray(raw)) return 'changes must be an object.';
  const o = raw as Record<string, unknown>;
  const keys = Object.keys(o);
  if (keys.length === 0) return 'Nothing to change.';
  const out: Record<string, unknown> = {};
  for (const k of keys) {
    const v = o[k];
    switch (k) {
      case 'name': {
        if (typeof v !== 'string' || v.trim().length < 1 || v.trim().length > 100) return 'name must be 1–100 characters.';
        out.name = v.trim();
        break;
      }
      case 'bloodGroup':
        if (v !== null && !(BLOOD_GROUPS as readonly unknown[]).includes(v)) return 'bloodGroup must be a valid blood group.';
        out.bloodGroup = v;
        break;
      case 'city': {
        if (v !== null && (typeof v !== 'string' || v.trim().length > 100)) return 'city is too long (max 100).';
        out.city = v === null || (v as string).trim() === '' ? null : (v as string).trim();
        break;
      }
      case 'isDonor':
      case 'isReceiver':
      case 'isAvailable':
        if (typeof v !== 'boolean') return `${k} must be true or false.`;
        out[k] = v;
        break;
      default:
        return `Unexpected field: ${k}.`;
    }
  }
  return out;
}

/** v5: admin corrects a user's profile details (audit-logged with before/after). */
export const adminUpdateUser = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['uid', 'changes', 'note']);
  const uid = reqId(p, 'uid');
  const note = optString(p, 'note', 1000);
  const changes = validateAdminUserChanges(p.changes);
  if (typeof changes === 'string') throw bad(changes);
  const ref = col.users().doc(uid);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'User not found.');
    const before: Record<string, unknown> = {};
    for (const k of Object.keys(changes)) before[k] = snap.get(k) ?? null;
    tx.update(ref, { ...changes, updatedByAdmin: caller.uid, updatedByAdminAt: FieldValue.serverTimestamp() });
    auditIn(tx, caller.uid, { action: 'admin_update_user', targetType: 'user', targetId: uid, before, after: changes, note: note || null });
  });
  return { updated: Object.keys(changes) };
});

/**
 * v5 one-off: (re)writes public_profiles/{uid} for every user (the
 * onUserWrittenPublicProfile trigger keeps them in sync afterwards).
 */
export const adminBackfillPublicProfiles = onCall({ ...opts, timeoutSeconds: 540 }, async (req) => {
  const caller = await requireAdmin(req);
  payload(req.data ?? {}, []);
  let written = 0;
  let last: FirebaseFirestore.QueryDocumentSnapshot | null = null;
  for (;;) {
    let q = col.users().orderBy(FieldPath.documentId()).limit(400);
    if (last) q = q.startAfter(last);
    const page = await q.get();
    if (page.empty) break;
    last = page.docs[page.docs.length - 1];
    const batch = db.batch();
    for (const d of page.docs) {
      batch.set(db.collection('public_profiles').doc(d.id), { ...publicProfileOf(d.data()), updatedAt: FieldValue.serverTimestamp() });
      written++;
    }
    await batch.commit();
    if (page.size < 400) break;
  }
  await audit(caller.uid, { action: 'backfill_public_profiles', targetType: 'collection', targetId: 'public_profiles', count: written });
  return { written };
});

// -------------------------------------------------- emergency clarification
/** Requester answers an admin's clarification question → back to pending_review. */
export const replyEmergencyClarification = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'note']);
  const requestId = reqId(p, 'requestId');
  const note = reqString(p, 'note', 1, 1000);
  const r = await db.runTransaction(async (tx) => {
    const snap = await tx.get(col.request(requestId));
    if (!snap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const d = snap.data()!;
    if (d.requesterId !== caller.uid) throw new HttpsError('permission-denied', 'Only the requester can reply.');
    if (d.reviewStatus !== 'clarification') {
      throw new HttpsError('failed-precondition', 'This request is not waiting for clarification.');
    }
    const now = FieldValue.serverTimestamp();
    tx.update(snap.ref, { reviewStatus: 'pending_review', clarificationReply: note, clarificationRepliedAt: now, updatedAt: now });
    tx.create(col.events(requestId).doc(), { type: 'clarification_reply', actorId: caller.uid, note, createdAt: now });
    auditIn(tx, caller.uid, { action: 'reply_emergency_clarification', targetType: 'blood_request', targetId: requestId, note });
    return d;
  });
  await notifyAdmins({
    title: 'Clarification received',
    body: `The requester answered your question on a ${r.urgency} ${r.bloodGroup} request.`,
    type: 'request_review',
    data: { requestId },
  });
  return {};
});

// ---------------------------------------------------------------- requests
export const adminRequestAction = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['requestId', 'action', 'note']);
  const requestId = reqId(p, 'requestId');
  const action = reqEnum(p, 'action', ADMIN_REQUEST_ACTIONS);
  const note = reqString(p, 'note', 1, 1000);
  const status = statusForAdminAction(action);
  const isSos = await db.runTransaction(async (tx) => {
    const snap = await tx.get(col.request(requestId));
    if (!snap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = snap.data()!;
    if (!isOpenStatus(r.status)) throw new HttpsError('failed-precondition', 'Only open requests can be closed or cancelled.');
    const now = FieldValue.serverTimestamp();
    tx.update(snap.ref, { status, adminAction: action, adminNote: note, adminActionBy: caller.uid, adminActionAt: now, updatedAt: now });
    tx.create(col.events(requestId).doc(), { type: `admin_${action}`, actorId: caller.uid, note, createdAt: now });
    auditIn(tx, caller.uid, { action: `admin_request_${action}`, targetType: 'blood_request', targetId: requestId, previousStatus: r.status, newStatus: status, note });
    notifyInTx(tx, r.requesterId, {
      title: action === 'close' ? 'Request closed by admin' : 'Request cancelled by admin',
      body: `An admin ${action === 'close' ? 'closed' : 'cancelled'} your request. Note: ${note}`,
      type: 'request_review',
      data: { requestId },
    });
    return r.isSos === true;
  });
  // cancel: onRequestCancelled also releases; releaseActiveCommitments is idempotent.
  await releaseActiveCommitments(requestId, () => ({
    title: 'Request closed',
    body: 'A request you committed to was closed by an admin. Thank you for offering to help!',
    type: 'donor_released',
    data: { requestId },
  }));
  if (isSos) await closeSos(requestId, { cancelRequest: false });
  return { status };
});

// ------------------------------------------------------------ verification
export const submitVerification = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['documentType', 'filePaths', 'note']);
  const documentType = reqEnum(p, 'documentType', DOCUMENT_TYPES);
  const note = optString(p, 'note', 500);
  const paths = p.filePaths;
  if (!Array.isArray(paths) || paths.length < 1 || paths.length > 3) throw bad('Upload 1 to 3 files.');
  if (!paths.every((x) => isOwnEvidencePath(x, caller.uid))) throw bad('Evidence files must be in your own verification folder.');
  const ref = adminCol.verifications().doc();
  await db.runTransaction(async (tx) => {
    const uRef = col.users().doc(caller.uid);
    const u = await tx.get(uRef);
    if (u.get('isDonor') !== true) throw new HttpsError('failed-precondition', 'Only donors can request verification.');
    if (!canSubmitVerification(u.get('verificationStatus'))) {
      throw new HttpsError('failed-precondition', u.get('verificationStatus') === 'verified'
        ? 'You are already verified.' : 'Your previous submission is still being reviewed.');
    }
    const now = FieldValue.serverTimestamp();
    tx.create(ref, {
      userId: caller.uid,
      userName: u.get('name') ?? '',
      bloodGroup: u.get('bloodGroup') ?? null,
      documentType,
      filePaths: paths,
      note,
      status: 'pending',
      previousUserStatus: u.get('verificationStatus') ?? 'unverified',
      createdAt: now,
      updatedAt: now,
    });
    tx.update(uRef, { verificationStatus: 'pending' });
    auditIn(tx, caller.uid, { action: 'submit_verification', targetType: 'verification_request', targetId: ref.id });
  });
  await notifyAdmins({ title: 'New verification request', body: 'A donor submitted verification evidence.', type: 'verification_update', data: { verificationId: ref.id } });
  return { verificationId: ref.id };
});

export const reviewVerification = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['verificationId', 'decision', 'note']);
  const id = reqId(p, 'verificationId');
  const decision = reqEnum(p, 'decision', VERIFICATION_DECISIONS);
  const note = reqString(p, 'note', 1, 1000);
  const out = verificationOutcome(decision);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(adminCol.verifications().doc(id));
    if (!snap.exists) throw new HttpsError('not-found', 'Verification request not found.');
    if (snap.get('status') !== 'pending') throw new HttpsError('failed-precondition', 'This request was already reviewed.');
    const userId: string = snap.get('userId');
    const uRef = col.users().doc(userId);
    const u = await tx.get(uRef);
    const now = FieldValue.serverTimestamp();
    tx.update(snap.ref, { status: out.requestStatus, adminNote: note, reviewedBy: caller.uid, reviewedAt: now, updatedAt: now });
    if (u.exists) tx.update(uRef, { verificationStatus: out.userStatus });
    auditIn(tx, caller.uid, { action: 'review_verification', targetType: 'verification_request', targetId: id, userId, decision, note });
    if (u.exists) {
      notifyInTx(tx, userId, { title: out.title, body: `${out.body} Note: ${note}`, type: 'verification_update', data: { verificationId: id } });
    }
  });
  return { status: out.requestStatus };
});

export const revokeVerification = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['uid', 'note']);
  const uid = reqId(p, 'uid');
  const note = reqString(p, 'note', 1, 1000);
  const approved = await adminCol.verifications().where('userId', '==', uid).where('status', '==', 'approved').get();
  await db.runTransaction(async (tx) => {
    const uRef = col.users().doc(uid);
    const u = await tx.get(uRef);
    if (!u.exists) throw new HttpsError('not-found', 'User not found.');
    if (u.get('verificationStatus') !== 'verified') throw new HttpsError('failed-precondition', 'This donor is not verified.');
    const now = FieldValue.serverTimestamp();
    tx.update(uRef, { verificationStatus: 'revoked' });
    for (const d of approved.docs) tx.update(d.ref, { status: 'revoked', revokedBy: caller.uid, revokedAt: now, revokeNote: note, updatedAt: now });
    auditIn(tx, caller.uid, { action: 'revoke_verification', targetType: 'user', targetId: uid, note });
    notifyInTx(tx, uid, { title: 'Verification revoked', body: `An admin revoked your Verified badge. Note: ${note}`, type: 'verification_update', data: {} });
  });
  return {};
});

// ----------------------------------------------------------------- reports
export const adminUpdateReport = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['reportId', 'status', 'note']);
  const reportId = reqId(p, 'reportId');
  const status = reqEnum(p, 'status', REPORT_STATUSES);
  const note = reqString(p, 'note', 1, 1000);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(adminCol.reports().doc(reportId));
    if (!snap.exists) throw new HttpsError('not-found', 'Report not found.');
    const now = FieldValue.serverTimestamp();
    const closed = status === 'resolved' || status === 'dismissed';
    tx.update(snap.ref, { status, adminNotes: note, adminReviewedBy: caller.uid, reviewedAt: now, resolvedAt: closed ? now : null });
    auditIn(tx, caller.uid, { action: 'update_report', targetType: 'misuse_report', targetId: reportId, previousStatus: snap.get('status') ?? null, newStatus: status, note });
    const reporter = snap.get('reporterId');
    if (typeof reporter === 'string' && reporter) {
      notifyInTx(tx, reporter, { title: 'Report update', body: `Your report is now ${status}. ${note}`, type: 'report_update', data: { reportId } });
    }
  });
  return {};
});

// -------------------------------------------------------------- broadcasts
export const sendBroadcast = onCall({ ...opts, timeoutSeconds: 300 }, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['title', 'body', 'audience']);
  const title = reqString(p, 'title', 1, 100);
  const body = reqString(p, 'body', 1, 1000);
  const audience = reqEnum(p, 'audience', AUDIENCES);
  const ref = adminCol.broadcasts().doc();
  await ref.set({ title, body, audience, sentBy: caller.uid, status: 'sending', recipientCount: 0, createdAt: FieldValue.serverTimestamp() });
  let recipients = 0;
  let matched = 0;
  let last: FirebaseFirestore.QueryDocumentSnapshot | null = null;
  for (;;) {
    let q = col.users().orderBy(FieldPath.documentId()).select('isDonor', 'isReceiver', 'accountStatus', 'notificationPrefs').limit(500);
    if (last) q = q.startAfter(last);
    const page = await q.get();
    if (page.empty) break;
    last = page.docs[page.docs.length - 1];
    const targets = page.docs
      .filter((d) => d.id !== caller.uid && audienceMatches(d.data(), audience))
      .map((d) => ({ uid: d.id, data: d.data() as DocumentData }));
    matched += targets.length;
    // notifyUsers batches writes and skips users who muted announcements.
    if (targets.length) recipients += (await notifyUsers(targets, { title, body, type: 'admin_broadcast', data: { broadcastId: ref.id } })).length;
    if (page.size < 500) break;
  }
  const batch = db.batch();
  batch.update(ref, { status: 'sent', recipientCount: recipients, matchedCount: matched, sentAt: FieldValue.serverTimestamp() });
  auditIn(batch, caller.uid, { action: 'send_broadcast', targetType: 'broadcast', targetId: ref.id, audience, recipients });
  await batch.commit();
  return { broadcastId: ref.id, recipientCount: recipients, mutedCount: matched - recipients };
});

// ----------------------------------------------------------------- banners
export const manageAwarenessBanner = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['action', 'bannerId', 'banner']);
  const action = reqEnum(p, 'action', ['create', 'update', 'delete'] as const);
  const now = FieldValue.serverTimestamp();
  if (action === 'delete') {
    const id = reqId(p, 'bannerId');
    const ref = adminCol.banners().doc(id);
    const batch = db.batch();
    batch.delete(ref);
    auditIn(batch, caller.uid, { action: 'delete_banner', targetType: 'awareness_banner', targetId: id });
    await batch.commit();
    return { bannerId: id };
  }
  const v = validateBanner(p.banner);
  if (typeof v === 'string') throw bad(v);
  const fields = {
    ...v,
    startAt: Timestamp.fromDate(v.startAt),
    endAt: v.endAt ? Timestamp.fromDate(v.endAt) : null,
    updatedAt: now,
    updatedBy: caller.uid,
  };
  if (action === 'create') {
    const ref = adminCol.banners().doc();
    const batch = db.batch();
    batch.create(ref, { ...fields, viewCount: 0, clickCount: 0, createdBy: caller.uid, createdAt: now });
    auditIn(batch, caller.uid, { action: 'create_banner', targetType: 'awareness_banner', targetId: ref.id, titleEn: v.titleEn });
    await batch.commit();
    return { bannerId: ref.id };
  }
  const id = reqId(p, 'bannerId');
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(adminCol.banners().doc(id));
    if (!snap.exists) throw new HttpsError('not-found', 'Banner not found.');
    tx.update(snap.ref, fields);
    auditIn(tx, caller.uid, { action: 'update_banner', targetType: 'awareness_banner', targetId: id, titleEn: v.titleEn });
  });
  return { bannerId: id };
});

/** Any active user: counts one view / click per user per banner per day. */
export const recordBannerEvent = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['bannerId', 'event']);
  const id = reqId(p, 'bannerId');
  const event = reqEnum(p, 'event', ['view', 'click'] as const);
  const counted = await db.runTransaction(async (tx) => {
    const ref = adminCol.banners().doc(id);
    const marker = ref.collection('events').doc(bannerEventKey(caller.uid, event, new Date()));
    const [snap, m] = await Promise.all([tx.get(ref), tx.get(marker)]);
    if (!snap.exists) throw new HttpsError('not-found', 'Banner not found.');
    if (!isBannerLive({ active: snap.get('active'), startAtMs: ms(snap.get('startAt')), endAtMs: ms(snap.get('endAt')) }, Date.now())) {
      return false;
    }
    if (m.exists) return false;
    tx.create(marker, { userId: caller.uid, event, createdAt: FieldValue.serverTimestamp() });
    tx.update(ref, { [event === 'view' ? 'viewCount' : 'clickCount']: FieldValue.increment(1) });
    return true;
  });
  return { counted };
});

// ------------------------------------------------------------------ export
export const exportPage = onCall(opts, async (req) => {
  const caller = await requireAdmin(req);
  const p = payload(req.data, ['collection', 'cursor']);
  if (!isExportable(p.collection)) throw bad('This collection cannot be exported.');
  const collection = p.collection;
  const cursor = p.cursor == null ? null : reqId(p, 'cursor');
  let q = db.collection(collection).orderBy(FieldPath.documentId()).limit(EXPORT_PAGE_SIZE);
  if (cursor) q = q.startAfter(cursor);
  const snap = await q.get();
  const rows = snap.docs.map((d) => ({ id: d.id, ...stripPrivate(collection, toPlain(d.data()) as Record<string, unknown>) }));
  const nextCursor = snap.size === EXPORT_PAGE_SIZE ? snap.docs[snap.size - 1].id : null;
  await audit(caller.uid, { action: 'export_page', targetType: 'collection', targetId: collection, cursor, count: rows.length });
  return { collection, rows, count: rows.length, nextCursor };
});
