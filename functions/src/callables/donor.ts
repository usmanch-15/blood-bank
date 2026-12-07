import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Transaction, DocumentSnapshot, DocumentData } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import {
  requireActiveCaller,
  payload,
  reqId,
  reqEnum,
  reqLatLng,
  reqNumber,
  optUrgency,
  optInt,
  bad,
} from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import { canDonateTo, isCompatible } from '../domain/compatibility';
import { daysUntilEligible, isEligible, toDate } from '../domain/eligibility';
import { distanceOrNull, isInPakistan, roundCoordinate, MAX_RADIUS_KM, MIN_RADIUS_KM, OUTSIDE_PAKISTAN } from '../domain/geo';
import { parseUrgency, rank } from '../domain/ranking';
import { decodeCursor, paginate } from '../domain/cursor';
import { approxDistanceKm, areaOf } from './requestPreview';
import { isReplaceableDonation, writeAcceptedDonation } from '../services/matching';
import {
  ACTIVE_COMMITMENT_STATUSES,
  OPEN_REQUEST_STATUSES,
  isActiveCommitment,
  isDiscoverable,
  nextCommitmentStatus,
  requestBlocker,
  statusAfterRelease,
  CommitmentAction,
} from '../domain/workflow';

const opts = { region: REGION };

/** Active commitments on a request, read inside the transaction. */
async function activeCommitments(tx: Transaction, requestId: string) {
  return tx.get(col.commitments(requestId).where('status', 'in', [...ACTIVE_COMMITMENT_STATUSES]));
}

function requireRequest(snap: DocumentSnapshot) {
  if (!snap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
  return snap.data()!;
}

// ------------------------------------------------------------ acceptRequest
export const acceptRequest = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId']);
  const requestId = reqId(p, 'requestId');
  const uid = caller.uid;

  await db.runTransaction(async (tx) => {
    const userRef = col.users().doc(uid);
    const reqRef = col.request(requestId);
    const myRef = col.commitment(requestId, uid);
    const [userSnap, reqSnap, mySnap, inviteSnap, notReadySnap, donationSnap] = await Promise.all([
      tx.get(userRef),
      tx.get(reqRef),
      tx.get(myRef),
      tx.get(col.invite(requestId, uid)),
      tx.get(col.notReady(requestId, uid)),
      tx.get(col.donation(requestId, uid)),
    ]);
    const user = userSnap.data()!;
    const r = requireRequest(reqSnap);
    const active = await activeCommitments(tx, requestId);
    const markerId: unknown = user.activeCommitmentRequestId;
    const markerSnap =
      typeof markerId === 'string' && markerId && markerId !== requestId
        ? await tx.get(col.commitment(markerId, uid))
        : null;

    if (r.requesterId === uid) {
      throw new HttpsError('failed-precondition', 'You cannot accept your own request.');
    }
    if (user.isAvailable !== true) {
      throw new HttpsError('failed-precondition', 'Turn on "Available to donate" in your profile first.');
    }
    if (!isCompatible(user.bloodGroup, r.bloodGroup)) {
      throw new HttpsError('failed-precondition', `Your blood group is not compatible with ${r.bloodGroup}.`);
    }
    const last = toDate(user.lastDonationDate);
    if (!isEligible(last)) {
      throw new HttpsError(
        'failed-precondition',
        `You can donate again in ${daysUntilEligible(last)} day(s) (90-day rule).`,
      );
    }
    const blocked = requestBlocker({ status: r.status, reviewStatus: r.reviewStatus, requiredBy: toDate(r.requiredBy) });
    if (blocked) throw new HttpsError('failed-precondition', blocked);
    if (mySnap.exists) {
      const s = mySnap.get('status');
      if (isActiveCommitment(s)) throw new HttpsError('failed-precondition', 'You have already accepted this request.');
      if (s === 'completed') throw new HttpsError('failed-precondition', 'You already donated for this request.');
      if (s === 'released') {
        throw new HttpsError('failed-precondition', 'The requester has released you from this request.');
      }
    }
    // Marked "not ready" (markDonorNotReady) even without a prior commitment.
    if (notReadySnap.exists) {
      throw new HttpsError('failed-precondition', 'The requester has released you from this request.');
    }
    if (markerSnap?.exists && isActiveCommitment(markerSnap.get('status'))) {
      throw new HttpsError(
        'failed-precondition',
        'You already have an active donation commitment. Complete or withdraw it first.',
      );
    }
    const remaining = (Number(r.unitsNeeded) || 1) - (Number(r.unitsFulfilled) || 0);
    if (active.size >= remaining) {
      throw new HttpsError('failed-precondition', 'Enough donors have already committed to this request.');
    }

    const now = FieldValue.serverTimestamp();
    tx.set(myRef, {
      requestId,
      requesterId: r.requesterId,
      donorId: uid,
      donorName: user.name ?? '',
      donorBloodGroup: user.bloodGroup ?? '',
      status: 'accepted',
      acceptedAt: now,
      agreedAt: null,
      readyAt: null,
      completedAt: null,
      updatedAt: now,
    });
    tx.update(userRef, { activeCommitmentRequestId: requestId });
    // Spec 6.5: donation record starts as `accepted` (no points yet).
    if (!donationSnap.exists || isReplaceableDonation(donationSnap.get('status'))) {
      writeAcceptedDonation(tx, requestId, uid, user, r);
    }
    tx.update(reqRef, { status: r.unitsFulfilled > 0 ? 'partially_fulfilled' : 'accepted', updatedAt: now });
    if (inviteSnap.exists && inviteSnap.get('status') === 'pending') {
      tx.update(inviteSnap.ref, { status: 'accepted', updatedAt: now });
    }
    tx.create(col.events(requestId).doc(), { type: 'accepted', actorId: uid, createdAt: now });
    notifyInTx(tx, r.requesterId, {
      title: 'A donor accepted your request',
      body: `${user.name ?? 'A donor'} (${user.bloodGroup}) accepted your request for ${r.patientName || 'your patient'}.`,
      type: 'donor_accepted',
      data: { requestId, donorId: uid },
    });
  });
  return {};
});

// ----------------------------------------------------------- declineRequest
export const declineRequest = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId']);
  const requestId = reqId(p, 'requestId');
  await db.runTransaction(async (tx) => {
    const cRef = col.commitment(requestId, caller.uid);
    const [reqSnap, inviteSnap, cSnap] = await Promise.all([
      tx.get(col.request(requestId)),
      tx.get(col.invite(requestId, caller.uid)),
      tx.get(cRef),
    ]);
    const r = requireRequest(reqSnap);
    if (r.requesterId === caller.uid) throw new HttpsError('failed-precondition', 'You cannot decline your own request.');
    const current = cSnap.exists ? cSnap.get('status') : null;
    if (isActiveCommitment(current)) {
      throw new HttpsError('failed-precondition', 'You have already accepted this request. Withdraw instead.');
    }
    const now = FieldValue.serverTimestamp();
    tx.set(col.decline(requestId, caller.uid), { donorId: caller.uid, requestId, createdAt: now });
    if (inviteSnap.exists && inviteSnap.get('status') === 'pending') {
      tx.update(inviteSnap.ref, { status: 'declined', updatedAt: now });
    }
    // Spec 6.5: an invited donor's decline is a `declined` commitment the
    // requester sees. Uninvited declines stay private (declines/{uid} only).
    if (inviteSnap.exists && (current === null || current === 'declined' || current === 'withdrawn')) {
      tx.set(cRef, {
        requestId,
        requesterId: r.requesterId,
        donorId: caller.uid,
        donorName: caller.user.name ?? '',
        donorBloodGroup: caller.user.bloodGroup ?? '',
        status: 'declined',
        declinedAt: now,
        acceptedAt: cSnap.exists ? (cSnap.get('acceptedAt') ?? null) : null,
        agreedAt: null,
        readyAt: null,
        completedAt: null,
        updatedAt: now,
      });
      tx.create(col.events(requestId).doc(), { type: 'declined', actorId: caller.uid, createdAt: now });
    }
  });
  return {};
});

// --------------------------------------------------------- updateCommitment
const ACTIONS = ['agree', 'ready', 'withdraw'] as const;

export const updateCommitment = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'action']);
  const requestId = reqId(p, 'requestId');
  const action = reqEnum<CommitmentAction>(p, 'action', ACTIONS);
  const uid = caller.uid;

  await db.runTransaction(async (tx) => {
    const cRef = col.commitment(requestId, uid);
    const reqRef = col.request(requestId);
    const userRef = col.users().doc(uid);
    const [cSnap, reqSnap, userSnap] = await Promise.all([tx.get(cRef), tx.get(reqRef), tx.get(userRef)]);
    const r = requireRequest(reqSnap);
    if (!cSnap.exists) throw new HttpsError('not-found', 'You have not accepted this request.');
    const current = cSnap.get('status');
    const next = nextCommitmentStatus(current, action);
    if (!next) {
      const why =
        action === 'agree'
          ? 'You can only agree after accepting.'
          : action === 'ready'
            ? 'Agree to donate before marking yourself ready.'
            : 'This commitment is no longer active.';
      throw new HttpsError('failed-precondition', why);
    }
    if (action !== 'withdraw') {
      const blocked = requestBlocker({ status: r.status, reviewStatus: r.reviewStatus, requiredBy: toDate(r.requiredBy) });
      if (blocked) throw new HttpsError('failed-precondition', blocked);
    }
    const active = action === 'withdraw' ? await activeCommitments(tx, requestId) : null;

    const now = FieldValue.serverTimestamp();
    const stamp = action === 'agree' ? 'agreedAt' : action === 'ready' ? 'readyAt' : 'withdrawnAt';
    tx.update(cRef, { status: next, [stamp]: now, updatedAt: now });
    tx.create(col.events(requestId).doc(), { type: next, actorId: uid, createdAt: now });
    const name = userSnap.get('name') ?? 'Your donor';
    if (action === 'withdraw') {
      if (userSnap.get('activeCommitmentRequestId') === requestId) {
        tx.update(userRef, { activeCommitmentRequestId: null });
      }
      const left = active!.docs.filter((d) => d.id !== uid).length;
      const status = statusAfterRelease(r.status, left, Number(r.unitsFulfilled) || 0);
      if (status !== r.status) tx.update(reqRef, { status, updatedAt: now });
      notifyInTx(tx, r.requesterId, {
        title: 'A donor withdrew',
        body: `${name} can no longer donate. We will keep looking for donors.`,
        type: 'donor_withdrew',
        data: { requestId, donorId: uid },
      });
    } else if (action === 'agree') {
      notifyInTx(tx, r.requesterId, {
        title: 'Donor agreed to donate',
        body: `${name} agreed to donate at ${r.hospitalName ?? 'the hospital'}.`,
        type: 'donor_agreed',
        data: { requestId, donorId: uid },
      });
    } else {
      notifyInTx(tx, r.requesterId, {
        title: 'Donor is ready',
        body: `${name} says the donation is done. Please confirm when the blood is received.`,
        type: 'donor_ready',
        data: { requestId, donorId: uid },
      });
    }
  });
  return {};
});

// --------------------------------------------------------- discoverRequests
const MAX_CANDIDATES = 1000;
const UNKNOWN_DISTANCE_KM = 1000;

/** Keys a discoverRequests row may contain (no patient / requester details). */
export const DISCOVER_KEYS = [
  'id',
  'bloodGroup',
  'urgency',
  'unitsNeeded',
  'unitsFulfilled',
  'unitsRemaining',
  'hospitalName',
  'hospitalCity',
  'hospitalLat',
  'hospitalLng',
  'distanceKm',
  'requiredBy',
  'createdAt',
  'isSos',
  'status',
] as const;

const isoOf = (v: unknown): string | null => {
  const d = toDate(v);
  return d ? d.toISOString() : null;
};

/** Pure redaction for one discovered request (spec 5.1 step 5). */
export function redactDiscovered(id: string, r: DocumentData, km: number | null): Record<string, unknown> {
  const unitsNeeded = Number(r.unitsNeeded) || 1;
  const unitsFulfilled = Number(r.unitsFulfilled) || 0;
  const out: Record<string, unknown> = {
    id,
    bloodGroup: typeof r.bloodGroup === 'string' ? r.bloodGroup : null,
    urgency: typeof r.urgency === 'string' ? r.urgency : 'normal',
    unitsNeeded,
    unitsFulfilled,
    unitsRemaining: Math.max(0, unitsNeeded - unitsFulfilled),
    hospitalName: typeof r.hospitalName === 'string' ? r.hospitalName : '',
    hospitalCity: areaOf(r),
    distanceKm: approxDistanceKm(km),
    requiredBy: isoOf(r.requiredBy),
    createdAt: isoOf(r.createdAt),
    isSos: r.isSos === true,
    status: typeof r.status === 'string' ? r.status : 'pending',
  };
  if (typeof r.hospitalLat === 'number' && typeof r.hospitalLng === 'number') {
    out.hospitalLat = roundCoordinate(r.hospitalLat);
    out.hospitalLng = roundCoordinate(r.hospitalLng);
  }
  return out;
}

export const discoverRequests = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['lat', 'lng', 'radiusKm', 'urgency', 'cursor', 'limit']);
  const { lat, lng } = reqLatLng(p);
  if (!isInPakistan(lat, lng)) throw bad(OUTSIDE_PAKISTAN);
  const radiusKm = reqNumber(p, 'radiusKm', MIN_RADIUS_KM, MAX_RADIUS_KM);
  const urgency = optUrgency(p, 'urgency');
  const limit = optInt(p, 'limit', 1, 50, 20);
  let offset = 0;
  if (p.cursor != null) {
    if (typeof p.cursor !== 'string') throw bad('cursor is invalid.');
    const o = decodeCursor(p.cursor);
    if (o === null) throw bad('cursor is invalid.');
    offset = o;
  }

  const patientGroups = canDonateTo(caller.user.bloodGroup);
  if (patientGroups.length === 0) {
    throw new HttpsError('failed-precondition', 'Set your blood group in your profile first.');
  }
  const snap = await col
    .requests()
    .where('status', 'in', [...OPEN_REQUEST_STATUSES])
    .where('bloodGroup', 'in', patientGroups)
    .limit(MAX_CANDIDATES)
    .get();

  const now = new Date();
  const candidates = snap.docs.filter((d) => {
    const r = d.data();
    if (r.requesterId === caller.uid) return false;
    if (!isDiscoverable({ status: r.status, reviewStatus: r.reviewStatus, requiredBy: toDate(r.requiredBy) }, now)) {
      return false;
    }
    if (urgency && parseUrgency(r.urgency) !== urgency) return false;
    return true;
  });
  // Hide requests the caller declined (one batched read).
  const declines = candidates.length
    ? await db.getAll(...candidates.map((d) => col.decline(d.id, caller.uid)))
    : [];
  const declined = new Set(declines.filter((s) => s.exists).map((s) => s.ref.parent.parent!.id));

  type Row = { id: string; data: DocumentData; km: number | null };
  const rows: Row[] = [];
  for (const d of candidates) {
    if (declined.has(d.id)) continue;
    const r = d.data();
    // Hospitals outside Pakistan are never matched (spec 6.4).
    if (r.hospitalLat != null && !isInPakistan(r.hospitalLat, r.hospitalLng)) continue;
    const km = distanceOrNull(lat, lng, r.hospitalLat, r.hospitalLng);
    if (km !== null && km > radiusKm) continue; // unknown location is kept (as in Dart)
    rows.push({ id: d.id, data: r, km });
  }
  const ranked = rank(
    rows,
    (x) => parseUrgency(x.data.urgency),
    (x) => x.km ?? UNKNOWN_DISTANCE_KM,
  );
  const { page, nextCursor } = paginate(ranked, offset, limit);
  return {
    requests: page.map((x) => redactDiscovered(x.id, x.data, x.km)),
    nextCursor,
  };
});
