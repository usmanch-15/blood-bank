/**
 * Matching, safety and state-table fixes (REAUDIT B1–B7, spec 5.2.7, 5.3.4,
 * 6.4, 6.5) against the Auth + Firestore + Functions emulators.
 * Run from functions/: `npm run test:integration`.
 */
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getFirestore, Timestamp, Firestore } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';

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

// Each test uses its own isolated area inside Pakistan so searches do not overlap.
async function makeUser(label: string, at: { lat: number; lng: number }, extra: Record<string, unknown> = {}): Promise<TestUser> {
  const u = await signUp(label);
  await db.doc(`users/${u.uid}`).set({
    uid: u.uid,
    email: `${label}@test.dev`,
    name: label,
    bloodGroup: 'O-',
    role: 'user',
    isDonor: true,
    isReceiver: true,
    isAvailable: true,
    shareLocation: true,
    approxLat: at.lat,
    approxLng: at.lng,
    city: 'Test',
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

async function makeRequest(requester: TestUser, at: { lat: number; lng: number }, extra: Record<string, unknown> = {}): Promise<string> {
  const ref = db.collection('blood_requests').doc();
  await ref.set({
    requesterId: requester.uid,
    requesterName: 'Req',
    patientName: 'Patient',
    patientAge: 40,
    patientGender: 'Male',
    bloodGroup: 'A+',
    urgency: 'normal',
    unitsNeeded: 1,
    unitsFulfilled: 0,
    hospitalName: 'Test Hospital',
    hospitalAddress: 'Main Road, Testabad',
    hospitalLat: at.lat,
    hospitalLng: at.lng,
    notes: '',
    requiredBy: Timestamp.fromMillis(Date.now() + 2 * 86_400_000),
    status: 'pending',
    reviewStatus: 'not_required',
    isSos: false,
    createdAt: Timestamp.now(),
    updatedAt: Timestamp.now(),
    ...extra,
  });
  return ref.id;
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
async function waitUntil(fn: () => Promise<boolean>, tries = 40): Promise<boolean> {
  for (let i = 0; i < tries; i++) {
    if (await fn()) return true;
    await sleep(250);
  }
  return fn();
}
const countNotes = async (uid: string, type: string, key: string, value: string) =>
  (await db.collection('notifications').where('userId', '==', uid).where('type', '==', type).get()).docs.filter(
    (d) => d.get('data')?.[key] === value,
  ).length;
async function settle(q: () => Promise<number>, ms = 2500) {
  await sleep(ms);
  return q();
}

async function acceptToReady(rid: string, donor: TestUser) {
  await call('acceptRequest', { requestId: rid }, donor);
  await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor);
}

// ------------------------------------------------------- radius + Pakistan

test('findDonors: radius 5–1000 km, centre and donors inside Pakistan, declined donors excluded', async () => {
  const at = { lat: 24.0, lng: 61.0 }; // near the south-west border
  const requester = await makeUser('fdreq', at, { bloodGroup: 'A+' });
  const inside = await makeUser('fdin', { lat: 24.05, lng: 61.0 });
  const outside = await makeUser('fdout', { lat: 23.45, lng: 61.0 }); // ~6 km south of the box
  const decliner = await makeUser('fddec', { lat: 24.02, lng: 61.0 });
  const rid = await makeRequest(requester, at);
  const args = { lat: at.lat, lng: at.lng, bloodGroup: 'A+', urgency: 'normal', requestId: rid, limit: 50 };
  await rejects(call('findDonors', { ...args, radiusKm: 1 }, requester), 'invalid-argument');
  await rejects(call('findDonors', { ...args, radiusKm: 1001 }, requester), 'invalid-argument');
  await rejects(call('findDonors', { ...args, lat: 40.0, lng: 50.0, radiusKm: 25 }, requester), 'invalid-argument');
  await rejects(call('discoverRequests', { lat: 10.0, lng: 20.0, radiusKm: 25 }, inside), 'invalid-argument');
  await rejects(call('discoverRequests', { lat: at.lat, lng: at.lng, radiusKm: 1001 }, inside), 'invalid-argument');

  let ids = (await call<{ donors: { uid: string }[] }>('findDonors', { ...args, radiusKm: 1000 }, requester)).donors.map((d) => d.uid);
  assert.ok(ids.includes(inside.uid) && ids.includes(decliner.uid), JSON.stringify(ids));
  assert.ok(!ids.includes(outside.uid), 'donor outside Pakistan returned');

  await call('declineRequest', { requestId: rid }, decliner);
  ids = (await call<{ donors: { uid: string }[] }>('findDonors', { ...args, radiusKm: 25 }, requester)).donors.map((d) => d.uid);
  assert.ok(ids.includes(inside.uid));
  assert.ok(!ids.includes(decliner.uid), 'declined donor returned');
});

test('discoverRequests skips hospitals outside Pakistan; createBloodRequest / SOS reject them', async () => {
  const at = { lat: 24.0, lng: 62.0 };
  const req = await makeUser('dpreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('dpdon', at);
  const inPk = await makeRequest(req, { lat: 24.01, lng: 62.0 });
  const outPk = await makeRequest(req, { lat: 23.45, lng: 62.0 });
  const out = await call<{ requests: { id: string }[] }>('discoverRequests', { lat: at.lat, lng: at.lng, radiusKm: 100, limit: 50 }, donor);
  const ids = out.requests.map((r) => r.id);
  assert.ok(ids.includes(inPk));
  assert.ok(!ids.includes(outPk));

  const form = {
    requestId: `pk${run}`, patientName: 'P', bloodGroup: 'A+', urgency: 'normal', unitsNeeded: 1,
    hospitalName: 'Abroad', hospitalLat: 25.2, hospitalLng: 55.3, requiredBy: Date.now() + 86_400_000,
  };
  await rejects(call('createBloodRequest', form, req), 'invalid-argument');
  await rejects(call('createSosAlert', {
    lat: 25.2, lng: 55.3, bloodGroup: 'A+', hospitalName: 'Abroad', contactPhone: '03001234567',
  }, req), 'invalid-argument');
});

// ---------------------------------------------------------- inviteDonor

test('inviteDonor: review, deadline, donor state, not-ready and declined guards; idempotent', async () => {
  const at = { lat: 26.5, lng: 64.5 };
  const requester = await makeUser('invreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('invdon', at);
  const off = await makeUser('invoff', at, { isAvailable: false });
  const recent = await makeUser('invrec', at, { lastDonationDate: Timestamp.fromMillis(Date.now() - 20 * 86_400_000) });
  const suspended = await makeUser('invsus', at, { accountStatus: 'suspended' });
  const notReady = await makeUser('invnr', at);
  const rid = await makeRequest(requester, at);

  const review = await makeRequest(requester, at, { urgency: 'critical', reviewStatus: 'pending_review' });
  await rejects(call('inviteDonor', { requestId: review, donorId: donor.uid }, requester), 'failed-precondition');
  const expired = await makeRequest(requester, at, { requiredBy: Timestamp.fromMillis(Date.now() - 60_000) });
  await rejects(call('inviteDonor', { requestId: expired, donorId: donor.uid }, requester), 'failed-precondition');
  const closed = await makeRequest(requester, at, { status: 'cancelled' });
  await rejects(call('inviteDonor', { requestId: closed, donorId: donor.uid }, requester), 'failed-precondition');
  for (const u of [off, recent, suspended]) {
    await rejects(call('inviteDonor', { requestId: rid, donorId: u.uid }, requester), 'failed-precondition');
  }
  await call('markDonorNotReady', { requestId: rid, donorId: notReady.uid }, requester);
  await rejects(call('inviteDonor', { requestId: rid, donorId: notReady.uid }, requester), 'failed-precondition');

  // Pending invite is idempotent: one push only.
  await call('inviteDonor', { requestId: rid, donorId: donor.uid }, requester);
  await call('inviteDonor', { requestId: rid, donorId: donor.uid }, requester);
  assert.equal(await countNotes(donor.uid, 'invitation', 'requestId', rid), 1);

  // Declining writes a `declined` commitment; a declined invite is never resurrected.
  await call('declineRequest', { requestId: rid }, donor);
  assert.equal((await get(`blood_requests/${rid}/invites/${donor.uid}`)).status, 'declined');
  const c = await get(`blood_requests/${rid}/commitments/${donor.uid}`);
  assert.equal(c.status, 'declined');
  assert.ok(c.declinedAt instanceof Timestamp);
  assert.ok((await db.doc(`blood_requests/${rid}/declines/${donor.uid}`).get()).exists);
  await rejects(call('inviteDonor', { requestId: rid, donorId: donor.uid }, requester), 'failed-precondition');
  assert.equal((await get(`blood_requests/${rid}/invites/${donor.uid}`)).status, 'declined');
  assert.equal(await countNotes(donor.uid, 'invitation', 'requestId', rid), 1);
});

// ------------------------------------------------------------------ SOS

test('createSosAlert is idempotent on sosId; owner gets an sos_update', async () => {
  const at = { lat: 27.5, lng: 65.5 };
  const requester = await makeUser('sidreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('siddon', { lat: 27.51, lng: 65.5 });
  const sosId = `sos${run}`;
  const body = { lat: at.lat, lng: at.lng, bloodGroup: 'A+', hospitalName: 'Civil Hospital', contactPhone: '03001234567', sosId };
  const r1 = await call<{ sosId: string; requestId: string; created: boolean }>('createSosAlert', body, requester);
  assert.deepEqual(r1, { sosId, requestId: sosId, created: true });
  const r2 = await call<{ sosId: string; requestId: string; created: boolean }>('createSosAlert', body, requester);
  assert.deepEqual(r2, { sosId, requestId: sosId, created: false });
  assert.equal((await get(`rate_limits/${requester.uid}_sos`)).timestamps.length, 1, 'retry consumed quota');
  assert.equal(await countNotes(donor.uid, 'sos_alert', 'sosId', sosId), 1);
  assert.equal(await countNotes(requester.uid, 'sos_update', 'sosId', sosId), 1);
  const upd = (await db.collection('notifications').where('userId', '==', requester.uid).where('type', '==', 'sos_update').get()).docs[0];
  assert.equal(upd.get('data').alerted, '1');

  const other = await makeUser('sidoth', at);
  await rejects(call('createSosAlert', body, other), 'already-exists');
});

// ------------------------------------------------- deadline / review guards

test('updateCommitment and confirmDonation reject expired, under-review and closed requests; suspended donors', async () => {
  const at = { lat: 28.5, lng: 66.5 };
  const requester = await makeUser('dlreq', at, { bloodGroup: 'A+' });

  // agree / ready after requiredBy passed (not yet swept by expireRequests)
  const d1 = await makeUser('dl1', at);
  const r1 = await makeRequest(requester, at);
  await call('acceptRequest', { requestId: r1 }, d1);
  await db.doc(`blood_requests/${r1}`).update({ requiredBy: Timestamp.fromMillis(Date.now() - 60_000) });
  await rejects(call('updateCommitment', { requestId: r1, action: 'agree' }, d1), 'failed-precondition');
  await call('updateCommitment', { requestId: r1, action: 'withdraw' }, d1); // withdraw is always allowed

  // confirm after requiredBy passed
  const d2 = await makeUser('dl2', at);
  const r2 = await makeRequest(requester, at);
  await acceptToReady(r2, d2);
  await db.doc(`blood_requests/${r2}`).update({ requiredBy: Timestamp.fromMillis(Date.now() - 60_000) });
  await rejects(call('confirmDonation', { requestId: r2, donorId: d2.uid }, requester), 'failed-precondition');

  // confirm after the request was flagged by an admin
  const d3 = await makeUser('dl3', at);
  const r3 = await makeRequest(requester, at, { urgency: 'urgent', reviewStatus: 'approved' });
  await acceptToReady(r3, d3);
  await db.doc(`blood_requests/${r3}`).update({ reviewStatus: 'flagged' });
  await rejects(call('confirmDonation', { requestId: r3, donorId: d3.uid }, requester), 'failed-precondition');
  await rejects(call('updateCommitment', { requestId: r3, action: 'ready' }, d3), 'failed-precondition');

  // suspended donor cannot be credited
  const d4 = await makeUser('dl4', at);
  const r4 = await makeRequest(requester, at);
  await acceptToReady(r4, d4);
  await db.doc(`users/${d4.uid}`).update({ accountStatus: 'suspended' });
  await rejects(call('confirmDonation', { requestId: r4, donorId: d4.uid }, requester), 'failed-precondition');
  assert.equal((await get(`users/${d4.uid}`)).rewardPoints, 0);
});

// ---------------------------------------------------- donation state table

test('donation record: accepted → cancelled on withdraw → accepted → completed once', async () => {
  const at = { lat: 29.5, lng: 67.5 };
  const requester = await makeUser('dnreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('dndon', at);
  const rid = await makeRequest(requester, at);
  const path = `donations/${rid}_${donor.uid}`;

  await call('acceptRequest', { requestId: rid }, donor);
  assert.equal((await get(path)).status, 'accepted');
  assert.equal((await get(path)).pointsEarned, 0);
  await call('updateCommitment', { requestId: rid, action: 'withdraw' }, donor);
  assert.ok(await waitUntil(async () => (await get(path)).status === 'cancelled'), 'withdrawn donation not cancelled');

  await call('acceptRequest', { requestId: rid }, donor);
  assert.equal((await get(path)).status, 'accepted');
  await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor);
  await call('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  await call('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  const d = await get(path);
  assert.equal(d.status, 'completed');
  assert.equal(d.pointsEarned, 50);
  assert.ok(d.acceptedAt instanceof Timestamp);
  const u = await get(`users/${donor.uid}`);
  assert.equal(u.rewardPoints, 50);
  assert.equal(u.totalDonations, 1);
  // A later commitment change never downgrades a completed record.
  await sleep(1000);
  assert.equal((await get(path)).status, 'completed');
  const cert = await call<{ valid: boolean }>('verifyCertificate', { donationId: `${rid}_${donor.uid}` }, requester);
  assert.equal(cert.valid, true);
});

test('released donor: accepted donation becomes cancelled and is not a valid certificate', async () => {
  const at = { lat: 30.5, lng: 68.5 };
  const requester = await makeUser('rlreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('rldon', at);
  const rid = await makeRequest(requester, at);
  await call('acceptRequest', { requestId: rid }, donor);
  const pending = await call<{ valid: boolean; reason?: string }>('verifyCertificate', { donationId: `${rid}_${donor.uid}` }, requester);
  assert.equal(pending.valid, false);
  await call('releaseDonor', { requestId: rid, donorId: donor.uid }, requester);
  assert.ok(await waitUntil(async () => (await get(`donations/${rid}_${donor.uid}`)).status === 'cancelled'));
});

// --------------------------------------------------------- closeRequest

test('closeRequest: owner only; cancelled with 0 units, fulfilled with ≥1; releases donors; retry-safe', async () => {
  const at = { lat: 31.0, lng: 70.0 };
  const requester = await makeUser('clreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('cldon', at);
  const stranger = await makeUser('clstr', at);
  const r1 = await makeRequest(requester, at);
  await call('acceptRequest', { requestId: r1 }, donor);
  await rejects(call('closeRequest', { requestId: r1, reason: 'x' }, stranger), 'permission-denied');
  await rejects(call('closeRequest', { requestId: r1, reason: 'x'.repeat(301) }, requester), 'invalid-argument');
  assert.deepEqual(await call('closeRequest', { requestId: r1, reason: 'Got blood elsewhere' }, requester), { status: 'cancelled' });
  const r = await get(`blood_requests/${r1}`);
  assert.equal(r.status, 'cancelled');
  assert.equal(r.closedReason, 'Got blood elsewhere');
  assert.equal(r.closedBy, requester.uid);
  assert.equal((await get(`blood_requests/${r1}/commitments/${donor.uid}`)).status, 'released');
  assert.equal((await get(`users/${donor.uid}`)).activeCommitmentRequestId, null);
  assert.deepEqual(await call('closeRequest', { requestId: r1 }, requester), { status: 'cancelled' }); // retry
  await rejects(call('acceptRequest', { requestId: r1 }, stranger), 'failed-precondition');

  const r2 = await makeRequest(requester, at, { unitsNeeded: 2, unitsFulfilled: 1, status: 'partially_fulfilled' });
  assert.deepEqual(await call('closeRequest', { requestId: r2 }, requester), { status: 'fulfilled' });
  assert.equal((await get(`blood_requests/${r2}`)).status, 'fulfilled');

  const expired = await makeRequest(requester, at, { status: 'expired' });
  await rejects(call('closeRequest', { requestId: expired }, requester), 'failed-precondition');
});

// ---------------------------------------------- approval notification once

test('approval notifies donors once, skips decliners, never for closed requests', async () => {
  const at = { lat: 32.5, lng: 71.5 };
  const admin = await makeUser('apadm', { lat: 36.9, lng: 61.0 }, { role: 'admin', isAvailable: false });
  const requester = await makeUser('apreq', at, { bloodGroup: 'A+' });
  const donor = await makeUser('apdon', at);
  const decliner = await makeUser('apdec', at);
  const rid = await makeRequest(requester, at, { urgency: 'urgent', reviewStatus: 'pending_review' });
  await call('declineRequest', { requestId: rid }, decliner);

  await call('reviewEmergencyRequest', { requestId: rid, decision: 'approve', note: 'ok' }, admin);
  assert.ok(await waitUntil(async () => (await countNotes(donor.uid, 'new_request', 'requestId', rid)) === 1));
  assert.ok((await get(`blood_requests/${rid}`)).approvalNotifiedAt instanceof Timestamp);
  await call('reviewEmergencyRequest', { requestId: rid, decision: 'flag', note: 'check' }, admin);
  await call('reviewEmergencyRequest', { requestId: rid, decision: 'approve', note: 'ok again' }, admin);
  assert.equal(await settle(() => countNotes(donor.uid, 'new_request', 'requestId', rid)), 1, 'notified twice');
  assert.equal(await countNotes(decliner.uid, 'new_request', 'requestId', rid), 0, 'decliner notified');

  // Approving a cancelled request is refused; a direct approve write sends nothing.
  const cancelled = await makeRequest(requester, at, { urgency: 'urgent', reviewStatus: 'pending_review', status: 'cancelled' });
  await rejects(call('reviewEmergencyRequest', { requestId: cancelled, decision: 'approve', note: 'ok' }, admin), 'failed-precondition');
  await db.doc(`blood_requests/${cancelled}`).update({ reviewStatus: 'approved' });
  assert.equal(await settle(() => countNotes(donor.uid, 'new_request', 'requestId', cancelled)), 0);
});

// ---------------------------------------------------------- syncMyEmail

test('syncMyEmail copies the Auth email into users/{uid}.email', async () => {
  const u = await makeUser('emsync', { lat: 33.0, lng: 73.0 });
  await rejects(call('syncMyEmail', {}), 'unauthenticated');
  assert.deepEqual(await call('syncMyEmail', {}, u), { email: (await getAuth().getUser(u.uid)).email, updated: true });
  assert.equal((await call<{ updated: boolean }>('syncMyEmail', {}, u)).updated, false);
  const next = `changed-${run}@test.dev`;
  await getAuth().updateUser(u.uid, { email: next });
  assert.deepEqual(await call('syncMyEmail', {}, u), { email: next, updated: true });
  assert.equal((await get(`users/${u.uid}`)).email, next);
});

// ------------------------------------------------------------ escalation

test('escalation: only open, unexpired pending_review requests; pages past already-escalated ones', async () => {
  const { runEscalateReviews } = await import('../../src/triggers/schedules');
  const at = { lat: 34.5, lng: 72.5 };
  const requester = await makeUser('esreq', at);
  const old = Timestamp.fromMillis(Date.now() - 3 * 3_600_000);
  const base = { urgency: 'critical', reviewStatus: 'pending_review', createdAt: old };
  const done: string[] = [];
  for (let i = 0; i < 4; i++) {
    done.push(await makeRequest(requester, at, { ...base, createdAt: Timestamp.fromMillis(old.toMillis() - (i + 1) * 60_000), escalatedAt: old }));
  }
  const todo = await makeRequest(requester, at, base);
  const cancelled = await makeRequest(requester, at, { ...base, status: 'cancelled' });
  const expired = await makeRequest(requester, at, { ...base, requiredBy: Timestamp.fromMillis(Date.now() - 60_000) });
  await runEscalateReviews(new Date(), 2);
  assert.ok((await get(`blood_requests/${todo}`)).escalatedAt instanceof Timestamp, 'newer request starved');
  assert.equal((await get(`blood_requests/${cancelled}`)).escalatedAt, undefined);
  assert.equal((await get(`blood_requests/${expired}`)).escalatedAt, undefined);
});
