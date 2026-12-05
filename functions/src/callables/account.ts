/**
 * Account self-service callables (spec 6.1): deleteAccount, exportMyData.
 * See docs/DATA_CONTRACT.md "v3 — Account & settings".
 */
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { FieldValue, DocumentData, QueryDocumentSnapshot } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { getStorage } from 'firebase-admin/storage';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { payload, bad } from '../lib/guard';
import { toPlain } from '../lib/serialize';
import { notifyInTx } from '../lib/notify';
import { isActiveCommitment, isOpenStatus, statusAfterRelease, ACTIVE_COMMITMENT_STATUSES } from '../domain/workflow';
import { releaseActiveCommitments } from '../services/commitments';

const opts = { region: REGION };

/** Name written over `requesterName` on a deleted user's requests. */
export const DELETED_USER_NAME = 'Deleted user';

/** Deleting requires a sign-in (or re-authentication) within this window. */
export const RECENT_LOGIN_SECONDS = 15 * 60;

/** Signed in; the profile doc may be missing (half-finished sign-up). */
async function requireSignedIn(req: CallableRequest<unknown>): Promise<{ uid: string; user: DocumentData | null }> {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to continue.');
  const snap = await col.users().doc(uid).get();
  return { uid, user: snap.exists ? snap.data()! : null };
}

/** True when the ID token was minted by a sign-in within [maxAgeSec]. */
export function isRecentLogin(authTimeSec: unknown, nowMs: number, maxAgeSec = RECENT_LOGIN_SECONDS): boolean {
  if (typeof authTimeSec !== 'number' || !Number.isFinite(authTimeSec)) return false;
  return nowMs / 1000 - authTimeSec <= maxAgeSec;
}

async function deleteQuery(docs: QueryDocumentSnapshot[]): Promise<void> {
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    for (const d of docs.slice(i, i + 400)) batch.delete(d.ref);
    await batch.commit();
  }
}

// ------------------------------------------------------------ deleteAccount
/**
 * Payload {confirm: 'DELETE'}. Requires a recent sign-in (client re-auths).
 * - Withdraws the caller's active donor commitments (requesters notified).
 * - Their requests: requesterName → "Deleted user", contact details deleted,
 *   open requests cancelled (donors released), active SOS resolved.
 * - Deletes users/{uid}, private/contact, devices/{uid}, own notifications,
 *   profile photos; writes an audit log; deletes the Auth user last.
 * Donations, commitments and misuse reports are kept (other users' records).
 */
export const deleteAccount = onCall(opts, async (req) => {
  const { uid, user } = await requireSignedIn(req);
  const p = payload(req.data ?? {}, ['confirm']);
  if (p.confirm !== 'DELETE') throw bad('Type DELETE to confirm.');
  if (user && (user.accountStatus ?? 'active') !== 'active') {
    throw new HttpsError('permission-denied', 'Your account is suspended. Please contact support to delete it.');
  }
  if (!isRecentLogin(req.auth?.token?.auth_time, Date.now())) {
    throw new HttpsError('failed-precondition', 'For your security, please sign in again before deleting your account.');
  }
  const name: string = user?.name ?? 'A donor';

  // 1. Withdraw active commitments as a donor.
  const commitments = await db.collectionGroup('commitments').where('donorId', '==', uid).get();
  let withdrawn = 0;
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
        tx.create(col.events(requestId).doc(), { type: 'withdrawn', actorId: uid, reason: 'account_deleted', createdAt: now });
        notifyInTx(tx, r.requesterId, {
          title: 'A donor withdrew',
          body: `${name} can no longer donate. We will keep looking for donors.`,
          type: 'donor_withdrew',
          data: { requestId, donorId: uid },
        });
      }
      withdrawn++;
    });
  }

  // 2. Own requests: anonymise, drop contact details, close open ones.
  const requests = await col.requests().where('requesterId', '==', uid).get();
  let closed = 0;
  for (const r of requests.docs) {
    const now = FieldValue.serverTimestamp();
    const open = isOpenStatus(r.get('status'));
    const update: Record<string, unknown> = { requesterName: DELETED_USER_NAME, updatedAt: now };
    if (open) update.status = 'cancelled';
    const batch = db.batch();
    batch.update(r.ref, update);
    batch.delete(col.details(r.id));
    await batch.commit();
    if (open) {
      closed++;
      await releaseActiveCommitments(r.id, () => ({
        title: 'Request cancelled',
        body: 'A request you committed to was closed because the requester deleted their account. Thank you for offering to help!',
        type: 'donor_released',
        data: { requestId: r.id },
      }));
    }
  }
  const sos = await col.sosRequests().where('requesterId', '==', uid).where('status', '==', 'active').get();
  for (const s of sos.docs) {
    const now = FieldValue.serverTimestamp();
    await s.ref.update({ status: 'resolved', resolvedAt: now, updatedAt: now });
  }

  // 2b. Chats: anonymise the deleted user's name and close their conversations.
  const convs = await db.collection('conversations').where('participants', 'array-contains', uid).get();
  for (const c of convs.docs) {
    await c.ref.update({
      [`participantNames.${uid}`]: DELETED_USER_NAME,
      closed: true,
      closedReason: 'account_deleted',
    });
  }

  // 3. Personal data.
  const notifications = await col.notifications().where('userId', '==', uid).get();
  await deleteQuery(notifications.docs);
  const batch = db.batch();
  batch.delete(col.users().doc(uid).collection('private').doc('contact'));
  batch.delete(col.users().doc(uid));
  batch.delete(col.device(uid));
  batch.create(col.auditLogs().doc(), {
    action: 'delete_account',
    actorId: uid,
    targetType: 'user',
    targetId: uid,
    requestsAnonymised: requests.size,
    requestsClosed: closed,
    commitmentsWithdrawn: withdrawn,
    sosResolved: sos.size,
    createdAt: FieldValue.serverTimestamp(),
  });
  await batch.commit();

  const emulatedWithoutStorage = process.env.FUNCTIONS_EMULATOR === 'true' && !process.env.FIREBASE_STORAGE_EMULATOR_HOST;
  try {
    if (!emulatedWithoutStorage) await getStorage().bucket().deleteFiles({ prefix: `users/${uid}/` });
  } catch (e) {
    // No bucket in the emulator / nothing uploaded. Not fatal.
    logger.warn('deleteAccount: storage cleanup skipped', { uid, error: String(e) });
  }

  try {
    await getAuth().deleteUser(uid);
  } catch (e) {
    if ((e as { code?: string }).code !== 'auth/user-not-found') throw e;
  }
  logger.info('account deleted', { uid, closed, withdrawn });
  return { requestsClosed: closed, commitmentsWithdrawn: withdrawn };
});

// ------------------------------------------------------------ exportMyData
/**
 * Returns everything stored about the caller as plain JSON (timestamps as
 * ISO strings): profile, private contact, requests (with contact details),
 * commitments, donations (as donor and as requester), misuse reports filed.
 */
export const exportMyData = onCall(opts, async (req) => {
  const { uid, user } = await requireSignedIn(req);
  payload(req.data ?? {}, []);

  const [contact, requests, commitments, donated, received, reports, devices] = await Promise.all([
    col.users().doc(uid).collection('private').doc('contact').get(),
    col.requests().where('requesterId', '==', uid).get(),
    db.collectionGroup('commitments').where('donorId', '==', uid).get(),
    db.collection('donations').where('donorId', '==', uid).get(),
    db.collection('donations').where('requesterId', '==', uid).get(),
    db.collection('misuse_reports').where('reporterId', '==', uid).get(),
    col.device(uid).get(),
  ]);

  const requestList = await Promise.all(
    requests.docs.map(async (r) => {
      const details = await col.details(r.id).get();
      return { id: r.id, ...r.data(), contactPhone: details.get('contactPhone') ?? null };
    }),
  );

  return toPlain({
    exportedAt: new Date(),
    format: 'blood-connect-export/v1',
    uid,
    email: req.auth?.token?.email ?? user?.email ?? null,
    profile: user,
    privateContact: contact.exists ? contact.data() : null,
    requests: requestList,
    commitments: commitments.docs.map((c) => ({ requestId: c.ref.parent.parent!.id, ...c.data() })),
    donations: donated.docs.map((d) => ({ id: d.id, ...d.data() })),
    donationsReceived: received.docs.map((d) => ({ id: d.id, ...d.data() })),
    misuseReports: reports.docs.map((d) => ({ id: d.id, ...d.data() })),
    registeredDevices: devices.exists ? ((devices.get('tokens') as unknown[] | undefined)?.length ?? 0) : 0,
  }) as Record<string, unknown>;
});
