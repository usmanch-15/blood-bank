/**
 * Travel status + live location housekeeping (DATA_CONTRACT v4) against
 * Auth + Firestore + Functions emulators. Run from functions/: `npm run test:integration`.
 * Donor position writes are simulated with the Admin SDK (rules are covered by
 * firebase_tests/location.rules.test.mjs); callables and triggers run for real.
 */
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getFirestore, Timestamp, Firestore, FieldValue } from 'firebase-admin/firestore';

const PROJECT = 'demo-bloodconnect';
const FN_HOST = process.env.FUNCTIONS_EMULATOR_HOST_TEST ?? '127.0.0.1:5001';
const AUTH_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099';
const REGION = 'asia-south1';

let db: Firestore;
const run = Math.random().toString(36).slice(2, 8);

before(() => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run inside firebase emulators:exec');
  if (getApps().length === 0) initializeApp({ projectId: PROJECT });
  db = getFirestore();
});

interface TestUser {
  uid: string;
  token: string;
}

async function makeUser(label: string, extra: Record<string, unknown> = {}): Promise<TestUser> {
  const res = await fetch(`http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `travel-${label}-${run}-${Math.random().toString(36).slice(2, 6)}@test.dev`, password: 'Passw0rd!x', returnSecureToken: true }),
  });
  const j = (await res.json()) as { localId: string; idToken: string };
  const u = { uid: j.localId, token: j.idToken };
  await db.doc(`users/${u.uid}`).set({
    uid: u.uid, email: `${label}@test.dev`, name: label, bloodGroup: 'O+', role: 'user', isDonor: true,
    isReceiver: true, isAvailable: true, shareLocation: false, approxLat: null, approxLng: null, city: 'Lahore',
    profileImageUrl: null, lastDonationDate: null, totalDonations: 0, rewardPoints: 0, accountStatus: 'active',
    verificationStatus: 'unverified', notificationPrefs: {}, createdAt: Timestamp.now(), ...extra,
  });
  return u;
}

async function makeRequest(requester: TestUser, extra: Record<string, unknown> = {}): Promise<string> {
  const ref = db.collection('blood_requests').doc();
  await ref.set({
    requesterId: requester.uid, requesterName: 'Req Person', patientName: 'Patient', patientAge: 40,
    patientGender: 'Male', bloodGroup: 'A+', urgency: 'normal', unitsNeeded: 2, unitsFulfilled: 0,
    hospitalName: 'Mayo Hospital', hospitalAddress: 'Lahore', hospitalLat: null, hospitalLng: null, notes: '',
    requiredBy: Timestamp.fromMillis(Date.now() + 2 * 86_400_000), status: 'pending',
    reviewStatus: 'not_required', isSos: false, createdAt: Timestamp.now(), updatedAt: Timestamp.now(), ...extra,
  });
  return ref.id;
}

class CallError extends Error {
  constructor(public code: string, message: string) {
    super(`${code}: ${message}`);
  }
}

async function call<T = Record<string, unknown>>(name: string, data: unknown, user?: TestUser): Promise<T> {
  const res = await fetch(`http://${FN_HOST}/${PROJECT}/${REGION}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.token}` } : {}) },
    body: JSON.stringify({ data }),
  });
  const j = (await res.json()) as { result?: T; error?: { status: string; message: string } };
  if (j.error) throw new CallError(j.error.status.toLowerCase().replace(/_/g, '-'), j.error.message);
  return j.result as T;
}

async function rejects(p: Promise<unknown>, code: string) {
  await assert.rejects(p, (e: unknown) => {
    assert.ok(e instanceof CallError, String(e));
    assert.equal(e.code, code, e.message);
    return true;
  });
}

const get = async (path: string) => (await db.doc(path).get()).data() ?? {};

/** Polls until [check] passes (triggers are asynchronous). */
async function eventually<T>(read: () => Promise<T>, check: (v: T) => boolean, label: string): Promise<T> {
  let v = await read();
  for (let i = 0; i < 60 && !check(v); i++) {
    await new Promise((r) => setTimeout(r, 250));
    v = await read();
  }
  assert.ok(check(v), `timed out waiting for: ${label} (last: ${JSON.stringify(v)})`);
  return v;
}


async function setup(label: string, agree = true) {
  const requester = await makeUser(`${label}r`, { bloodGroup: 'A+' });
  const donor = await makeUser(`${label}d`, { bloodGroup: 'O+' });
  const rid = await makeRequest(requester);
  await call('acceptRequest', { requestId: rid }, donor);
  if (agree) await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  return { requester, donor, rid, liveId: `${rid}_${donor.uid}` };
}

const writeLive = (rid: string, donorId: string, requesterId: string) =>
  db.doc(`live_locations/${rid}_${donorId}`).set({
    requestId: rid, donorId, requesterId, lat: 31.5, lng: 74.3, accuracy: 10, heading: 0, speed: 5,
    updatedAt: FieldValue.serverTimestamp(), active: true,
  });

const travelNotes = (uid: string) =>
  db.collection('notifications').where('userId', '==', uid).where('type', 'in', ['donor_on_the_way', 'donor_arrived']).get();

test('updateTravelStatus: guards, transitions, notifications, arrived stops live location', async () => {
  const { requester, donor, rid, liveId } = await setup('t1', false);
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }), 'unauthenticated');
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'flying' }, donor), 'invalid-argument');
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'none' }, donor), 'invalid-argument');
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'on_the_way', x: 1 }, donor), 'invalid-argument');
  // accepted but not agreed yet
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor), 'failed-precondition');
  const stranger = await makeUser('t1x');
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, stranger), 'permission-denied');
  await rejects(call('updateTravelStatus', { requestId: 'missing', status: 'on_the_way' }, donor), 'not-found');

  await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  const r1 = await call<{ changed: boolean }>('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor);
  assert.equal(r1.changed, true);
  const c1 = await get(`blood_requests/${rid}/commitments/${donor.uid}`);
  assert.equal(c1.travelStatus, 'on_the_way');
  assert.ok(c1.onTheWayAt instanceof Timestamp);
  // repeat is a no-op (no second notification)
  const r2 = await call<{ changed: boolean }>('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor);
  assert.equal(r2.changed, false);
  let notes = await travelNotes(requester.uid);
  assert.equal(notes.size, 1);
  assert.equal(notes.docs[0].get('title'), 'Donor is on the way');
  assert.equal(notes.docs[0].get('data').requestId, rid);

  await writeLive(rid, donor.uid, requester.uid);
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor); // awaiting_confirmation keeps sharing
  await new Promise((r) => setTimeout(r, 1500));
  assert.equal((await get(`live_locations/${liveId}`)).active, true);

  await call('updateTravelStatus', { requestId: rid, status: 'arrived' }, donor);
  const c2 = await get(`blood_requests/${rid}/commitments/${donor.uid}`);
  assert.equal(c2.travelStatus, 'arrived');
  assert.ok(c2.arrivedAt instanceof Timestamp);
  notes = await travelNotes(requester.uid);
  assert.equal(notes.size, 2);
  const live = await eventually(() => get(`live_locations/${liveId}`), (d) => d.active === false, 'live off after arrived');
  assert.equal(live.stoppedReason, 'arrived');
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor), 'failed-precondition');
});

test('withdraw stops the live location', async () => {
  const { requester, donor, rid, liveId } = await setup('t2');
  await call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor);
  await writeLive(rid, donor.uid, requester.uid);
  await call('updateCommitment', { requestId: rid, action: 'withdraw' }, donor);
  const live = await eventually(() => get(`live_locations/${liveId}`), (d) => d.active === false, 'live off after withdraw');
  assert.equal(live.stoppedReason, 'commitment_withdrawn');
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'arrived' }, donor), 'failed-precondition');
});

test('release stops the live location', async () => {
  const { requester, donor, rid, liveId } = await setup('t3');
  await call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor);
  await writeLive(rid, donor.uid, requester.uid);
  await call('releaseDonor', { requestId: rid, donorId: donor.uid }, requester);
  const live = await eventually(() => get(`live_locations/${liveId}`), (d) => d.active === false, 'live off after release');
  assert.equal(live.stoppedReason, 'commitment_released');
});

test('request closed stops the live location', async () => {
  const { requester, donor, rid, liveId } = await setup('t4');
  await call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor);
  await writeLive(rid, donor.uid, requester.uid);
  // close the request directly (as the owner-cancel rule allows); triggers run for real
  await db.doc(`blood_requests/${rid}`).update({ status: 'cancelled', updatedAt: Timestamp.now() });
  const live = await eventually(() => get(`live_locations/${liveId}`), (d) => d.active === false, 'live off after close');
  assert.ok(['request_closed', 'commitment_released'].includes(live.stoppedReason), live.stoppedReason);
  await rejects(call('updateTravelStatus', { requestId: rid, status: 'arrived' }, donor), 'failed-precondition');
});

test('confirmed donation stops the live location', async () => {
  const { requester, donor, rid, liveId } = await setup('t5');
  await call('updateTravelStatus', { requestId: rid, status: 'on_the_way' }, donor);
  await writeLive(rid, donor.uid, requester.uid);
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor);
  await call('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  const live = await eventually(() => get(`live_locations/${liveId}`), (d) => d.active === false, 'live off after confirm');
  assert.equal(live.stoppedReason, 'commitment_completed');
});
