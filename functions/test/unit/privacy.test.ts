import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Timestamp } from 'firebase-admin/firestore';
import { buildRequestPreview, approxDistanceKm, areaOf, PREVIEW_KEYS } from '../../src/callables/requestPreview';
import { validateAdminUserChanges, lastActiveMs, countActiveSince } from '../../src/callables/adminPanel';
import { publicProfileOf, samePublicProfile } from '../../src/triggers/publicProfile';
import { confirmedByOther } from '../../src/triggers/privacyMirrors';
import { isChatPhotoPath, userStoragePrefixes } from '../../src/services/accountCleanup';

const NOW = Date.UTC(2026, 0, 10);
const request = {
  requesterId: 'req',
  requesterName: 'Real Name',
  patientName: 'Patient X',
  patientAge: 40,
  patientGender: 'Male',
  bloodGroup: 'A+',
  urgency: 'urgent',
  unitsNeeded: 2,
  unitsFulfilled: 1,
  hospitalName: 'Mayo Hospital',
  hospitalAddress: 'Hospital Rd, Anarkali, Lahore',
  hospitalLat: 31.5204,
  hospitalLng: 74.3587,
  notes: 'Ward 7, bed 3',
  requiredBy: Timestamp.fromMillis(NOW + 86_400_000),
  createdAt: Timestamp.fromMillis(NOW - 3_600_000),
  status: 'partially_fulfilled',
  reviewStatus: 'approved',
  isSos: false,
};
const ctx = {
  id: 'r1',
  donorBloodGroup: 'O-',
  from: { lat: 31.5, lng: 74.3 },
  invited: false,
  commitmentStatus: null,
  isRequester: false,
  nowMs: NOW,
};

test('request preview contains only allow-listed keys and no PII', () => {
  const pv = buildRequestPreview(request, ctx);
  assert.deepEqual(Object.keys(pv).sort(), [...PREVIEW_KEYS].sort());
  const json = JSON.stringify(pv);
  for (const leak of ['Patient X', 'Real Name', 'Ward 7', 'Hospital Rd', '31.5204', '74.3587', 'Male']) {
    assert.equal(json.includes(leak), false, `leaks ${leak}`);
  }
  assert.equal(pv.area, 'Lahore');
  assert.equal(pv.canAccept, true);
  assert.equal(pv.requiredBy, new Date(NOW + 86_400_000).toISOString());
});

test('request preview: canAccept false for requester, incompatible, closed, or already committed', () => {
  assert.equal(buildRequestPreview(request, { ...ctx, isRequester: true }).canAccept, false);
  assert.equal(buildRequestPreview(request, { ...ctx, donorBloodGroup: 'B+' }).canAccept, false);
  assert.equal(buildRequestPreview({ ...request, status: 'fulfilled' }, ctx).canAccept, false);
  assert.equal(buildRequestPreview({ ...request, reviewStatus: 'pending_review' }, ctx).canAccept, false);
  assert.equal(buildRequestPreview(request, { ...ctx, commitmentStatus: 'accepted' }).canAccept, false);
  assert.equal(buildRequestPreview(request, { ...ctx, commitmentStatus: 'withdrawn' }).canAccept, true);
  assert.equal(buildRequestPreview(request, { ...ctx, from: null }).distanceKm, null);
});

test('approxDistanceKm rounds to 0.5 km steps, min 0.5', () => {
  assert.equal(approxDistanceKm(0.01), 0.5);
  assert.equal(approxDistanceKm(3.3), 3.5);
  assert.equal(approxDistanceKm(3.2), 3);
  assert.equal(approxDistanceKm(null), null);
  assert.equal(approxDistanceKm(Number.NaN), null);
});

test('areaOf prefers a city field, else the last address part, never the full address', () => {
  assert.equal(areaOf({ hospitalCity: 'Karachi', hospitalAddress: 'x, Lahore' }), 'Karachi');
  assert.equal(areaOf({ hospitalAddress: 'Jail Road, Lahore' }), 'Lahore');
  assert.equal(areaOf({ hospitalAddress: 'Somewhere 12' }), null);
  assert.equal(areaOf({}), null);
});

test('validateAdminUserChanges allows only profile fields', () => {
  assert.deepEqual(validateAdminUserChanges({ name: ' A ', city: '', isDonor: true }), { name: 'A', city: null, isDonor: true });
  assert.deepEqual(validateAdminUserChanges({ bloodGroup: null }), { bloodGroup: null });
  for (const bad of [{ role: 'admin' }, { rewardPoints: 1 }, { accountStatus: 'active' }, { bloodGroup: 'Z' }, { isAvailable: 'yes' }, { name: '' }, {}, null, []]) {
    assert.equal(typeof validateAdminUserChanges(bad), 'string', JSON.stringify(bad));
  }
});

test('auth activity helpers', () => {
  assert.equal(lastActiveMs('Tue, 01 Dec 2026 00:00:00 GMT', 'Wed, 02 Dec 2026 00:00:00 GMT'), Date.UTC(2026, 11, 2));
  assert.equal(lastActiveMs(undefined, null), null);
  assert.equal(countActiveSince(new Map([['a', 10], ['b', 20], ['c', 30]]), 20), 2);
});

test('public profile projection has no private fields', () => {
  const p = publicProfileOf({ name: 'N', email: 'e@x', approxLat: 1, bloodGroup: 'O+', verificationStatus: 'verified', isDonor: true, accountStatus: 'active' });
  assert.deepEqual(p, { name: 'N', bloodGroup: 'O+', profileImageUrl: null, verified: true, isDonor: true });
  assert.equal(samePublicProfile(p, { ...p }), true);
  assert.equal(samePublicProfile(p, { ...p, name: 'M' }), false);
});

test('donation audit only for confirmations by someone other than the requester', () => {
  assert.equal(confirmedByOther({ confirmedBy: 'adm', requesterId: 'req' }), true);
  assert.equal(confirmedByOther({ confirmedBy: 'req', requesterId: 'req' }), false);
  assert.equal(confirmedByOther({ requesterId: 'req' }), false);
});

test('deletion storage scope', () => {
  assert.deepEqual(userStoragePrefixes('u1'), ['users/u1/', 'verification/u1/']);
  assert.equal(isChatPhotoPath('chat/c1/m.jpg', 'c1'), true);
  assert.equal(isChatPhotoPath('chat/c2/m.jpg', 'c1'), false);
  assert.equal(isChatPhotoPath('chat/c1/../x', 'c1'), false);
  assert.equal(isChatPhotoPath(5, 'c1'), false);
});
