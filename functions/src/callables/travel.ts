/**
 * Donor travel status (docs/DATA_CONTRACT.md "v4 — Live location").
 *
 * updateTravelStatus({requestId, status}) — donor only. The donor's commitment
 * must be `agreed` or `awaiting_confirmation` and the request open.
 * Transitions: none → on_the_way → arrived (none → arrived allowed for donors
 * who do not share their location). Repeating the current status is a no-op
 * (no second notification). Arrived turns the live location off (via the
 * onCommitmentWrittenTravel trigger).
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, reqId, reqEnum } from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import { isOpenStatus } from '../domain/workflow';

export const TRAVEL_STATUSES = ['none', 'on_the_way', 'arrived'] as const;
export type TravelStatus = (typeof TRAVEL_STATUSES)[number];
/** Values a donor may set through the callable. */
export const SETTABLE_TRAVEL_STATUSES = ['on_the_way', 'arrived'] as const;
/** Commitment statuses in which the donor may travel / share location. */
export const TRAVEL_COMMITMENT_STATUSES = ['agreed', 'awaiting_confirmation'] as const;

export const liveLocationId = (requestId: string, donorId: string) => `${requestId}_${donorId}`;
export const liveLocationRef = (requestId: string, donorId: string) =>
  db.collection('live_locations').doc(liveLocationId(requestId, donorId));

export function parseTravelStatus(v: unknown): TravelStatus {
  return v === 'on_the_way' || v === 'arrived' ? v : 'none';
}

export function canTravel(commitmentStatus: unknown): boolean {
  return (TRAVEL_COMMITMENT_STATUSES as readonly unknown[]).includes(commitmentStatus);
}

/**
 * Result of asking to move from [current] to [next]:
 * 'noop' (already there), 'ok', or 'invalid'.
 */
export function travelTransition(current: unknown, next: TravelStatus): 'ok' | 'noop' | 'invalid' {
  const cur = parseTravelStatus(current);
  if (cur === next) return 'noop';
  if (next === 'on_the_way') return cur === 'none' ? 'ok' : 'invalid';
  if (next === 'arrived') return 'ok'; // from none or on_the_way
  return 'invalid';
}

export const updateTravelStatus = onCall({ region: REGION }, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'status']);
  const requestId = reqId(p, 'requestId');
  const status = reqEnum(p, 'status', SETTABLE_TRAVEL_STATUSES);
  const uid = caller.uid;

  return db.runTransaction(async (tx) => {
    const cRef = col.commitment(requestId, uid);
    const [cSnap, rSnap] = await Promise.all([tx.get(cRef), tx.get(col.request(requestId))]);
    if (!rSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    if (!cSnap.exists) throw new HttpsError('permission-denied', 'You have not committed to this request.');
    const r = rSnap.data()!;
    if (!isOpenStatus(r.status)) throw new HttpsError('failed-precondition', 'This request is no longer open.');
    if (!canTravel(cSnap.get('status'))) {
      throw new HttpsError('failed-precondition', 'Tap "Agree to donate" before starting your trip.');
    }
    const t = travelTransition(cSnap.get('travelStatus'), status);
    if (t === 'noop') return { travelStatus: status, changed: false };
    if (t === 'invalid') {
      throw new HttpsError('failed-precondition', 'You have already arrived at the hospital.');
    }

    const now = FieldValue.serverTimestamp();
    const update: Record<string, unknown> = { travelStatus: status, updatedAt: now };
    if (status === 'on_the_way') update.onTheWayAt = now;
    if (status === 'arrived') update.arrivedAt = now;
    tx.update(cRef, update);
    tx.create(col.events(requestId).doc(), { type: status, actorId: uid, createdAt: now });

    const donorName = String(cSnap.get('donorName') ?? '') || 'Your donor';
    notifyInTx(
      tx,
      r.requesterId,
      status === 'on_the_way'
        ? {
            title: 'Donor is on the way',
            body: `${donorName} is on the way to ${r.hospitalName || 'the hospital'}.`,
            type: 'donor_on_the_way',
            data: { requestId, donorId: uid },
          }
        : {
            title: 'Donor has arrived',
            body: `${donorName} has arrived at ${r.hospitalName || 'the hospital'}.`,
            type: 'donor_arrived',
            data: { requestId, donorId: uid },
          },
    );
    return { travelStatus: status, changed: true };
  });
});
