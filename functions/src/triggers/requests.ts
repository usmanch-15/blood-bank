import { onDocumentCreated, onDocumentUpdated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { DocumentData, FieldValue } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { notifyAdmins, notifyUsers } from '../lib/notify';
import { isValidLatLng } from '../domain/geo';
import { isActiveCommitment, isDiscoverable, isVisibleReview } from '../domain/workflow';
import { toDate } from '../domain/eligibility';
import { excludedDonorIds } from '../services/matching';
import { searchDonors } from '../services/donorSearch';
import { releaseActiveCommitments } from '../services/commitments';

export const NEW_REQUEST_RADIUS_KM = 25;
export const NEW_REQUEST_MAX_DONORS = 100;

/** Notifies compatible, eligible, available donors within 25 km (max 100). */
export async function notifyDonorsForRequest(requestId: string, r: DocumentData): Promise<number> {
  if (!isValidLatLng(r.hospitalLat, r.hospitalLng)) {
    logger.info('request has no location; donor broadcast skipped', { requestId });
    return 0;
  }
  const donors = await searchDonors({
    lat: r.hospitalLat,
    lng: r.hospitalLng,
    patientGroup: r.bloodGroup,
    radiusKm: NEW_REQUEST_RADIUS_KM,
    // Spec 6.4: donors who declined / were marked not ready are not pushed.
    exclude: new Set([r.requesterId, ...(await excludedDonorIds(requestId))]),
    max: NEW_REQUEST_MAX_DONORS,
  });
  const sent = await notifyUsers(
    donors.map((d) => ({ uid: d.uid, data: d.data })),
    {
      title: `${r.bloodGroup} blood needed nearby`,
      body: `${r.hospitalName ?? 'A hospital'} needs ${r.unitsNeeded ?? 1} unit(s) of ${r.bloodGroup}.`,
      type: 'new_request',
      data: { requestId },
    },
  );
  return sent.length;
}

const triggerOpts = { region: REGION, document: 'blood_requests/{requestId}' };

export const onRequestCreated = onDocumentCreated(triggerOpts, async (event) => {
  const r = event.data?.data();
  if (!r) return;
  const requestId = event.params.requestId;
  if (r.isSos === true) return; // SOS has its own widening alerts
  if (r.reviewStatus === 'pending_review') {
    await notifyAdmins({
      title: 'Emergency request needs review',
      body: `${r.urgency} ${r.bloodGroup} request at ${r.hospitalName ?? 'a hospital'} is waiting for review.`,
      type: 'request_review',
      data: { requestId },
    });
    return;
  }
  if (isVisibleReview(r.reviewStatus)) await notifyDonorsForRequest(requestId, r);
});

/**
 * reviewStatus → approved: broadcast to donors (non-SOS only), at most once
 * per request (approvalNotifiedAt marker, so approve → flag → approve does
 * not notify twice) and only while the request is still open and not past
 * requiredBy (REAUDIT B3).
 */
export const onRequestReviewed = onDocumentUpdated(triggerOpts, async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  if (before.reviewStatus === 'approved' || after.reviewStatus !== 'approved') return;
  if (after.isSos === true) return;
  await notifyOnApproval(event.params.requestId);
});

/** Claims the one-time approval broadcast in a transaction, then sends it. */
export async function notifyOnApproval(requestId: string, now = new Date()): Promise<number> {
  const ref = col.request(requestId);
  const r = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return null;
    const d = snap.data()!;
    if (d.approvalNotifiedAt != null) return null;
    if (!isDiscoverable({ status: d.status, reviewStatus: d.reviewStatus, requiredBy: toDate(d.requiredBy) }, now)) return null;
    tx.update(ref, { approvalNotifiedAt: FieldValue.serverTimestamp() });
    return d;
  });
  if (!r) return 0;
  return notifyDonorsForRequest(requestId, r);
}

/** Owner cancelled (client write): release active commitments. */
export const onRequestCancelled = onDocumentUpdated(triggerOpts, async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  if (before.status === 'cancelled' || after.status !== 'cancelled') return;
  const requestId = event.params.requestId;
  await releaseActiveCommitments(requestId, () => ({
    title: 'Request cancelled',
    body: 'A request you committed to was cancelled by the requester. Thank you for offering to help!',
    type: 'donor_released',
    data: { requestId },
  }));
});

/**
 * Spec 6.5 donation record: when a commitment stops being active without a
 * confirmation (withdrawn by the donor, released by the requester / not
 * ready, request cancelled / expired / rejected / closed, account deleted),
 * the `accepted` donation record becomes `cancelled`. Completed records are
 * never touched. Idempotent.
 */
export const onCommitmentEndedDonation = onDocumentWritten(
  { region: REGION, document: 'blood_requests/{requestId}/commitments/{donorId}' },
  async (event) => {
    const after = event.data?.after.data();
    if (!after) return;
    const status = after.status;
    if (status !== 'withdrawn' && status !== 'released') return;
    const { requestId, donorId } = event.params;
    await cancelAcceptedDonation(requestId, donorId);
  },
);

export async function cancelAcceptedDonation(requestId: string, donorId: string): Promise<boolean> {
  return db.runTransaction(async (tx) => {
    const dRef = col.donation(requestId, donorId);
    const [dSnap, cSnap] = await Promise.all([tx.get(dRef), tx.get(col.commitment(requestId, donorId))]);
    if (!dSnap.exists || dSnap.get('status') !== 'accepted') return false;
    // Re-accepted since (late trigger): keep the fresh `accepted` record.
    if (cSnap.exists && (isActiveCommitment(cSnap.get('status')) || cSnap.get('status') === 'completed')) return false;
    const now = FieldValue.serverTimestamp();
    tx.update(dRef, {
      status: 'cancelled',
      cancelledAt: now,
      cancelReason: cSnap.get('status') ?? 'ended',
      updatedAt: now,
    });
    return true;
  });
}
