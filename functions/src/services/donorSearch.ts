import { DocumentData } from 'firebase-admin/firestore';
import { col } from '../lib/admin';
import { compatibleDonorGroups } from '../domain/compatibility';
import { isEligible, toDate } from '../domain/eligibility';
import { distanceOrNull, isInPakistan } from '../domain/geo';

export interface DonorCandidate {
  uid: string;
  data: DocumentData;
  distanceKm: number;
}

/**
 * FYP-scale geo search: Firestore filters on bloodGroup (compatible set),
 * isAvailable and shareLocation; everything else (active, donor, eligible,
 * Haversine radius) is filtered in memory. Sorted nearest first.
 */
export async function searchDonors(opts: {
  lat: number;
  lng: number;
  patientGroup: string;
  radiusKm: number;
  exclude?: Set<string>;
  now?: Date;
  max?: number;
}): Promise<DonorCandidate[]> {
  const groups = compatibleDonorGroups(opts.patientGroup);
  if (groups.length === 0) return [];
  const now = opts.now ?? new Date();
  const snap = await col
    .users()
    .where('bloodGroup', 'in', groups)
    .where('isAvailable', '==', true)
    .where('shareLocation', '==', true)
    .limit(2000)
    .get();
  const out: DonorCandidate[] = [];
  for (const d of snap.docs) {
    const u = d.data();
    if (opts.exclude?.has(d.id)) continue;
    if ((u.accountStatus ?? 'active') !== 'active') continue;
    if (u.isDonor === false) continue;
    if (!isEligible(toDate(u.lastDonationDate), now)) continue;
    // Spec 6.4: only donors inside Pakistan are matched.
    if (!isInPakistan(u.approxLat, u.approxLng)) continue;
    const km = distanceOrNull(opts.lat, opts.lng, u.approxLat, u.approxLng);
    if (km === null || km > opts.radiusKm) continue;
    out.push({ uid: d.id, data: u, distanceKm: km });
  }
  out.sort((a, b) => a.distanceKm - b.distanceKm);
  return opts.max ? out.slice(0, opts.max) : out;
}
