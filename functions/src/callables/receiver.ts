import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import {
  requireActiveCaller,
  payload,
  reqId,
  optId,
  reqLatLng,
  reqNumber,
  reqBloodGroup,
  reqEnum,
  optInt,
  bad,
} from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import { isCompatible } from '../domain/compatibility';
import { daysUntilEligible, isEligible, toDate } from '../domain/eligibility';
import { roundCoordinate } from '../domain/geo';
import { URGENCIES, rank, round2 } from '../domain/ranking';
import { decodeCursor, paginate } from '../domain/cursor';
import {
  ACTIVE_COMMITMENT_STATUSES,
  POINTS_PER_DONATION,
  isActiveCommitment,
  isOpenStatus,
  statusAfterConfirm,
  statusAfterRelease,
} from '../domain/workflow';
import { searchDonors } from '../services/donorSearch';
import { lifetimeOf } from '../domain/rewards';

const opts = { region: REGION };

// --------------------------------------------------------------- findDonors
export const findDonors = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['lat', 'lng', 'bloodGroup', 'radiusKm', 'urgency', 'requestId', 'cursor', 'limit']);
  const { lat, lng } = reqLatLng(p);
  const bloodGroup = reqBloodGroup(p, 'bloodGroup');
  const radiusKm = reqNumber(p, 'radiusKm', 1, 1000);
  const urgency = reqEnum(p, 'urgency', URGENCIES);
  const requestId = optId(p, 'requestId');
  const limit = optInt(p, 'limit', 1, 50, 20);
  let offset = 0;
  if (p.cursor != null) {
    const o = typeof p.cursor === 'string' ? decodeCursor(p.cursor) : null;
    if (o === null) throw bad('cursor is invalid.');
    offset = o;
  }

  const exclude = new Set<string>([caller.uid]);
  if (requestId) {
    const r = await col.request(requestId).get();
    if (!r.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    if (r.get('requesterId') !== caller.uid && !caller.isAdmin) {
      throw new HttpsError('permission-denied', 'Only the requester can search donors for this request.');
    }
    const notReady = await col.request(requestId).collection('notReadyDonors').select().get();
    notReady.docs.forEach((d) => exclude.add(d.id));
  }

  const donors = await searchDonors({ lat, lng, patientGroup: bloodGroup, radiusKm, exclude });
  // Same urgency for every donor, so the score reduces to nearest-first.
  const ranked = rank(donors, () => urgency, (d) => d.distanceKm);
  const { page, nextCursor } = paginate(ranked, offset, limit);
  return {
    donors: page.map((d) => ({
      uid: d.uid,
      name: d.data.name ?? '',
      bloodGroup: d.data.bloodGroup,
      approxLat: roundCoordinate(d.data.approxLat),
      approxLng: roundCoordinate(d.data.approxLng),
      distanceKm: round2(d.distanceKm),
      profileImageUrl: d.data.profileImageUrl ?? null,
      verified: d.data.verificationStatus === 'verified',
    })),
    nextCursor,
  };
});

// -------------------------------------------------------------- inviteDonor
export const inviteDonor = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'donorId']);
  const requestId = reqId(p, 'requestId');
  const donorId = reqId(p, 'donorId');
  if (donorId === caller.uid) throw bad('You cannot invite yourself.');

  await db.runTransaction(async (tx) => {
    const [reqSnap, donorSnap, inviteSnap] = await Promise.all([
      tx.get(col.request(requestId)),
      tx.get(col.users().doc(donorId)),
      tx.get(col.invite(requestId, donorId)),
    ]);
    if (!reqSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = reqSnap.data()!;
    if (r.requesterId !== caller.uid) {
      throw new HttpsError('permission-denied', 'Only the requester can invite donors.');
    }
    if (!isOpenStatus(r.status)) throw new HttpsError('failed-precondition', 'This request is no longer open.');
    if (!donorSnap.exists) throw new HttpsError('not-found', 'Donor not found.');
    const donor = donorSnap.data()!;
    if (!isCompatible(donor.bloodGroup, r.bloodGroup)) {
      throw new HttpsError('failed-precondition', 'This donor is not compatible with the request.');
    }
    if (inviteSnap.exists && inviteSnap.get('status') === 'pending') return; // already invited
    const now = FieldValue.serverTimestamp();
    tx.set(col.invite(requestId, donorId), {
      donorId,
      requestId,
      requesterId: caller.uid,
      requesterName: r.requesterName || caller.user.name || '',
      status: 'pending',
      createdAt: now,
    });
    notifyInTx(tx, donorId, {
      title: 'You have been invited to donate',
      body: `${r.requesterName || 'A requester'} needs ${r.bloodGroup} blood at ${r.hospitalName ?? 'a hospital'}.`,
      type: 'invitation',
      data: { requestId },
    });
  });
  return {};
});

// ------------------------------------------------------------- releaseDonor
export const releaseDonor = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'donorId']);
  const requestId = reqId(p, 'requestId');
  const donorId = reqId(p, 'donorId');

  await db.runTransaction(async (tx) => {
    const reqRef = col.request(requestId);
    const cRef = col.commitment(requestId, donorId);
    const donorRef = col.users().doc(donorId);
    const [reqSnap, cSnap, donorSnap] = await Promise.all([tx.get(reqRef), tx.get(cRef), tx.get(donorRef)]);
    if (!reqSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = reqSnap.data()!;
    if (r.requesterId !== caller.uid) {
      throw new HttpsError('permission-denied', 'Only the requester can release a donor.');
    }
    if (!cSnap.exists || !isActiveCommitment(cSnap.get('status'))) {
      throw new HttpsError('failed-precondition', 'This donor has no active commitment on your request.');
    }
    const active = await tx.get(col.commitments(requestId).where('status', 'in', [...ACTIVE_COMMITMENT_STATUSES]));

    const now = FieldValue.serverTimestamp();
    tx.update(cRef, { status: 'released', releasedAt: now, updatedAt: now });
    if (donorSnap.get('activeCommitmentRequestId') === requestId) {
      tx.update(donorRef, { activeCommitmentRequestId: null });
    }
    tx.set(col.notReady(requestId, donorId), { donorId, reason: 'released', createdAt: now });
    const left = active.docs.filter((d) => d.id !== donorId).length;
    const status = statusAfterRelease(r.status, left, Number(r.unitsFulfilled) || 0);
    if (status !== r.status) tx.update(reqRef, { status, updatedAt: now });
    tx.create(col.events(requestId).doc(), { type: 'released', actorId: caller.uid, donorId, createdAt: now });
    notifyInTx(tx, donorId, {
      title: 'You have been released',
      body: 'The requester no longer needs your donation for this request. Thank you!',
      type: 'donor_released',
      data: { requestId },
    });
  });
  return {};
});

// ---------------------------------------------------------- confirmDonation
export const confirmDonation = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'donorId']);
  const requestId = reqId(p, 'requestId');
  const donorId = reqId(p, 'donorId');
  const donationId = `${requestId}_${donorId}`;

  await db.runTransaction(async (tx) => {
    const reqRef = col.request(requestId);
    const cRef = col.commitment(requestId, donorId);
    const donorRef = col.users().doc(donorId);
    const donationRef = col.donation(requestId, donorId);
    const [reqSnap, cSnap, donorSnap, donationSnap] = await Promise.all([
      tx.get(reqRef),
      tx.get(cRef),
      tx.get(donorRef),
      tx.get(donationRef),
    ]);
    if (!reqSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = reqSnap.data()!;
    if (r.requesterId !== caller.uid && !caller.isAdmin) {
      throw new HttpsError('permission-denied', 'Only the requester can confirm this donation.');
    }
    // Idempotent: a repeated call (e.g. network retry) is a no-op.
    if (donationSnap.exists) return;
    if (!cSnap.exists) throw new HttpsError('not-found', 'This donor has not committed to the request.');
    if (cSnap.get('status') !== 'awaiting_confirmation') {
      throw new HttpsError('failed-precondition', 'The donor has not marked the donation as done yet.');
    }
    if (!donorSnap.exists) throw new HttpsError('not-found', 'Donor not found.');
    const donor = donorSnap.data()!;
    if (!isCompatible(donor.bloodGroup, r.bloodGroup)) {
      throw new HttpsError('failed-precondition', 'Donor blood group is not compatible with this request.');
    }
    const last = toDate(donor.lastDonationDate);
    if (!isEligible(last)) {
      throw new HttpsError(
        'failed-precondition',
        `This donor is not eligible yet (${daysUntilEligible(last)} day(s) left on the 90-day rule).`,
      );
    }
    if (!isOpenStatus(r.status)) throw new HttpsError('failed-precondition', 'This request is no longer open.');
    const sosSnap = r.isSos === true ? await tx.get(col.sos(requestId)) : null;

    const now = FieldValue.serverTimestamp();
    const unitsNeeded = Number(r.unitsNeeded) || 1;
    const unitsFulfilled = (Number(r.unitsFulfilled) || 0) + 1;
    const status = statusAfterConfirm(unitsNeeded, unitsFulfilled);

    tx.create(donationRef, {
      donorId,
      donorName: donor.name ?? '',
      requesterId: r.requesterId,
      requestId,
      bloodGroup: donor.bloodGroup,
      hospitalName: r.hospitalName ?? '',
      donationDate: now,
      pointsEarned: POINTS_PER_DONATION,
      status: 'completed',
      confirmedBy: caller.uid,
      createdAt: now,
    });
    const donorUpdate: Record<string, unknown> = {
      rewardPoints: FieldValue.increment(POINTS_PER_DONATION),
      // v4: tier basis; pre-v4 docs start from rewardPoints (lifetimeOf).
      lifetimePoints: lifetimeOf(donor) + POINTS_PER_DONATION,
      totalDonations: FieldValue.increment(1),
      lastDonationDate: now,
    };
    if (donor.activeCommitmentRequestId === requestId) donorUpdate.activeCommitmentRequestId = null;
    tx.update(donorRef, donorUpdate);
    tx.update(reqRef, {
      unitsFulfilled,
      status,
      updatedAt: now,
      // Response-time analytics (adminAnalytics): first time fully fulfilled.
      ...(status === 'fulfilled' && r.fulfilledAt == null ? { fulfilledAt: now } : {}),
    });
    tx.update(cRef, { status: 'completed', completedAt: now, updatedAt: now });
    if (status === 'fulfilled' && sosSnap?.exists && sosSnap.get('status') === 'active') {
      tx.update(sosSnap.ref, { status: 'resolved', resolvedAt: now, updatedAt: now });
    }
    tx.create(col.events(requestId).doc(), { type: 'completed', actorId: caller.uid, donorId, createdAt: now });
    notifyInTx(tx, donorId, {
      title: 'Donation confirmed — thank you!',
      body: `Your donation was confirmed. You earned ${POINTS_PER_DONATION} points.`,
      type: 'donation_confirmed',
      data: { requestId, donationId },
    });
  });
  return { donationId };
});
