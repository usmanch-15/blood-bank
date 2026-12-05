import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  BLOOD_GROUPS,
  canDonateTo,
  compatibleDonorGroups,
  isCompatible,
  normalizeBloodGroup,
} from '../../src/domain/compatibility';
import {
  becameEligibleToday,
  daysUntilEligible,
  isEligible,
  nextEligibleDate,
  toDate,
} from '../../src/domain/eligibility';
import { haversineKm, roundCoordinate, distanceOrNull, isValidLatLng } from '../../src/domain/geo';
import { parseUrgency, rank, round2, score, urgencyWeight } from '../../src/domain/ranking';
import { decodeCursor, encodeCursor, paginate } from '../../src/domain/cursor';
import {
  checkRateLimit,
  isDiscoverable,
  isMuted,
  nextCommitmentStatus,
  nextSosRadius,
  normalizePhone,
  statusAfterConfirm,
  statusAfterRelease,
} from '../../src/domain/workflow';

test('compatibility table matches DATA_CONTRACT exactly', () => {
  const expected: Record<string, string[]> = {
    'A+': ['A+', 'A-', 'O+', 'O-'],
    'A-': ['A-', 'O-'],
    'B+': ['B+', 'B-', 'O+', 'O-'],
    'B-': ['B-', 'O-'],
    'AB+': [...BLOOD_GROUPS],
    'AB-': ['A-', 'B-', 'AB-', 'O-'],
    'O+': ['O+', 'O-'],
    'O-': ['O-'],
  };
  for (const p of BLOOD_GROUPS) {
    assert.deepEqual([...compatibleDonorGroups(p)].sort(), [...expected[p]].sort(), p);
    for (const d of BLOOD_GROUPS) assert.equal(isCompatible(d, p), expected[p].includes(d), `${d}->${p}`);
  }
  assert.deepEqual(canDonateTo('O-'), [...BLOOD_GROUPS]);
  assert.deepEqual(canDonateTo('AB+'), ['AB+']);
  assert.deepEqual(canDonateTo('A-'), ['A+', 'A-', 'AB+', 'AB-']);
});

test('blood group normalisation (Dart parity)', () => {
  assert.equal(normalizeBloodGroup(' ab+ '), 'AB+');
  assert.equal(normalizeBloodGroup('O pos'), 'O+');
  assert.equal(normalizeBloodGroup('A negative'), 'A-');
  assert.equal(normalizeBloodGroup('B−'), 'B-');
  assert.equal(normalizeBloodGroup('O+ve'), 'O+');
  assert.equal(normalizeBloodGroup('Z'), null);
  assert.equal(normalizeBloodGroup(null), null);
  assert.equal(isCompatible('Z', 'A+'), false);
  assert.deepEqual(compatibleDonorGroups('??'), []);
});

test('90-day rule on UTC calendar days', () => {
  const last = new Date('2026-01-01T23:30:00Z');
  assert.equal(isEligible(null), true);
  assert.equal(isEligible(last, new Date('2026-03-31T23:59:59Z')), false); // day 89
  assert.equal(isEligible(last, new Date('2026-04-01T00:00:00Z')), true); // day 90
  assert.equal(nextEligibleDate(last)!.toISOString(), '2026-04-01T00:00:00.000Z');
  assert.equal(daysUntilEligible(last, new Date('2026-03-30T12:00:00Z')), 2);
  assert.equal(daysUntilEligible(last, new Date('2026-05-01T12:00:00Z')), 0);
  assert.equal(becameEligibleToday(last, new Date('2026-04-01T08:00:00Z')), true);
  assert.equal(becameEligibleToday(last, new Date('2026-04-02T08:00:00Z')), false);
  // Pakistan local time (UTC+5) late evening is still the earlier UTC day.
  assert.equal(isEligible(new Date('2026-01-01T20:00:00Z'), new Date('2026-04-01T00:00:00Z')), true);
  // donated today -> not eligible
  assert.equal(isEligible(new Date(), new Date()), false);
});

test('toDate tolerance', () => {
  assert.equal(toDate(null), null);
  assert.equal(toDate('garbage'), null);
  assert.equal(toDate(0)!.getTime(), 0);
  assert.equal(toDate({ toDate: () => new Date(5) })!.getTime(), 5);
  assert.equal(toDate('2026-01-01T00:00:00Z')!.getTime(), Date.UTC(2026, 0, 1));
});

test('haversine and rounding', () => {
  // Lahore -> Islamabad ≈ 266-270 km
  const km = haversineKm(31.5204, 74.3587, 33.6844, 73.0479);
  assert.ok(km > 260 && km < 275, String(km));
  assert.equal(haversineKm(10, 10, 10, 10), 0);
  // 1 degree of latitude ≈ 111.2 km
  assert.ok(Math.abs(haversineKm(0, 0, 1, 0) - 111.195) < 0.01);
  assert.equal(roundCoordinate(31.5249), 31.52);
  assert.equal(roundCoordinate(31.525), 31.53);
  assert.equal(roundCoordinate(-74.355), -74.36); // half away from zero like Dart
  assert.equal(distanceOrNull(null, 1, 2, 3), null);
  assert.equal(isValidLatLng(91, 0), false);
  assert.equal(isValidLatLng(0, -181), false);
  assert.equal(round2(1.005 + 0.0001), 1.01);
});

test('ranking: urgencyWeight×100 − distanceKm', () => {
  assert.deepEqual(['critical', 'urgent', 'normal', 'low'].map((u) => urgencyWeight(parseUrgency(u))), [4, 3, 2, 1]);
  assert.equal(parseUrgency('emergency'), 'critical');
  assert.equal(parseUrgency('high'), 'urgent');
  assert.equal(parseUrgency(undefined), 'normal');
  assert.equal(score('critical', 12.5), 387.5);
  const items = [
    { id: 'a', u: 'normal' as const, d: 1 },
    { id: 'b', u: 'critical' as const, d: 150 },
    { id: 'c', u: 'urgent' as const, d: 10 },
    { id: 'd', u: 'urgent' as const, d: 10 },
    { id: 'e', u: 'critical' as const, d: 250 }, // 400-250 = 150 < normal@1 (199)
  ];
  const ids = rank(items, (x) => x.u, (x) => x.d).map((x) => x.id);
  assert.deepEqual(ids, ['c', 'd', 'b', 'a', 'e']);
});

test('cursor pagination', () => {
  const c = encodeCursor(40);
  assert.equal(decodeCursor(c), 40);
  assert.equal(decodeCursor('nope'), null);
  const items = Array.from({ length: 45 }, (_, i) => i);
  const p1 = paginate(items, 0, 20);
  assert.deepEqual(p1.page, items.slice(0, 20));
  const p3 = paginate(items, decodeCursor(paginate(items, decodeCursor(p1.nextCursor!)!, 20).nextCursor!)!, 20);
  assert.deepEqual(p3.page, [40, 41, 42, 43, 44]);
  assert.equal(p3.nextCursor, null);
  assert.equal(paginate([], 0, 20).nextCursor, null);
});

test('commitment state machine', () => {
  assert.equal(nextCommitmentStatus('accepted', 'agree'), 'agreed');
  assert.equal(nextCommitmentStatus('agreed', 'ready'), 'awaiting_confirmation');
  assert.equal(nextCommitmentStatus('accepted', 'ready'), null);
  assert.equal(nextCommitmentStatus('agreed', 'agree'), null);
  for (const s of ['accepted', 'agreed', 'awaiting_confirmation']) assert.equal(nextCommitmentStatus(s, 'withdraw'), 'withdrawn');
  for (const s of ['completed', 'released', 'withdrawn', 'declined']) assert.equal(nextCommitmentStatus(s, 'withdraw'), null);
});

test('request status transitions', () => {
  assert.equal(statusAfterConfirm(2, 1), 'partially_fulfilled');
  assert.equal(statusAfterConfirm(2, 2), 'fulfilled');
  assert.equal(statusAfterRelease('accepted', 0, 0), 'pending');
  assert.equal(statusAfterRelease('accepted', 1, 0), 'accepted');
  assert.equal(statusAfterRelease('partially_fulfilled', 0, 1), 'partially_fulfilled');
  assert.equal(statusAfterRelease('fulfilled', 0, 2), 'fulfilled');
  const now = new Date('2026-06-01T00:00:00Z');
  assert.equal(isDiscoverable({ status: 'pending', reviewStatus: undefined, requiredBy: new Date('2026-06-02') }, now), true);
  assert.equal(isDiscoverable({ status: 'pending', reviewStatus: 'pending_review', requiredBy: null }, now), false);
  assert.equal(isDiscoverable({ status: 'fulfilled', reviewStatus: 'approved', requiredBy: null }, now), false);
  assert.equal(isDiscoverable({ status: 'accepted', reviewStatus: 'approved', requiredBy: new Date('2026-05-31') }, now), false);
});

test('SOS rate limit 3/hour sliding window', () => {
  const H = 3_600_000;
  let ts: number[] = [];
  for (let i = 0; i < 3; i++) {
    const r = checkRateLimit(ts, 1000 + i, 3, H);
    assert.equal(r.allowed, true);
    ts = r.kept;
  }
  assert.equal(checkRateLimit(ts, 2000, 3, H).allowed, false);
  assert.equal(checkRateLimit(ts, 1000 + H, 3, H).allowed, true); // first one aged out
});

test('SOS radius steps 5 → 10 → 25 → 50', () => {
  assert.equal(nextSosRadius(5), 10);
  assert.equal(nextSosRadius(10), 25);
  assert.equal(nextSosRadius(25), 50);
  assert.equal(nextSosRadius(50), null);
});

test('notification prefs (default on)', () => {
  assert.equal(isMuted(undefined, 'sos_alert'), false);
  assert.equal(isMuted({ sos: false }, 'sos_alert'), true);
  assert.equal(isMuted({ sos: false }, 'donor_accepted'), false);
  assert.equal(isMuted({ announcements: false }, 'admin_broadcast'), true);
  assert.equal(isMuted({ rewards: false }, 'eligible_again'), true);
  assert.equal(isMuted({ bloodRequests: false }, 'new_request'), true);
});

test('phone normalisation (validators.dart parity)', () => {
  assert.equal(normalizePhone('03001234567'), '+923001234567');
  assert.equal(normalizePhone('+92 300 123-4567'), '+923001234567');
  assert.equal(normalizePhone('0300123456'), null);
  assert.equal(normalizePhone('923001234567'), null);
  assert.equal(normalizePhone(123), null);
});
