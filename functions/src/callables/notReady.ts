import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, reqId, optString, bad } from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import {
  ACTIVE_COMMITMENT_STATUSES,
  checkRateLimit,
  isActiveCommitment,
  isOpenStatus,
  statusAfterRelease,
} from '../domain/workflow';

const opts = { region: REGION };

/** Spec 7: "not ready" marks are limited to one every 5 seconds per requester. */
export const NOT_READY_COOLDOWN_MS = 5_000;

/**
 * markDonorNotReady (spec 6.4) — the requester marks a donor as not ready for
 * one request. Writes blood_requests/{id}/notReadyDonors/{donorId} (so
 * findDonors excludes the donor and acceptRequest refuses them) and releases
 * the donor's active commitment on this request, if any.
 */
export const markDonorNotReady = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'donorId', 'reason']);
  const requestId = reqId(p, 'requestId');
  const donorId = reqId(p, 'donorId');
  const reason = optString(p, 'reason', 200);
  if (donorId === caller.uid) throw bad('You cannot mark yourself as not ready.');

  return db.runTransaction(async (tx) => {
    const reqRef = col.request(requestId);
    const cRef = col.commitment(requestId, donorId);
    const donorRef = col.users().doc(donorId);
    const rlRef = col.rateLimit(caller.uid, 'not_ready');
    const [reqSnap, cSnap, donorSnap, rl] = await Promise.all([
      tx.get(reqRef),
      tx.get(cRef),
      tx.get(donorRef),
      tx.get(rlRef),
    ]);
    if (!reqSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = reqSnap.data()!;
    if (r.requesterId !== caller.uid) {
      throw new HttpsError('permission-denied', 'Only the requester can mark a donor as not ready.');
    }
    if (!isOpenStatus(r.status)) throw new HttpsError('failed-precondition', 'This request is no longer open.');
    if (!donorSnap.exists) throw new HttpsError('not-found', 'Donor not found.');
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], Date.now(), 1, NOT_READY_COOLDOWN_MS);
    if (!allowed) {
      throw new HttpsError('resource-exhausted', 'Please wait a few seconds before marking another donor.');
    }
    const releasing = cSnap.exists && isActiveCommitment(cSnap.get('status'));
    const active = releasing
      ? await tx.get(col.commitments(requestId).where('status', 'in', [...ACTIVE_COMMITMENT_STATUSES]))
      : null;

    const now = FieldValue.serverTimestamp();
    tx.set(rlRef, { uid: caller.uid, action: 'not_ready', timestamps: kept, updatedAt: now });
    tx.set(col.notReady(requestId, donorId), {
      donorId,
      reason: reason || 'not_ready',
      markedBy: caller.uid,
      createdAt: now,
    });
    if (releasing) {
      tx.update(cRef, { status: 'released', releasedAt: now, releaseReason: 'not_ready', updatedAt: now });
      if (donorSnap.get('activeCommitmentRequestId') === requestId) {
        tx.update(donorRef, { activeCommitmentRequestId: null });
      }
      const left = active!.docs.filter((d) => d.id !== donorId).length;
      const status = statusAfterRelease(r.status, left, Number(r.unitsFulfilled) || 0);
      if (status !== r.status) tx.update(reqRef, { status, updatedAt: now });
      notifyInTx(tx, donorId, {
        title: 'Commitment released',
        body: 'The requester marked you as not available for this request, so your commitment was released. Thank you for offering to help!',
        type: 'donor_released',
        data: { requestId },
      });
    }
    tx.create(col.events(requestId).doc(), {
      type: 'not_ready',
      actorId: caller.uid,
      donorId,
      released: releasing,
      createdAt: now,
    });
    return { released: releasing };
  });
});
