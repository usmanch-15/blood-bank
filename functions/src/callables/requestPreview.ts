/**
 * getRequestPreview — the redacted view of a blood request a donor sees
 * BEFORE accepting (spec 5.1 step 5; DATA_CONTRACT "v5 — Privacy hardening").
 *
 * blood_requests/{id} is readable only by the requester, admins and donors
 * with a commitment or invite on it. Everyone else (signed in, active) gets
 * this preview for an open, visible request: blood group, urgency, units,
 * hospital name + city/area, approximate distance, required-by. Never the
 * patient's name/age/gender, notes, requester name, exact hospital
 * coordinates or address.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { DocumentData, Timestamp } from 'firebase-admin/firestore';
import { col, REGION } from '../lib/admin';
import { requireActiveCaller, payload, reqId, reqNumber } from '../lib/guard';
import { isDiscoverable, isActiveCommitment } from '../domain/workflow';
import { isCompatible } from '../domain/compatibility';
import { distanceOrNull, roundCoordinate } from '../domain/geo';

const opts = { region: REGION };

/** Keys a preview may contain. Anything else is a leak (unit-tested). */
export const PREVIEW_KEYS = [
  'id',
  'bloodGroup',
  'urgency',
  'unitsNeeded',
  'unitsFulfilled',
  'hospitalName',
  'area',
  'distanceKm',
  'requiredBy',
  'createdAt',
  'status',
  'isSos',
  'compatible',
  'invited',
  'myCommitmentStatus',
  'canAccept',
] as const;

/** Distance rounded to 0.5 km steps (min 0.5) so it cannot pinpoint the hospital. */
export function approxDistanceKm(km: number | null): number | null {
  if (km === null || !Number.isFinite(km)) return null;
  return Math.max(0.5, Math.round(km * 2) / 2);
}

/**
 * City / area for the preview: an explicit hospitalCity/city field if the
 * request has one, otherwise the last comma-separated part of the address
 * (e.g. "Jail Road, Lahore" → "Lahore"). Never the full address.
 */
export function areaOf(r: DocumentData): string | null {
  for (const k of ['hospitalCity', 'city', 'hospitalArea']) {
    const v = r[k];
    if (typeof v === 'string' && v.trim()) return v.trim().slice(0, 100);
  }
  const addr = r.hospitalAddress;
  if (typeof addr !== 'string') return null;
  const parts = addr.split(',').map((s) => s.trim()).filter(Boolean);
  if (parts.length < 2) return null;
  return parts[parts.length - 1].slice(0, 100);
}

const iso = (v: unknown): string | null => (v instanceof Timestamp ? v.toDate().toISOString() : null);

export interface PreviewContext {
  id: string;
  donorBloodGroup: unknown;
  from: { lat: number; lng: number } | null;
  invited: boolean;
  commitmentStatus: string | null;
  isRequester: boolean;
  nowMs: number;
}

/** Pure redaction: builds the preview from a request doc. */
export function buildRequestPreview(r: DocumentData, c: PreviewContext): Record<string, unknown> {
  const km = c.from ? distanceOrNull(c.from.lat, c.from.lng, r.hospitalLat, r.hospitalLng) : null;
  const discoverable = isDiscoverable(
    { status: r.status, reviewStatus: r.reviewStatus, requiredBy: r.requiredBy instanceof Timestamp ? r.requiredBy.toDate() : null },
    new Date(c.nowMs),
  );
  const compatible = isCompatible(c.donorBloodGroup, r.bloodGroup);
  return {
    id: c.id,
    bloodGroup: typeof r.bloodGroup === 'string' ? r.bloodGroup : null,
    urgency: typeof r.urgency === 'string' ? r.urgency : 'normal',
    unitsNeeded: Number(r.unitsNeeded) || 1,
    unitsFulfilled: Number(r.unitsFulfilled) || 0,
    hospitalName: typeof r.hospitalName === 'string' ? r.hospitalName : '',
    area: areaOf(r),
    distanceKm: approxDistanceKm(km),
    requiredBy: iso(r.requiredBy),
    createdAt: iso(r.createdAt),
    status: typeof r.status === 'string' ? r.status : 'pending',
    isSos: r.isSos === true,
    compatible,
    invited: c.invited,
    myCommitmentStatus: c.commitmentStatus,
    canAccept:
      discoverable && compatible && !c.isRequester && !(c.commitmentStatus !== null && isActiveCommitment(c.commitmentStatus)),
  };
}

export const getRequestPreview = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'lat', 'lng']);
  const requestId = reqId(p, 'requestId');
  let from: { lat: number; lng: number } | null = null;
  if (p.lat != null || p.lng != null) {
    // Rounded first: the server never needs the donor's exact position.
    from = { lat: roundCoordinate(reqNumber(p, 'lat', -90, 90)), lng: roundCoordinate(reqNumber(p, 'lng', -180, 180)) };
  } else if (typeof caller.user.approxLat === 'number' && typeof caller.user.approxLng === 'number') {
    from = { lat: caller.user.approxLat, lng: caller.user.approxLng };
  }
  const [snap, commitment, invite] = await Promise.all([
    col.request(requestId).get(),
    col.commitment(requestId, caller.uid).get(),
    col.invite(requestId, caller.uid).get(),
  ]);
  if (!snap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
  const r = snap.data()!;
  const isRequester = r.requesterId === caller.uid;
  const related = isRequester || caller.isAdmin || commitment.exists || invite.exists;
  const nowMs = Date.now();
  const discoverable = isDiscoverable(
    { status: r.status, reviewStatus: r.reviewStatus, requiredBy: r.requiredBy instanceof Timestamp ? r.requiredBy.toDate() : null },
    new Date(nowMs),
  );
  // Requests under admin review / rejected / closed are not shown to strangers.
  if (!related && !discoverable) throw new HttpsError('not-found', 'This request is no longer available.');
  return buildRequestPreview(r, {
    id: requestId,
    donorBloodGroup: caller.user.bloodGroup,
    from,
    invited: invite.exists,
    commitmentStatus: commitment.exists ? (commitment.get('status') ?? null) : null,
    isRequester,
    nowMs,
  });
});
