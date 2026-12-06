/**
 * Live-location housekeeping (docs/DATA_CONTRACT.md "v4 — Live location").
 * The donor's app stops sharing by itself, but the server makes sure
 * `live_locations/{requestId}_{donorId}.active` becomes false whenever sharing
 * is no longer allowed (arrived, withdrawn, released, completed, request
 * closed) — even if the donor's phone is offline or the app was killed.
 * Rules refuse further position writes once the commitment leaves the
 * on-the-way state, so a deactivated doc stays deactivated.
 */
import { onDocumentUpdated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { FieldValue } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { isOpenStatus } from '../domain/workflow';
import { canTravel, liveLocationRef, parseTravelStatus } from '../callables/travel';

export type StopReason =
  | 'arrived'
  | 'commitment_withdrawn'
  | 'commitment_released'
  | 'commitment_completed'
  | 'commitment_inactive'
  | 'request_closed';

/**
 * Why live sharing must stop for this commitment / request state, or null if
 * it may continue. [commitmentStatus] null = commitment doc missing.
 */
export function liveStopReason(
  commitmentStatus: unknown,
  travelStatus: unknown,
  requestStatus?: unknown,
): StopReason | null {
  if (requestStatus !== undefined && !isOpenStatus(requestStatus)) return 'request_closed';
  if (commitmentStatus === 'withdrawn') return 'commitment_withdrawn';
  if (commitmentStatus === 'released') return 'commitment_released';
  if (commitmentStatus === 'completed') return 'commitment_completed';
  if (!canTravel(commitmentStatus)) return 'commitment_inactive';
  const t = parseTravelStatus(travelStatus);
  if (t === 'arrived') return 'arrived';
  if (t !== 'on_the_way') return 'commitment_inactive';
  return null;
}

/**
 * Brings live_locations/{requestId}_{donorId} in line with the CURRENT
 * commitment + request state (reads live documents, not event payloads, so
 * late / out-of-order trigger deliveries cannot switch off a fresh share).
 * Sets active=false when sharing is no longer allowed. Returns the reason, or
 * null when nothing changed.
 */
export async function reconcileLiveLocation(requestId: string, donorId: string): Promise<StopReason | null> {
  const ref = liveLocationRef(requestId, donorId);
  return db.runTransaction(async (tx) => {
    const [snap, cSnap, rSnap] = await Promise.all([
      tx.get(ref),
      tx.get(col.commitment(requestId, donorId)),
      tx.get(col.request(requestId)),
    ]);
    if (!snap.exists || snap.get('active') !== true) return null;
    const reason = liveStopReason(
      cSnap.exists ? cSnap.get('status') : null,
      cSnap.exists ? cSnap.get('travelStatus') : null,
      rSnap.exists ? rSnap.get('status') : 'cancelled',
    );
    if (!reason) return null;
    tx.update(ref, { active: false, stoppedReason: reason, stoppedAt: FieldValue.serverTimestamp() });
    return reason;
  });
}

export const onCommitmentWrittenTravel = onDocumentWritten(
  { document: 'blood_requests/{requestId}/commitments/{donorId}', region: REGION },
  async (event) => {
    const { requestId, donorId } = event.params;
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();
    if (
      before &&
      after &&
      before.status === after.status &&
      before.travelStatus === after.travelStatus
    ) {
      return;
    }
    // Cheap pre-check on the event payload; the decision uses live state.
    if (!liveStopReason(after ? after.status : null, after?.travelStatus)) return;
    const reason = await reconcileLiveLocation(requestId, donorId);
    if (reason) logger.info('live location stopped', { requestId, donorId, reason });
  },
);

export const onRequestClosedTravel = onDocumentUpdated(
  { document: 'blood_requests/{requestId}', region: REGION },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (!isOpenStatus(before.status) || isOpenStatus(after.status)) return;
    const requestId = event.params.requestId;
    const live = await db
      .collection('live_locations')
      .where('requestId', '==', requestId)
      .where('active', '==', true)
      .get();
    for (const d of live.docs) {
      await reconcileLiveLocation(requestId, String(d.get('donorId')));
    }
    if (live.size) logger.info('live locations stopped (request closed)', { requestId, count: live.size });
  },
);
