import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import {
  requireActiveCaller,
  payload,
  reqId,
  optId,
  reqLatLng,
  reqBloodGroup,
  reqString,
  optString,
  optInt,
  bad,
} from '../lib/guard';
import { checkRateLimit, isOpenStatus, normalizePhone, SOS_RADIUS_STEPS } from '../domain/workflow';
import { alertSosDonors } from '../services/sos';
import { isInPakistan, OUTSIDE_PAKISTAN } from '../domain/geo';
import { releaseActiveCommitments } from '../services/commitments';

const opts = { region: REGION };

export const SOS_MAX_PER_HOUR = 3;
const HOUR_MS = 3_600_000;
const SOS_VALID_MS = 24 * HOUR_MS;

// ---------------------------------------------------------- createSosAlert
export const createSosAlert = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, [
    'lat',
    'lng',
    'bloodGroup',
    'hospitalName',
    'hospitalAddress',
    'unitsNeeded',
    'patientName',
    'contactPhone',
    'sosId',
    'clientRequestId',
  ]);
  const { lat, lng } = reqLatLng(p);
  if (!isInPakistan(lat, lng)) throw bad(OUTSIDE_PAKISTAN);
  const bloodGroup = reqBloodGroup(p, 'bloodGroup');
  const hospitalName = reqString(p, 'hospitalName', 1, 200);
  const hospitalAddress = optString(p, 'hospitalAddress', 500);
  const unitsNeeded = optInt(p, 'unitsNeeded', 1, 10, 1);
  const patientName = optString(p, 'patientName', 100);
  const contactPhone = normalizePhone(p.contactPhone);
  if (!contactPhone) throw bad('contactPhone must be 03XXXXXXXXX or +923XXXXXXXXX.');

  // The SOS and its linked request share one id. A client-generated id makes
  // retries after a lost response duplicate-safe (REAUDIT B1).
  const clientId = optId(p, 'sosId') ?? optId(p, 'clientRequestId');
  const id = clientId ?? col.requests().doc().id;
  const created = await db.runTransaction(async (tx) => {
    const rlRef = col.rateLimit(caller.uid, 'sos');
    const [rl, existingReq, existingSos] = await Promise.all([
      tx.get(rlRef),
      tx.get(col.request(id)),
      tx.get(col.sos(id)),
    ]);
    if (existingReq.exists || existingSos.exists) {
      const owner = existingSos.exists ? existingSos.get('requesterId') : existingReq.get('requesterId');
      if (owner === caller.uid) return false; // retry: same result, no quota, no re-alert
      throw new HttpsError('already-exists', 'This SOS id is already in use. Please try again.');
    }
    const nowMs = Date.now();
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], nowMs, SOS_MAX_PER_HOUR, HOUR_MS);
    if (!allowed) {
      throw new HttpsError(
        'resource-exhausted',
        `You can send at most ${SOS_MAX_PER_HOUR} SOS alerts per hour. Please call emergency services if needed.`,
      );
    }
    const now = FieldValue.serverTimestamp();
    tx.set(rlRef, { uid: caller.uid, action: 'sos', timestamps: kept, updatedAt: now });
    tx.create(col.request(id), {
      requesterId: caller.uid,
      requesterName: caller.user.name ?? '',
      patientName: patientName || 'Emergency patient',
      patientAge: 0,
      patientGender: null,
      bloodGroup,
      urgency: 'critical',
      unitsNeeded,
      unitsFulfilled: 0,
      hospitalName,
      hospitalAddress,
      hospitalLat: lat,
      hospitalLng: lng,
      notes: 'SOS emergency alert',
      requiredBy: Timestamp.fromMillis(nowMs + SOS_VALID_MS),
      status: 'pending',
      reviewStatus: 'approved',
      isSos: true,
      sosId: id,
      createdAt: now,
      updatedAt: now,
    });
    tx.create(col.details(id), { requesterId: caller.uid, contactPhone });
    tx.create(col.sos(id), {
      requesterId: caller.uid,
      requestId: id,
      lat,
      lng,
      bloodGroup,
      hospitalName,
      unitsNeeded,
      status: 'active',
      radiusStepKm: SOS_RADIUS_STEPS[0],
      notifiedDonorIds: [],
      createdAt: now,
      updatedAt: now,
    });
    return true;
  });
  if (created) {
    await alertSosDonors(id, SOS_RADIUS_STEPS[0]);
  } else {
    // Retry: alert only if the first call failed before the first step ran.
    const s = await col.sos(id).get();
    if (s.get('status') === 'active' && s.get('lastWidenedAt') == null) await alertSosDonors(id, SOS_RADIUS_STEPS[0]);
  }
  return { sosId: id, requestId: id, created };
});

/** Marks an SOS resolved and cancels / releases its linked request. */
export async function closeSos(sosId: string, opts: { cancelRequest: boolean }): Promise<void> {
  const requestId = await db.runTransaction(async (tx) => {
    const sosSnap = await tx.get(col.sos(sosId));
    if (!sosSnap.exists) return null;
    const rid: string = sosSnap.get('requestId');
    const reqSnap = await tx.get(col.request(rid));
    const now = FieldValue.serverTimestamp();
    if (sosSnap.get('status') === 'active') {
      tx.update(sosSnap.ref, { status: 'resolved', resolvedAt: now, updatedAt: now });
    }
    if (opts.cancelRequest && reqSnap.exists && isOpenStatus(reqSnap.get('status'))) {
      tx.update(reqSnap.ref, { status: 'cancelled', updatedAt: now });
    }
    return rid;
  });
  if (requestId && opts.cancelRequest) {
    await releaseActiveCommitments(requestId, () => ({
      title: 'Emergency resolved',
      body: 'The SOS you responded to has been resolved. Thank you for helping!',
      type: 'donor_released',
      data: { requestId, sosId },
    }));
  }
}

// --------------------------------------------------------------- resolveSos
export const resolveSos = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['sosId']);
  const sosId = reqId(p, 'sosId');
  const snap = await col.sos(sosId).get();
  if (!snap.exists) throw new HttpsError('not-found', 'SOS not found.');
  if (snap.get('requesterId') !== caller.uid && !caller.isAdmin) {
    throw new HttpsError('permission-denied', 'Only the person who sent this SOS can resolve it.');
  }
  await closeSos(sosId, { cancelRequest: true });
  return {};
});
