/**
 * v4 platform hardening against Auth + Firestore + Functions emulators:
 * createBloodRequest (20/hour, idempotent), markDonorNotReady (cooldown +
 * exclusion), SMS fallback disabled path, response analytics.
 * Run from functions/: `npm run test:integration`.
 */
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getFirestore, Timestamp, Firestore } from 'firebase-admin/firestore';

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

async function signUp(label: string): Promise<TestUser> {
  const res = await fetch(`http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `${label}-${run}-${Math.random().toString(36).slice(2, 6)}@test.dev`, password: 'Passw0rd!x', returnSecureToken: true }),
  });
  const j = (await res.json()) as { localId: string; idToken: string };
  return { uid: j.localId, token: j.idToken };
}

const LAHORE = { lat: 31.52, lng: 74.35 };

async function makeUser(label: string, extra: Record<string, unknown> = {}): Promise<TestUser> {
  const u = await signUp(label);
  await db.doc(`users/${u.uid}`).set({
    uid: u.uid,
    email: `${label}@test.dev`,
    name: label,
    bloodGroup: 'O+',
    role: 'user',
    isDonor: true,
    isReceiver: true,
    isAvailable: true,
    shareLocation: true,
    approxLat: LAHORE.lat,
    approxLng: LAHORE.lng,
    city: 'Lahore',
    profileImageUrl: null,
    lastDonationDate: null,
    totalDonations: 0,
    rewardPoints: 0,
    accountStatus: 'active',
    verificationStatus: 'unverified',
    notificationPrefs: {},
    createdAt: Timestamp.now(),
    ...extra,
  });
  return u;
}

class CallError extends Error {
  constructor(
    public code: string,
    message: string,
  ) {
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
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const newId = () => db.collection('blood_requests').doc().id;

async function waitFor<T>(fn: () => Promise<T | null | undefined | false>, ms = 10_000): Promise<T> {
  const end = Date.now() + ms;
  for (;;) {
    const v = await fn();
    if (v) return v;
    if (Date.now() > end) throw new Error('timed out waiting');
    await sleep(200);
  }
}

const form = (requestId: string, extra: Record<string, unknown> = {}) => ({
  requestId,
  requesterName: 'Req',
  patientName: 'Patient',
  patientAge: 40,
  patientGender: 'Male',
  bloodGroup: 'A+',
  urgency: 'normal',
  unitsNeeded: 1,
  hospitalName: 'Mayo Hospital',
  hospitalAddress: 'Lahore',
  hospitalLat: 31.5204,
  hospitalLng: 74.3587,
  notes: '',
  requiredBy: Date.now() + 2 * 86_400_000,
  ...extra,
});

// --------------------------------------------------------- createBloodRequest

test('createBloodRequest: validates, writes request + details, keeps onRequestCreated working', async () => {
  const requester = await makeUser('cbr-req', { bloodGroup: 'A+' });
  const donor = await makeUser('cbr-donor', { bloodGroup: 'O+' });
  const id = newId();
  const out = await call<{ requestId: string; created: boolean }>(
    'createBloodRequest',
    form(id, { contactPhone: '0300 1234567' }),
    requester,
  );
  assert.deepEqual(out, { requestId: id, created: true });
  const r = await get(`blood_requests/${id}`);
  assert.equal(r.requesterId, requester.uid);
  assert.equal(r.status, 'pending');
  assert.equal(r.reviewStatus, 'not_required');
  assert.equal(r.unitsFulfilled, 0);
  assert.equal(r.isSos, false);
  assert.ok(r.requiredBy instanceof Timestamp);
  assert.deepEqual(await get(`blood_requests/${id}/private/details`), {
    requesterId: requester.uid,
    contactPhone: '+923001234567',
  });
  // onRequestCreated still broadcasts to nearby compatible donors.
  await waitFor(async () => {
    const q = await db.collection('notifications').where('userId', '==', donor.uid).where('type', '==', 'new_request').get();
    return q.docs.some((d) => d.get('data.requestId') === id);
  });

  const urgentId = newId();
  await call('createBloodRequest', form(urgentId, { urgency: 'urgent' }), requester);
  assert.equal((await get(`blood_requests/${urgentId}`)).reviewStatus, 'pending_review');

  await rejects(call('createBloodRequest', form(newId(), { unitsNeeded: 11 }), requester), 'invalid-argument');
  await rejects(call('createBloodRequest', form(newId(), { requiredBy: Date.now() - 1000 }), requester), 'invalid-argument');
  await rejects(call('createBloodRequest', form(newId(), { bloodGroup: 'C+' }), requester), 'invalid-argument');
  await rejects(call('createBloodRequest', form(newId(), { status: 'fulfilled' }), requester), 'invalid-argument');
  await rejects(call('createBloodRequest', form(newId(), { hospitalLng: undefined }), requester), 'invalid-argument');
  await rejects(call('createBloodRequest', form(newId(), { contactPhone: '12345' }), requester), 'invalid-argument');
  await rejects(call('createBloodRequest', form(newId())), 'unauthenticated');
  // Someone else's id → already-exists (no overwrite).
  const other = await makeUser('cbr-other');
  await rejects(call('createBloodRequest', form(id, { patientName: 'Hijack' }), other), 'already-exists');
  assert.equal((await get(`blood_requests/${id}`)).patientName, 'Patient');
});

test('createBloodRequest: 21st request in an hour rejected; idempotent retry not double-counted', async () => {
  const u = await makeUser('cbr-limit', { isDonor: false });
  const ids: string[] = [];
  for (let i = 0; i < 19; i++) {
    const id = newId();
    ids.push(id);
    await call('createBloodRequest', form(id, { hospitalLat: undefined, hospitalLng: undefined }), u);
  }
  // A retry (lost response) succeeds without counting.
  assert.deepEqual(await call('createBloodRequest', form(ids[0]), u), { requestId: ids[0], created: false });
  assert.equal(((await get(`rate_limits/${u.uid}_blood_request`)).timestamps as number[]).length, 19);
  const twentieth = newId();
  assert.equal((await call<{ created: boolean }>('createBloodRequest', form(twentieth), u)).created, true);
  assert.equal(((await get(`rate_limits/${u.uid}_blood_request`)).timestamps as number[]).length, 20);
  // At the limit, a retry of an existing id still succeeds…
  assert.deepEqual(await call('createBloodRequest', form(twentieth), u), { requestId: twentieth, created: false });
  // …but the 21st new request is refused and nothing is written.
  const extra = newId();
  await rejects(call('createBloodRequest', form(extra), u), 'resource-exhausted');
  assert.equal((await db.doc(`blood_requests/${extra}`).get()).exists, false);
  const mine = await db.collection('blood_requests').where('requesterId', '==', u.uid).get();
  assert.equal(mine.size, 20);
});

// --------------------------------------------------------- markDonorNotReady

test('markDonorNotReady: requester only, releases commitment, excluded from findDonors, 5 s cooldown', async () => {
  const requester = await makeUser('nr-req', { bloodGroup: 'A+', isDonor: false });
  const donor = await makeUser('nr-donor', { bloodGroup: 'O+' });
  const donor2 = await makeUser('nr-donor2', { bloodGroup: 'O+' });
  const stranger = await makeUser('nr-stranger');
  const rid = newId();
  await call('createBloodRequest', form(rid, { unitsNeeded: 2 }), requester);
  await call('acceptRequest', { requestId: rid }, donor);
  assert.equal((await get(`users/${donor.uid}`)).activeCommitmentRequestId, rid);
  assert.equal((await get(`blood_requests/${rid}`)).status, 'accepted');

  const search = async () =>
    (
      await call<{ donors: { uid: string }[] }>(
        'findDonors',
        { lat: 31.5204, lng: 74.3587, bloodGroup: 'A+', radiusKm: 10, urgency: 'normal', requestId: rid, limit: 50 },
        requester,
      )
    ).donors.map((d) => d.uid);
  const before = await search();
  assert.ok(before.includes(donor.uid) || before.length === 50);

  await rejects(call('markDonorNotReady', { requestId: rid, donorId: donor.uid }, stranger), 'permission-denied');
  await rejects(call('markDonorNotReady', { requestId: rid, donorId: requester.uid }, requester), 'invalid-argument');
  const res = await call('markDonorNotReady', { requestId: rid, donorId: donor.uid, reason: 'Unreachable' }, requester);
  assert.deepEqual(res, { released: true });
  assert.equal((await get(`blood_requests/${rid}/commitments/${donor.uid}`)).status, 'released');
  assert.equal((await get(`users/${donor.uid}`)).activeCommitmentRequestId, null);
  assert.equal((await get(`blood_requests/${rid}`)).status, 'pending');
  const nr = await get(`blood_requests/${rid}/notReadyDonors/${donor.uid}`);
  assert.equal(nr.reason, 'Unreachable');
  assert.equal(nr.markedBy, requester.uid);
  assert.ok(!(await search()).includes(donor.uid), 'not-ready donor excluded from findDonors');
  await waitFor(async () => {
    const q = await db.collection('notifications').where('userId', '==', donor.uid).where('type', '==', 'donor_released').get();
    return q.size > 0;
  });

  // Cooldown: a second mark within 5 s is refused.
  await rejects(call('markDonorNotReady', { requestId: rid, donorId: donor2.uid }, requester), 'resource-exhausted');
  assert.equal((await db.doc(`blood_requests/${rid}/notReadyDonors/${donor2.uid}`).get()).exists, false);
  await sleep(5_200);
  // Without a commitment: only the mark; the donor can no longer accept.
  assert.deepEqual(await call('markDonorNotReady', { requestId: rid, donorId: donor2.uid }, requester), { released: false });
  await rejects(call('acceptRequest', { requestId: rid }, donor2), 'failed-precondition');
  await rejects(call('acceptRequest', { requestId: rid }, donor), 'failed-precondition');
  const after = await search();
  assert.ok(!after.includes(donor2.uid) && !after.includes(donor.uid));
});

// ------------------------------------------------------------------ SMS

test('SMS fallback disabled (default): no SMS, no sms_log, no SMS rate-limit entry', async () => {
  const u = await makeUser('sms-off');
  await db.doc(`users/${u.uid}/private/contact`).set({ phone: '+923001112233', phoneVerified: true });
  // No devices/{uid} → push cannot be delivered; the fallback would apply if enabled.
  const ref = await db.collection('notifications').add({
    userId: u.uid,
    title: 'SOS: O+ blood needed urgently',
    body: 'test',
    type: 'sos_alert',
    data: { sosId: 'x', requestId: 'x' },
    read: false,
    createdAt: Timestamp.now(),
  });
  await sleep(3_000); // let onNotificationCreated run
  assert.equal((await db.doc(`sms_log/${ref.id}`).get()).exists, false);
  assert.equal((await db.doc(`rate_limits/${u.uid}_sms`).get()).exists, false);
  const logs = await db.collection('sms_log').where('userId', '==', u.uid).get();
  assert.equal(logs.size, 0);
});

// ------------------------------------------------------------- analytics

test('adminAnalytics.response: response rate and timing on seeded data', async () => {
  const admin = await makeUser('an-resp-admin', { role: 'admin' });
  const MIN = 60_000;
  const day = Date.UTC(2021, 2, 1, 6); // isolated past range
  const seed = async (urgency: string, status: string, fulfilledMin: number | null, acceptMins: number[]) => {
    const ref = db.collection('blood_requests').doc();
    await ref.set({
      requesterId: admin.uid,
      bloodGroup: 'AB-',
      urgency,
      status,
      reviewStatus: 'not_required',
      unitsNeeded: 1,
      unitsFulfilled: status === 'fulfilled' ? 1 : 0,
      createdAt: Timestamp.fromMillis(day),
      ...(fulfilledMin === null ? {} : { fulfilledAt: Timestamp.fromMillis(day + fulfilledMin * MIN) }),
    });
    for (const [i, m] of acceptMins.entries()) {
      await ref.collection('commitments').doc(`d${i}`).set({
        requestId: ref.id,
        donorId: `d${i}`,
        status: 'completed',
        acceptedAt: Timestamp.fromMillis(day + m * MIN),
      });
    }
  };
  await seed('critical', 'fulfilled', 90, [30, 10]); // first acceptance 10 min, fulfilled 90
  await seed('critical', 'accepted', null, [20]); // 20 min
  await seed('normal', 'fulfilled', 300, [60]); // 60 min, fulfilled 300
  await seed('normal', 'expired', null, []); // never accepted
  const a = await call<Record<string, any>>(
    'adminAnalytics',
    { from: new Date(Date.UTC(2021, 2, 1)).toISOString(), to: new Date(Date.UTC(2021, 2, 2)).toISOString(), bloodGroup: 'AB-', refresh: true },
    admin,
  );
  const o = a.response.overall;
  assert.equal(o.requests, 4);
  assert.equal(o.withAcceptance, 3);
  assert.equal(o.responseRate, 0.75);
  assert.equal(o.medianMinutesToFirstAcceptance, 20);
  assert.equal(o.avgMinutesToFirstAcceptance, 30);
  assert.equal(o.fulfilled, 2);
  assert.equal(o.fulfilmentRate, 0.5);
  assert.equal(o.medianMinutesToFulfilment, 195);
  assert.equal(a.response.byUrgency.critical.responseRate, 1);
  assert.equal(a.response.byUrgency.critical.medianMinutesToFirstAcceptance, 15);
  assert.equal(a.response.byUrgency.normal.responseRate, 0.5);
  assert.equal(a.response.byUrgency.normal.medianMinutesToFulfilment, 300);
  assert.equal(a.response.byUrgency.urgent.requests, 0);
});

test('confirmDonation records fulfilledAt when the request becomes fulfilled', async () => {
  const requester = await makeUser('fa-req', { bloodGroup: 'A+', isDonor: false });
  const donor = await makeUser('fa-donor', { bloodGroup: 'O+' });
  const rid = newId();
  await call('createBloodRequest', form(rid), requester);
  await call('acceptRequest', { requestId: rid }, donor);
  await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor);
  await call('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  const r = await get(`blood_requests/${rid}`);
  assert.equal(r.status, 'fulfilled');
  assert.ok(r.fulfilledAt instanceof Timestamp);
});
