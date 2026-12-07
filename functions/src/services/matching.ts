import { DocumentData, FieldValue, Transaction } from 'firebase-admin/firestore';
import { col } from '../lib/admin';

/**
 * Spec 6.4 matching exclusions for one request: donors who declined it
 * (declines/{uid}) and donors the requester marked "not ready" or released
 * (notReadyDonors/{uid}). Used by findDonors, the new-request / approval
 * broadcast and SOS widening.
 */
export async function excludedDonorIds(requestId: string): Promise<Set<string>> {
  const [declines, notReady] = await Promise.all([
    col.request(requestId).collection('declines').select().get(),
    col.request(requestId).collection('notReadyDonors').select().get(),
  ]);
  const out = new Set<string>();
  declines.docs.forEach((d) => out.add(d.id));
  notReady.docs.forEach((d) => out.add(d.id));
  return out;
}

/**
 * Spec 6.5 donation record states. `donations/{requestId}_{donorId}` is
 * created as `accepted` (0 points) when the donor accepts, becomes
 * `completed` (points awarded once) on confirmDonation, and `cancelled` when
 * the commitment is withdrawn / released / expired (onCommitmentEndedDonation).
 * Only `completed` counts for history totals, rewards and certificates.
 */
export function writeAcceptedDonation(
  tx: Transaction,
  requestId: string,
  donorId: string,
  donor: DocumentData,
  r: DocumentData,
): void {
  const now = FieldValue.serverTimestamp();
  tx.set(col.donation(requestId, donorId), {
    donorId,
    donorName: donor.name ?? '',
    requesterId: r.requesterId,
    requestId,
    bloodGroup: donor.bloodGroup ?? '',
    hospitalName: r.hospitalName ?? '',
    // Acceptance time until confirmed; confirmDonation sets the donation time.
    donationDate: now,
    pointsEarned: 0,
    status: 'accepted',
    acceptedAt: now,
    createdAt: now,
    updatedAt: now,
  });
}

/** True for donation states a re-accept may overwrite with a fresh `accepted`. */
export function isReplaceableDonation(status: unknown): boolean {
  return status === 'accepted' || status === 'cancelled';
}
