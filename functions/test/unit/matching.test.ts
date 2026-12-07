import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Timestamp } from 'firebase-admin/firestore';
import { clampRadiusKm, isInPakistan, MAX_RADIUS_KM, MIN_RADIUS_KM } from '../../src/domain/geo';
import { requestBlocker, statusAfterOwnerClose } from '../../src/domain/workflow';
import { DISCOVER_KEYS, redactDiscovered } from '../../src/callables/donor';
import { emailToSync } from '../../src/callables/profile';
import { isReplaceableDonation } from '../../src/services/matching';

test('radius bounds are 5–1000 km and clamp', () => {
  assert.equal(MIN_RADIUS_KM, 5);
  assert.equal(MAX_RADIUS_KM, 1000);
  assert.equal(clampRadiusKm(1), 5);
  assert.equal(clampRadiusKm(25), 25);
  assert.equal(clampRadiusKm(5000), 1000);
  assert.equal(clampRadiusKm(Number.NaN), 5);
});

test('Pakistan bounding box', () => {
  assert.ok(isInPakistan(31.52, 74.35)); // Lahore
  assert.ok(isInPakistan(24.86, 67.0)); // Karachi
  assert.ok(isInPakistan(35.92, 74.31)); // Gilgit
  assert.ok(!isInPakistan(28.61, 77.95)); // just east (Delhi side)
  assert.ok(!isInPakistan(40.0, 50.0));
  assert.ok(!isInPakistan(10.0, 20.0));
  assert.ok(!isInPakistan(23.4, 67.0)); // south of box
  assert.ok(!isInPakistan(null, 74));
  assert.ok(!isInPakistan(Number.NaN, 74));
});

test('discoverRequests redaction exposes no patient or requester details', () => {
  const r = {
    requesterId: 'u1',
    requesterName: 'Ayesha Khan',
    patientName: 'Ali',
    patientAge: 40,
    patientGender: 'Male',
    notes: 'Room 12, call brother',
    hospitalAddress: 'Jail Road, Lahore',
    hospitalName: 'Services Hospital',
    hospitalLat: 31.54321,
    hospitalLng: 74.33219,
    bloodGroup: 'B+',
    urgency: 'urgent',
    unitsNeeded: 3,
    unitsFulfilled: 1,
    contactPhone: '+923001234567',
    requiredBy: Timestamp.fromMillis(Date.UTC(2030, 0, 1)),
    createdAt: Timestamp.fromMillis(Date.UTC(2029, 11, 1)),
    status: 'partially_fulfilled',
    reviewStatus: 'approved',
    isSos: false,
  };
  const out = redactDiscovered('r1', r, 3.26);
  for (const k of Object.keys(out)) assert.ok((DISCOVER_KEYS as readonly string[]).includes(k), `unexpected key ${k}`);
  const text = JSON.stringify(out);
  for (const secret of ['Ayesha', 'Ali', 'Male', 'Room 12', 'Jail Road', '+92300', 'u1']) {
    assert.ok(!text.includes(secret), `leaked ${secret}`);
  }
  assert.equal(out.hospitalCity, 'Lahore');
  assert.equal(out.hospitalLat, 31.54);
  assert.equal(out.hospitalLng, 74.33);
  assert.equal(out.unitsRemaining, 2);
  assert.equal(out.distanceKm, 3.5);
  assert.equal(out.requiredBy, '2030-01-01T00:00:00.000Z');
  const noLoc = redactDiscovered('r2', { ...r, hospitalLat: undefined, hospitalLng: undefined }, null);
  assert.equal(noLoc.distanceKm, null);
  assert.ok(!('hospitalLat' in noLoc));
});

test('requestBlocker: closed, expired, under review', () => {
  const now = new Date('2030-01-01T00:00:00Z');
  const future = new Date('2030-01-02T00:00:00Z');
  const past = new Date('2029-12-31T00:00:00Z');
  assert.equal(requestBlocker({ status: 'pending', reviewStatus: 'not_required', requiredBy: future }, now), null);
  assert.equal(requestBlocker({ status: 'accepted', reviewStatus: 'approved', requiredBy: future }, now), null);
  assert.match(requestBlocker({ status: 'fulfilled', reviewStatus: 'approved', requiredBy: future }, now)!, /no longer open/);
  assert.match(requestBlocker({ status: 'cancelled', requiredBy: future }, now)!, /no longer open/);
  assert.match(requestBlocker({ status: 'pending', reviewStatus: 'approved', requiredBy: past }, now)!, /expired/);
  for (const rs of ['pending_review', 'rejected', 'flagged', 'clarification']) {
    assert.match(requestBlocker({ status: 'pending', reviewStatus: rs, requiredBy: future }, now)!, /reviewed/);
  }
});

test('owner close: fulfilled with ≥1 unit, else cancelled', () => {
  assert.equal(statusAfterOwnerClose(0), 'cancelled');
  assert.equal(statusAfterOwnerClose(1), 'fulfilled');
  assert.equal(statusAfterOwnerClose(3), 'fulfilled');
});

test('donation records: only accepted / cancelled may be replaced by a re-accept', () => {
  assert.ok(isReplaceableDonation('accepted'));
  assert.ok(isReplaceableDonation('cancelled'));
  assert.ok(!isReplaceableDonation('completed'));
  assert.ok(!isReplaceableDonation('disputed'));
});

test('emailToSync', () => {
  assert.equal(emailToSync('new@x.dev', 'old@x.dev'), 'new@x.dev');
  assert.equal(emailToSync('same@x.dev', 'same@x.dev'), null);
  assert.equal(emailToSync(' new@x.dev ', 'old@x.dev'), 'new@x.dev');
  assert.equal(emailToSync(undefined, 'old@x.dev'), null);
  assert.equal(emailToSync('', 'old@x.dev'), null);
});
