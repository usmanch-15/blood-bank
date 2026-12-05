import { FieldValue } from 'firebase-admin/firestore';
import { col, db } from '../lib/admin';
import { notifyInTx, Message } from '../lib/notify';
import { ACTIVE_COMMITMENT_STATUSES, isActiveCommitment } from '../domain/workflow';

/**
 * Releases every active commitment on a request (request cancelled, expired,
 * rejected by an admin, SOS resolved). Each donor's active-commitment marker
 * is cleared and the donor is notified. Idempotent: already-released
 * commitments are skipped.
 */
export async function releaseActiveCommitments(
  requestId: string,
  message: (donorId: string) => Message,
): Promise<number> {
  const snap = await col.commitments(requestId).where('status', 'in', [...ACTIVE_COMMITMENT_STATUSES]).get();
  let released = 0;
  for (const c of snap.docs) {
    const donorId = c.id;
    const done = await db.runTransaction(async (tx) => {
      const cRef = col.commitment(requestId, donorId);
      const uRef = col.users().doc(donorId);
      const [cSnap, uSnap] = await Promise.all([tx.get(cRef), tx.get(uRef)]);
      if (!cSnap.exists || !isActiveCommitment(cSnap.get('status'))) return false;
      const now = FieldValue.serverTimestamp();
      tx.update(cRef, { status: 'released', releasedAt: now, updatedAt: now });
      if (uSnap.exists && uSnap.get('activeCommitmentRequestId') === requestId) {
        tx.update(uRef, { activeCommitmentRequestId: null });
      }
      notifyInTx(tx, donorId, message(donorId), uSnap.get('notificationPrefs'));
      return true;
    });
    if (done) released++;
  }
  return released;
}

export async function logEvent(requestId: string, type: string, actorId: string, extra: Record<string, unknown> = {}) {
  await col.events(requestId).add({ type, actorId, ...extra, createdAt: FieldValue.serverTimestamp() });
}
