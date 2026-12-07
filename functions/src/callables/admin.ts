import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, reqId, reqEnum, reqString } from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import { releaseActiveCommitments } from '../services/commitments';
import { closeSos } from './sos';
import { isOpenStatus } from '../domain/workflow';

const DECISIONS = ['approve', 'reject', 'flag', 'clarification'] as const;
type Decision = (typeof DECISIONS)[number];
const REVIEW_STATUS: Record<Decision, string> = {
  approve: 'approved',
  reject: 'rejected',
  flag: 'flagged',
  clarification: 'clarification',
};
const MESSAGES: Record<Decision, string> = {
  approve: 'Your emergency request was approved and donors are being notified.',
  reject: 'Your emergency request was rejected by an admin.',
  flag: 'Your emergency request was flagged for further checks.',
  clarification: 'An admin needs more information about your emergency request.',
};

// --------------------------------------------------- reviewEmergencyRequest
export const reviewEmergencyRequest = onCall({ region: REGION }, async (req) => {
  const caller = await requireActiveCaller(req);
  if (!caller.isAdmin) throw new HttpsError('permission-denied', 'Only admins can review requests.');
  const p = payload(req.data, ['requestId', 'decision', 'note']);
  const requestId = reqId(p, 'requestId');
  const decision = reqEnum(p, 'decision', DECISIONS);
  const note = reqString(p, 'note', 1, 1000);
  const reviewStatus = REVIEW_STATUS[decision];

  const isSos = await db.runTransaction(async (tx) => {
    const snap = await tx.get(col.request(requestId));
    if (!snap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = snap.data()!;
    // REAUDIT B3: a closed / expired request cannot be approved (no re-broadcast).
    if (decision === 'approve' && !isOpenStatus(r.status)) {
      throw new HttpsError('failed-precondition', 'This request is no longer open.');
    }
    const now = FieldValue.serverTimestamp();
    tx.update(snap.ref, {
      reviewStatus,
      reviewNote: note,
      reviewedBy: caller.uid,
      reviewedAt: now,
      updatedAt: now,
    });
    tx.create(col.auditLogs().doc(), {
      action: 'review_emergency_request',
      actorId: caller.uid,
      targetType: 'blood_request',
      targetId: requestId,
      decision,
      previousReviewStatus: r.reviewStatus ?? null,
      newReviewStatus: reviewStatus,
      note,
      createdAt: now,
    });
    notifyInTx(tx, r.requesterId, {
      title: 'Request review update',
      body: `${MESSAGES[decision]} Note: ${note}`,
      type: 'request_review',
      data: { requestId },
    });
    return r.isSos === true;
  });

  if (decision === 'reject') {
    await releaseActiveCommitments(requestId, () => ({
      title: 'Request withdrawn',
      body: 'A request you committed to was rejected after review. You are free to help someone else.',
      type: 'donor_released',
      data: { requestId },
    }));
    if (isSos) await closeSos(requestId, { cancelRequest: false });
  }
  return {};
});
