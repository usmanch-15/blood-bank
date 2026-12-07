import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import {
  requireActiveCaller,
  payload,
  reqId,
  reqBloodGroup,
  reqEnum,
  reqString,
  optString,
  optInt,
  reqInt,
  bad,
} from '../lib/guard';
import { checkRateLimit, normalizePhone } from '../domain/workflow';
import { URGENCIES } from '../domain/ranking';
import { isInPakistan, OUTSIDE_PAKISTAN } from '../domain/geo';

const opts = { region: REGION };

/** Spec 7: blood requests are limited to 20 per hour per user. */
export const REQUEST_MAX_PER_HOUR = 20;
const HOUR_MS = 3_600_000;

/** Same review routing as the old create rule: critical/urgent need an admin. */
export function initialReviewStatus(urgency: string): 'pending_review' | 'not_required' {
  return urgency === 'critical' || urgency === 'urgent' ? 'pending_review' : 'not_required';
}

/** requiredBy as epoch millis (number) or ISO-8601 string. Must be in the future. */
export function parseRequiredBy(v: unknown, nowMs: number): number | null {
  let ms: number;
  if (typeof v === 'number' && Number.isFinite(v)) ms = v;
  else if (typeof v === 'string' && v.length <= 40) ms = Date.parse(v);
  else return null;
  if (!Number.isFinite(ms) || ms <= nowMs) return null;
  return ms;
}

/**
 * createBloodRequest — the only way to create a normal (non-SOS) request.
 * Validation mirrors the former firestore.rules create rule; adds the
 * 20/hour/user rate limit. Idempotent on the client-generated requestId: a
 * retry for a request the caller already owns returns success without
 * counting against the limit again.
 */
export const createBloodRequest = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, [
    'requestId',
    'requesterName',
    'patientName',
    'patientAge',
    'patientGender',
    'bloodGroup',
    'urgency',
    'unitsNeeded',
    'hospitalName',
    'hospitalAddress',
    'hospitalLat',
    'hospitalLng',
    'notes',
    'requiredBy',
    'contactPhone',
  ]);
  const requestId = reqId(p, 'requestId');
  const requesterName = optString(p, 'requesterName', 100, String(caller.user.name ?? '').slice(0, 100));
  const patientName = reqString(p, 'patientName', 1, 100);
  const patientAge = optInt(p, 'patientAge', 0, 130, 0);
  const patientGender = p.patientGender == null ? null : reqString(p, 'patientGender', 0, 20);
  const bloodGroup = reqBloodGroup(p, 'bloodGroup');
  const urgency = reqEnum(p, 'urgency', URGENCIES);
  const unitsNeeded = reqInt(p, 'unitsNeeded', 1, 10);
  const hospitalName = reqString(p, 'hospitalName', 1, 200);
  const hospitalAddress = optString(p, 'hospitalAddress', 500);
  const notes = optString(p, 'notes', 1000);
  const hasLat = p.hospitalLat != null;
  const hasLng = p.hospitalLng != null;
  if (hasLat !== hasLng) throw bad('hospitalLat and hospitalLng must be given together.');
  let location: { hospitalLat: number; hospitalLng: number } | null = null;
  if (hasLat) {
    const lat = p.hospitalLat;
    const lng = p.hospitalLng;
    if (typeof lat !== 'number' || !Number.isFinite(lat) || lat < -90 || lat > 90) {
      throw bad('hospitalLat must be a number between -90 and 90.');
    }
    if (typeof lng !== 'number' || !Number.isFinite(lng) || lng < -180 || lng > 180) {
      throw bad('hospitalLng must be a number between -180 and 180.');
    }
    if (!isInPakistan(lat, lng)) throw bad(OUTSIDE_PAKISTAN);
    location = { hospitalLat: lat, hospitalLng: lng };
  }
  const nowMs = Date.now();
  const requiredByMs = parseRequiredBy(p.requiredBy, nowMs);
  if (requiredByMs === null) throw bad('The required-by date must be in the future.');
  let contactPhone: string | null = null;
  if (p.contactPhone != null && p.contactPhone !== '') {
    contactPhone = normalizePhone(p.contactPhone);
    if (!contactPhone) throw bad('contactPhone must be 03XXXXXXXXX or +923XXXXXXXXX.');
  }

  const created = await db.runTransaction(async (tx) => {
    const ref = col.request(requestId);
    const rlRef = col.rateLimit(caller.uid, 'blood_request');
    const [existing, rl] = await Promise.all([tx.get(ref), tx.get(rlRef)]);
    if (existing.exists) {
      // Retry after a lost response: success, not counted again.
      if (existing.get('requesterId') === caller.uid) return false;
      throw new HttpsError('already-exists', 'This request id is already in use. Please reopen the form.');
    }
    const { allowed, kept } = checkRateLimit(rl.get('timestamps') ?? [], Date.now(), REQUEST_MAX_PER_HOUR, HOUR_MS);
    if (!allowed) {
      throw new HttpsError(
        'resource-exhausted',
        `You can create at most ${REQUEST_MAX_PER_HOUR} blood requests per hour. Please try again later.`,
      );
    }
    const now = FieldValue.serverTimestamp();
    tx.set(rlRef, { uid: caller.uid, action: 'blood_request', timestamps: kept, updatedAt: now });
    tx.create(ref, {
      requesterId: caller.uid,
      requesterName,
      patientName,
      patientAge,
      patientGender,
      bloodGroup,
      urgency,
      unitsNeeded,
      unitsFulfilled: 0,
      hospitalName,
      hospitalAddress,
      ...(location ?? {}),
      notes,
      requiredBy: Timestamp.fromMillis(requiredByMs),
      status: 'pending',
      reviewStatus: initialReviewStatus(urgency),
      isSos: false,
      createdAt: now,
      updatedAt: now,
    });
    if (contactPhone) tx.create(col.details(requestId), { requesterId: caller.uid, contactPhone });
    return true;
  });
  return { requestId, created };
});
