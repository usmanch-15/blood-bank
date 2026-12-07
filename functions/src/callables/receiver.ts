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
  optString,
  bad,
} from '../lib/guard';
import { notifyInTx } from '../lib/notify';
import { isCompatible } from '../domain/compatibility';
import { daysUntilEligible, isEligible, toDate } from '../domain/eligibility';
import { isInPakistan, roundCoordinate, MAX_RADIUS_KM, MIN_RADIUS_KM, OUTSIDE_PAKISTAN } from '../domain/geo';
import { URGENCIES, rank, round2 } from '../domain/ranking';
import { decodeCursor, paginate } from '../domain/cursor';
import {
  ACTIVE_COMMITMENT_STATUSES,
  POINTS_PER_DONATION,
  isActiveCommitment,
  isOpenStatus,
  requestBlocker,
  statusAfterConfirm,
  statusAfterOwnerClose,
  statusAfterRelease,
} from '../domain/workflow';
import { searchDonors } from '../services/donorSearch';
import { excludedDonorIds } from '../services/matching';
import { releaseActiveCommitments } from '../services/commitments';
import { closeSos } from './sos';
import { lifetimeOf } from '../domain/rewards';

const opts = { region: REGION };

// --------------------------------------------------------------- findDonors
export const findDonors = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['lat', 'lng', 'bloodGroup', 'radiusKm', 'urgency', 'requestId', 'cursor', 'limit']);
  const { lat, lng } = reqLatLng(p);
  if (!isInPakistan(lat, lng)) throw bad(OUTSIDE_PAKISTAN);
  const bloodGroup = reqBloodGroup(p, 'bloodGroup');
  const radiusKm = reqNumber(p, 'radiusKm', MIN_RADIUS_KM, MAX_RADIUS_KM);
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
    // Spec 6.4: donors who declined or were marked not ready are not shown.
    (await excludedDonorIds(requestId)).forEach((id) => exclude.add(id));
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
    const [reqSnap, donorSnap, inviteSnap, declineSnap, notReadySnap, cSnap] = await Promise.all([
      tx.get(col.request(requestId)),
      tx.get(col.users().doc(donorId)),
      tx.get(col.invite(requestId, donorId)),
      tx.get(col.decline(requestId, donorId)),
      tx.get(col.notReady(requestId, donorId)),
      tx.get(col.commitment(requestId, donorId)),
    ]);
    if (!reqSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = reqSnap.data()!;
    if (r.requesterId !== caller.uid) {
      throw new HttpsError('permission-denied', 'Only the requester can invite donors.');
    }
    const blocked = requestBlocker({ status: r.status, reviewStatus: r.reviewStatus, requiredBy: toDate(r.requiredBy) });
    if (blocked) throw new HttpsError('failed-precondition', blocked);
    if (!donorSnap.exists) throw new HttpsError('not-found', 'Donor not found.');
    const donor = donorSnap.data()!;
    const inviteStatus = inviteSnap.exists ? inviteSnap.get('status') : null;
    // Idempotent: a repeated invite is a no-op (no second push).
    if (inviteStatus === 'pending') return;
    // A declined invite is never resurrected (REAUDIT B4).
    if (inviteStatus === 'declined' || declineSnap.exists) {
      throw new HttpsError('failed-precondition', 'This donor declined your request.');
    }
    if (notReadySnap.exists) {
      throw new HttpsError('failed-precondition', 'You marked this donor as not ready for this request.');
    }
    if (cSnap.exists && (isActiveCommitment(cSnap.get('status')) || cSnap.get('status') === 'completed')) {
      throw new HttpsError('failed-precondition', 'This donor has already responded to your request.');
    }
    if ((donor.accountStatus ?? 'active') !== 'active' || donor.isDonor === false || donor.isAvailable !== true) {
      throw new HttpsError('failed-precondition', 'This donor is not available right now.');
    }
    if (!isCompatible(donor.bloodGroup, r.bloodGroup)) {
      throw new HttpsError('failed-precondition', 'This donor is not compatible with the request.');
    }
    if (!isEligible(toDate(donor.lastDonationDate))) {
      throw new HttpsError('failed-precondition', 'This donor is not eligible to donate yet (90-day rule).');
    }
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
    // Idempotent: a repeated call (e.g. network retry) is a no-op. An
    // `accepted` record (spec 6.5) is upgraded to `completed` below.
    if (donationSnap.exists && donationSnap.get('status') !== 'accepted') return;
    if (!cSnap.exists) throw new HttpsError('not-found', 'This donor has not committed to the request.');
    if (cSnap.get('status') !== 'awaiting_confirmation') {
      throw new HttpsError('failed-precondition', 'The donor has not marked the donation as done yet.');
    }
    if (!donorSnap.exists) throw new HttpsError('not-found', 'Donor not found.');
    const donor = donorSnap.data()!;
    if ((donor.accountStatus ?? 'active') !== 'active') {
      throw new HttpsError('failed-precondition', 'This donor account is suspended, so the donation cannot be confirmed.');
    }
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
    const blocked = requestBlocker({ status: r.status, reviewStatus: r.reviewStatus, requiredBy: toDate(r.requiredBy) });
    if (blocked) throw new HttpsError('failed-precondition', blocked);
    const sosSnap = r.isSos === true ? await tx.get(col.sos(requestId)) : null;

    const now = FieldValue.serverTimestamp();
    const unitsNeeded = Number(r.unitsNeeded) || 1;
    const unitsFulfilled = (Number(r.unitsFulfilled) || 0) + 1;
    const status = statusAfterConfirm(unitsNeeded, unitsFulfilled);

    const prior = donationSnap.exists ? donationSnap.data()! : null;
    tx.set(donationRef, {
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
      acceptedAt: prior?.acceptedAt ?? null,
      completedAt: now,
      createdAt: prior?.createdAt ?? now,
      updatedAt: now,
    });
    // Admin confirmations are audited (fixed id; onDonationCreatedAudit only
    // sees records created at confirmation, not upgraded `accepted` ones).
    if (caller.uid !== r.requesterId) {
      tx.set(col.auditLogs().doc(`confirm_donation_${donationId}`), {
        action: 'admin_confirm_donation',
        actorId: caller.uid,
        targetType: 'donation',
        targetId: donationId,
        requestId,
        donorId,
        requesterId: r.requesterId ?? null,
        createdAt: now,
      });
    }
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

// ------------------------------------------------------------- closeRequest
/**
 * Spec 5.2 step 7: the requester closes an open request ("got blood
 * elsewhere", "no longer needed"). With at least one unit received it becomes
 * `fulfilled`, otherwise `cancelled`; `closedReason` is stored. Active donors
 * are released (notified) and chats / live trips close via the existing
 * request-status triggers. A linked SOS is resolved.
 */
export const closeRequest = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'reason']);
  const requestId = reqId(p, 'requestId');
  const reason = optString(p, 'reason', 300);

  const result = await db.runTransaction(async (tx) => {
    const snap = await tx.get(col.request(requestId));
    if (!snap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = snap.data()!;
    if (r.requesterId !== caller.uid) {
      throw new HttpsError('permission-denied', 'Only the requester can close this request.');
    }
    if (!isOpenStatus(r.status)) {
      // Retry after a lost response: report the state it already has.
      if (r.closedBy === caller.uid) return { status: r.status as string, isSos: r.isSos === true, changed: false };
      throw new HttpsError('failed-precondition', 'This request is no longer open.');
    }
    const status = statusAfterOwnerClose(Number(r.unitsFulfilled) || 0);
    const now = FieldValue.serverTimestamp();
    tx.update(snap.ref, {
      status,
      closedReason: reason || null,
      closedBy: caller.uid,
      closedAt: now,
      updatedAt: now,
      ...(status === 'fulfilled' && r.fulfilledAt == null ? { fulfilledAt: now } : {}),
    });
    tx.create(col.events(requestId).doc(), { type: 'closed', actorId: caller.uid, status, reason: reason || null, createdAt: now });
    return { status, isSos: r.isSos === true, changed: true };
  });

  if (result.changed) {
    await releaseActiveCommitments(requestId, () => ({
      title: 'Request closed',
      body: 'The requester closed a request you committed to. Thank you for offering to help!',
      type: 'donor_released',
      data: { requestId },
    }));
    if (result.isSos) await closeSos(requestId, { cancelRequest: false });
  }
  return { status: result.status };
});
