import { FieldValue } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { col } from '../lib/admin';
import { notifyUsers } from '../lib/notify';
import { searchDonors } from './donorSearch';

/** Cap so the sosRequests doc never grows unbounded. */
export const MAX_NOTIFIED = 500;

/**
 * Notifies compatible, eligible, available donors within [radiusKm] of an
 * active SOS who were not alerted before, and records the new radius step.
 */
export async function alertSosDonors(sosId: string, radiusKm: number): Promise<number> {
  const snap = await col.sos(sosId).get();
  if (!snap.exists || snap.get('status') !== 'active') return 0;
  const s = snap.data()!;
  const already: string[] = Array.isArray(s.notifiedDonorIds) ? s.notifiedDonorIds : [];
  const room = Math.max(0, MAX_NOTIFIED - already.length);
  const donors = room
    ? await searchDonors({
        lat: s.lat,
        lng: s.lng,
        patientGroup: s.bloodGroup,
        radiusKm,
        exclude: new Set([s.requesterId, ...already]),
        max: room,
      })
    : [];
  const sent = await notifyUsers(
    donors.map((d) => ({ uid: d.uid, data: d.data })),
    {
      title: `SOS: ${s.bloodGroup} blood needed urgently`,
      body: `Emergency at ${s.hospitalName ?? 'a hospital'} about ${Math.round(radiusKm)} km from you. Can you help?`,
      type: 'sos_alert',
      data: { sosId, requestId: s.requestId },
    },
  );
  // Donors who muted SOS alerts are still recorded so they are not re-queried.
  const ids = donors.map((d) => d.uid);
  await col.sos(sosId).update({
    radiusStepKm: radiusKm,
    lastWidenedAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp(),
    ...(ids.length ? { notifiedDonorIds: FieldValue.arrayUnion(...ids) } : {}),
  });
  logger.info('sos alert step', { sosId, radiusKm, found: ids.length, sent: sent.length });
  return sent.length;
}
