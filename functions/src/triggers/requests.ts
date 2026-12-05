import { onDocumentCreated, onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { DocumentData } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { REGION } from '../lib/admin';
import { notifyAdmins, notifyUsers } from '../lib/notify';
import { isValidLatLng } from '../domain/geo';
import { isVisibleReview } from '../domain/workflow';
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
    exclude: new Set([r.requesterId]),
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

/** reviewStatus → approved: broadcast to donors (non-SOS only). */
export const onRequestReviewed = onDocumentUpdated(triggerOpts, async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  if (before.reviewStatus === 'approved' || after.reviewStatus !== 'approved') return;
  if (after.isSos === true) return;
  await notifyDonorsForRequest(event.params.requestId, after);
});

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
