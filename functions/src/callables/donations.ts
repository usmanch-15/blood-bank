/**
 * Donation certificates, acknowledgement and disputes
 * (docs/DATA_CONTRACT.md "v4 — Certificates, disputes, rewards"; spec 6.2, 6.10).
 */
import { onCall, onRequest, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp, Transaction } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col, db, REGION } from '../lib/admin';
import { Caller, requireActiveCaller, payload, reqId, reqEnum, reqString, optString, bad } from '../lib/guard';
import { notifyAdmins, notifyInTx } from '../lib/notify';
import { checkRateLimit } from '../domain/workflow';
import {
  DISPUTE_MAX_PER_HOUR,
  DISPUTE_OUTCOMES,
  DISPUTE_REASONS,
  DISPUTE_REASON_LABELS,
  certificateResult,
  disputeBlocker,
  lifetimeOf,
  parseCertificateCode,
  subFloor0,
} from '../domain/rewards';

const opts = { region: REGION };
const HOUR_MS = 3_600_000;
const donationRef = (id: string) => db.collection('donations').doc(id);
const reportsCol = () => db.collection('misuse_reports');

export async function requireAdminCaller(req: CallableRequest<unknown>): Promise<Caller> {
  const caller = await requireActiveCaller(req);
  if (!caller.isAdmin) throw new HttpsError('permission-denied', 'Only admins can do this.');
  return caller;
}

export function auditInTx(tx: Transaction, actorId: string, e: Record<string, unknown>): void {
  tx.create(col.auditLogs().doc(), { ...e, actorId, createdAt: FieldValue.serverTimestamp() });
}

// -------------------------------------------------------- verifyCertificate
async function lookupCertificate(code: unknown) {
  const id = parseCertificateCode(code);
  if (!id) return { valid: false as const, reason: 'invalid' as const };
  const snap = await donationRef(id).get();
  if (!snap.exists) return certificateResult(undefined, null);
  const d = snap.data()!;
  const date = d.donationDate instanceof Timestamp ? d.donationDate.toDate().toISOString() : null;
  let fallback: unknown;
  if (!d.donorName && typeof d.donorId === 'string') {
    fallback = (await col.users().doc(d.donorId).get()).get('name');
  }
  return certificateResult(d, date, fallback);
}

/** Any signed-in user. Payload {donationId} (a bare id or the full QR text). */
export const verifyCertificate = onCall(opts, async (req) => {
  if (!req.auth?.uid) throw new HttpsError('unauthenticated', 'Please sign in to continue.');
  const p = payload(req.data, ['donationId']);
  if (typeof p.donationId !== 'string' || p.donationId.length > 300) throw bad('donationId is missing or invalid.');
  return lookupCertificate(p.donationId);
});

/** Public: GET ?id=<donationId or BLOODBANK-CERT:id>. Same response as the callable. */
export const verifyCertificateHttp = onRequest({ ...opts, cors: true }, async (req, res) => {
  if (req.method !== 'GET') {
    res.status(405).json({ error: 'Use GET ?id=<donationId>' });
    return;
  }
  const id = typeof req.query.id === 'string' ? req.query.id : '';
  if (!id || id.length > 300) {
    res.status(400).json({ valid: false, reason: 'invalid' });
    return;
  }
  try {
    res.set('Cache-Control', 'no-store').json(await lookupCertificate(id));
  } catch (e) {
    logger.error('verifyCertificateHttp failed', e);
    res.status(500).json({ error: 'Could not verify right now.' });
  }
});

// ------------------------------------------------------ acknowledgeDonation
export const acknowledgeDonation = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['donationId']);
  const donationId = reqId(p, 'donationId');
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(donationRef(donationId));
    if (!snap.exists) throw new HttpsError('not-found', 'Donation not found.');
    const d = snap.data()!;
    if (d.donorId !== caller.uid) throw new HttpsError('permission-denied', 'Only the donor can acknowledge this donation.');
    if ((d.status ?? 'completed') !== 'completed') {
      throw new HttpsError('failed-precondition', 'Only completed donations can be acknowledged.');
    }
    if (d.acknowledgedAt != null) return { alreadyAcknowledged: true };
    tx.update(snap.ref, { acknowledgedAt: FieldValue.serverTimestamp() });
    return { alreadyAcknowledged: false };
  });
});

// ---------------------------------------------------------- disputeDonation
export const disputeDonation = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['donationId', 'reason', 'details']);
  const donationId = reqId(p, 'donationId');
  const reason = reqEnum(p, 'reason', DISPUTE_REASONS);
  const details = optString(p, 'details', 2000);
  if (reason === 'other' && !details) throw bad('Please describe the problem.');

  // Every validated attempt counts towards the limit (stops probing/spam).
  await db.runTransaction(async (tx) => {
    const rlRef = col.rateLimit(caller.uid, 'dispute');
    const rl = await tx.get(rlRef);
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], Date.now(), DISPUTE_MAX_PER_HOUR, HOUR_MS);
    if (!allowed) {
      throw new HttpsError('resource-exhausted', `You can dispute at most ${DISPUTE_MAX_PER_HOUR} donations per hour. Please try again later.`);
    }
    tx.set(rlRef, { uid: caller.uid, action: 'dispute', timestamps: kept, updatedAt: FieldValue.serverTimestamp() });
  });

  const reportRef = reportsCol().doc();
  const out = await db.runTransaction(async (tx) => {
    const snap = await tx.get(donationRef(donationId));
    if (!snap.exists) throw new HttpsError('not-found', 'Donation not found.');
    const d = snap.data()!;
    const why = disputeBlocker(d, caller.uid);
    if (why === 'forbidden') throw new HttpsError('permission-denied', 'Only the donor or the requester can dispute this donation.');
    if (why) throw new HttpsError('failed-precondition', why);
    const byDonor = d.donorId === caller.uid;
    const other: string = byDonor ? d.requesterId : d.donorId;
    const now = FieldValue.serverTimestamp();
    const label = DISPUTE_REASON_LABELS[reason];
    tx.create(reportRef, {
      reporterId: caller.uid,
      reportedUserId: other ?? null,
      requestId: d.requestId ?? null,
      donationId,
      reportType: 'donation_dispute',
      title: 'Donation dispute',
      description: details ? `${label}: ${details}` : label,
      disputeReason: reason,
      evidence: `donations/${donationId}`,
      status: 'pending',
      createdAt: now,
    });
    tx.update(snap.ref, {
      status: 'disputed',
      statusBeforeDispute: d.status ?? 'completed',
      disputedAt: now,
      disputedBy: caller.uid,
      disputedByRole: byDonor ? 'donor' : 'requester',
      disputeReason: reason,
      disputeDetails: details,
      disputeReportId: reportRef.id,
    });
    if (typeof other === 'string' && other) {
      notifyInTx(tx, other, {
        title: 'A donation is under review',
        body: `The ${byDonor ? 'donor' : 'requester'} raised a dispute about a donation at ${d.hospitalName || 'the hospital'}. An admin will review it.`,
        type: 'donation_dispute',
        data: { donationId, requestId: String(d.requestId ?? '') },
      });
    }
    return { reportId: reportRef.id, requestId: String(d.requestId ?? '') };
  });
  await notifyAdmins({
    title: 'Donation disputed',
    body: `${caller.user.name || 'A user'} disputed donation ${donationId}: ${DISPUTE_REASON_LABELS[reason]}.`,
    type: 'donation_dispute',
    data: { donationId, reportId: out.reportId, requestId: out.requestId },
  });
  return { reportId: out.reportId };
});

// ------------------------------------------------------ adminResolveDispute
/**
 * Admin closes a donation dispute. outcome `completed` restores the donation;
 * `cancelled` cancels it and reverses its points and totalDonations once
 * (never below 0). lastDonationDate is kept (conservative for donor safety).
 */
export const adminResolveDispute = onCall(opts, async (req) => {
  const caller = await requireAdminCaller(req);
  const p = payload(req.data, ['donationId', 'outcome', 'note']);
  const donationId = reqId(p, 'donationId');
  const outcome = reqEnum(p, 'outcome', DISPUTE_OUTCOMES);
  const note = reqString(p, 'note', 1, 1000);

  return db.runTransaction(async (tx) => {
    const snap = await tx.get(donationRef(donationId));
    if (!snap.exists) throw new HttpsError('not-found', 'Donation not found.');
    const d = snap.data()!;
    if (d.status !== 'disputed') throw new HttpsError('failed-precondition', 'This donation is not under dispute.');
    const donorRef = typeof d.donorId === 'string' && d.donorId ? col.users().doc(d.donorId) : null;
    const reportSnap = typeof d.disputeReportId === 'string' && d.disputeReportId
      ? await tx.get(reportsCol().doc(d.disputeReportId))
      : null;
    const donorSnap = donorRef ? await tx.get(donorRef) : null;

    const now = FieldValue.serverTimestamp();
    let reversed = 0;
    const update: Record<string, unknown> = {
      status: outcome,
      disputeOutcome: outcome,
      disputeResolvedAt: now,
      disputeResolvedBy: caller.uid,
      disputeResolutionNote: note,
    };
    if (outcome === 'cancelled' && d.pointsReversed !== true && donorSnap?.exists) {
      const u = donorSnap.data()!;
      reversed = Number(d.pointsEarned) || 0;
      tx.update(donorSnap.ref, {
        rewardPoints: subFloor0(u.rewardPoints, reversed),
        lifetimePoints: Math.max(0, lifetimeOf(u) - reversed),
        totalDonations: subFloor0(u.totalDonations, 1),
      });
      update.pointsReversed = true;
      update.pointsReversedAt = now;
    }
    tx.update(snap.ref, update);
    if (reportSnap?.exists && !['resolved', 'dismissed'].includes(reportSnap.get('status'))) {
      tx.update(reportSnap.ref, {
        status: 'resolved',
        adminNotes: note,
        adminReviewedBy: caller.uid,
        reviewedAt: now,
        resolvedAt: now,
      });
    }
    auditInTx(tx, caller.uid, {
      action: 'resolve_dispute',
      targetType: 'donation',
      targetId: donationId,
      outcome,
      pointsReversed: reversed,
      reportId: d.disputeReportId ?? null,
      note,
    });
    const msg = outcome === 'completed'
      ? 'An admin reviewed the dispute and kept the donation as completed.'
      : `An admin reviewed the dispute and cancelled the donation.${reversed ? ` ${reversed} points were removed.` : ''}`;
    for (const uid of new Set([d.donorId, d.requesterId])) {
      if (typeof uid === 'string' && uid) {
        notifyInTx(tx, uid, {
          title: 'Donation dispute resolved',
          body: `${msg} ${note}`,
          type: 'donation_dispute',
          data: { donationId, requestId: String(d.requestId ?? '') },
        });
      }
    }
    return { status: outcome, pointsReversed: reversed };
  });
});
