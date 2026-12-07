/**
 * v5 privacy hardening helpers (DATA_CONTRACT "v5 — Privacy hardening").
 *
 * - onCommitmentWrittenSosMirror: alerted SOS donors cannot read the request
 *   or its commitments (B8), so the SOS doc carries server-written counts
 *   (responderCount, completedCount, unitsFulfilled, requestStatus) for the
 *   SOS status screen (REAUDIT B9).
 * - onDonationCreatedAudit: a donation confirmed by an admin (not the
 *   requester) gets an audit_logs entry (REAUDIT S6).
 */
import { onDocumentCreated, onDocumentWritten } from 'firebase-functions/v2/firestore';
import { FieldValue } from 'firebase-admin/firestore';
import { col, REGION } from '../lib/admin';
import { isActiveCommitment } from '../domain/workflow';

export const onCommitmentWrittenSosMirror = onDocumentWritten(
  { region: REGION, document: 'blood_requests/{requestId}/commitments/{donorId}' },
  async (event) => {
    const requestId = event.params.requestId;
    const sosRef = col.sos(requestId);
    const [sos, reqSnap] = await Promise.all([sosRef.get(), col.request(requestId).get()]);
    if (!sos.exists || !reqSnap.exists) return;
    const all = await col.commitments(requestId).select('status').get();
    const statuses = all.docs.map((d) => d.get('status'));
    await sosRef.update({
      responderCount: statuses.filter((s) => isActiveCommitment(s)).length,
      completedCount: statuses.filter((s) => s === 'completed').length,
      unitsFulfilled: Number(reqSnap.get('unitsFulfilled')) || 0,
      requestStatus: reqSnap.get('status') ?? null,
      countsUpdatedAt: FieldValue.serverTimestamp(),
    });
  },
);

/** True when a donation was confirmed by someone other than the requester. */
export function confirmedByOther(d: { confirmedBy?: unknown; requesterId?: unknown }): boolean {
  return typeof d.confirmedBy === 'string' && d.confirmedBy !== '' && d.confirmedBy !== d.requesterId;
}

export const onDonationCreatedAudit = onDocumentCreated(
  { region: REGION, document: 'donations/{donationId}' },
  async (event) => {
    const d = event.data?.data();
    if (!d || !confirmedByOther(d)) return;
    const actor = await col.users().doc(d.confirmedBy).get();
    if (actor.get('role') !== 'admin') return;
    // Fixed id: a retried trigger does not log twice.
    const ref = col.auditLogs().doc(`confirm_donation_${event.params.donationId}`);
    try {
      await ref.create({
        action: 'admin_confirm_donation',
        actorId: d.confirmedBy,
        targetType: 'donation',
        targetId: event.params.donationId,
        requestId: d.requestId ?? null,
        donorId: d.donorId ?? null,
        requesterId: d.requesterId ?? null,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if ((e as { code?: number }).code !== 6) throw e; // 6 = ALREADY_EXISTS
    }
  },
);
