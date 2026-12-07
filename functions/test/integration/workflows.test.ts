/**
 * End-to-end tests against the Auth + Firestore + Functions emulators.
 * Run from functions/: `npm run test:integration` (uses firebase emulators:exec).
 * Callables are invoked over the real callable HTTP protocol with emulator ID tokens.
 */
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getFirestore, Timestamp, Firestore, Query } from 'firebase-admin/firestore';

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

async function makeRequest(requester: TestUser, extra: Record<string, unknown> = {}): Promise<string> {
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
    hospitalName: 'Mayo Hospital',
    hospitalAddress: 'Lahore',
    hospitalLat: 31.5204,
    hospitalLng: 74.3587,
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

// --------------------------------------------------------------------------

test('accept → agree → ready → confirm awards exactly 50 points once', async () => {
  const requester = await makeUser('req1', { bloodGroup: 'A+' });
  const donor = await makeUser('donor1', { bloodGroup: 'O+' });
  const other = await makeUser('other1');
  const rid = await makeRequest(requester);

  assert.deepEqual(await call('acceptRequest', { requestId: rid }, donor), {});
  let c = await get(`blood_requests/${rid}/commitments/${donor.uid}`);
  assert.equal(c.status, 'accepted');
  assert.equal(c.donorId, donor.uid);
  assert.equal(c.requestId, rid);
  assert.ok(c.updatedAt);
  assert.equal((await get(`blood_requests/${rid}`)).status, 'accepted');
  assert.equal((await get(`users/${donor.uid}`)).activeCommitmentRequestId, rid);
  // Spec 6.5: donation record exists as `accepted` with no points yet.
  const accepted = await get(`donations/${rid}_${donor.uid}`);
  assert.equal(accepted.status, 'accepted');
  assert.equal(accepted.pointsEarned, 0);
  assert.equal((await get(`users/${donor.uid}`)).rewardPoints, 0);

  await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  // confirm before ready → rejected
  await rejects(call('confirmDonation', { requestId: rid, donorId: donor.uid }, requester), 'failed-precondition');
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor);
  assert.equal((await get(`blood_requests/${rid}/commitments/${donor.uid}`)).status, 'awaiting_confirmation');

  // non-requester confirm → rejected
  await rejects(call('confirmDonation', { requestId: rid, donorId: donor.uid }, other), 'permission-denied');
  await rejects(call('confirmDonation', { requestId: rid, donorId: donor.uid }, donor), 'permission-denied');

  const r1 = await call<{ donationId: string }>('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  assert.equal(r1.donationId, `${rid}_${donor.uid}`);
  const r2 = await call<{ donationId: string }>('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  assert.equal(r2.donationId, r1.donationId);

  const u = await get(`users/${donor.uid}`);
  assert.equal(u.rewardPoints, 50);
  assert.equal(u.totalDonations, 1);
  assert.ok(u.lastDonationDate instanceof Timestamp);
  assert.equal(u.activeCommitmentRequestId, null);
  const d = await get(`donations/${r1.donationId}`);
  assert.equal(d.pointsEarned, 50);
  assert.equal(d.status, 'completed');
  assert.equal(d.donorId, donor.uid);
  assert.equal(d.requesterId, requester.uid);
  const r = await get(`blood_requests/${rid}`);
  assert.equal(r.unitsFulfilled, 1);
  assert.equal(r.status, 'fulfilled');
  c = await get(`blood_requests/${rid}/commitments/${donor.uid}`);
  assert.equal(c.status, 'completed');
  // requester got notifications for accept/agree/ready; donor for confirmation
  const notes = await db.collection('notifications').where('userId', '==', requester.uid).get();
  const types = notes.docs.filter((n) => n.get('data')?.requestId === rid).map((n) => n.get('type')).sort();
  assert.deepEqual(types, ['donor_accepted', 'donor_agreed', 'donor_ready']);
  const dn = await db.collection('notifications').where('userId', '==', donor.uid).where('type', '==', 'donation_confirmed').get();
  assert.equal(dn.size, 1);
  assert.equal(dn.docs[0].get('read'), false);
  assert.equal(dn.docs[0].get('data').requestId, rid);
});

test('second accept by same donor rejected (same and other request)', async () => {
  const requester = await makeUser('req2', { bloodGroup: 'A+' });
  const donor = await makeUser('donor2', { bloodGroup: 'O-' });
  const a = await makeRequest(requester, { unitsNeeded: 3 });
  const b = await makeRequest(requester);
  await call('acceptRequest', { requestId: a }, donor);
  await rejects(call('acceptRequest', { requestId: a }, donor), 'failed-precondition');
  await rejects(call('acceptRequest', { requestId: b }, donor), 'failed-precondition');
  // after withdrawing, the donor may commit elsewhere
  await call('updateCommitment', { requestId: a, action: 'withdraw' }, donor);
  assert.equal((await get(`blood_requests/${a}`)).status, 'pending');
  assert.equal((await get(`users/${donor.uid}`)).activeCommitmentRequestId, null);
  await call('acceptRequest', { requestId: b }, donor);
  assert.equal((await get(`blood_requests/${b}/commitments/${donor.uid}`)).status, 'accepted');
});

test('incompatible donor rejected', async () => {
  const requester = await makeUser('req3');
  const donor = await makeUser('donor3', { bloodGroup: 'B+' });
  const rid = await makeRequest(requester, { bloodGroup: 'A-' });
  await rejects(call('acceptRequest', { requestId: rid }, donor), 'failed-precondition');
  assert.equal((await db.doc(`blood_requests/${rid}/commitments/${donor.uid}`).get()).exists, false);
});

test('donor within 90 days rejected', async () => {
  const requester = await makeUser('req4');
  const donor = await makeUser('donor4', {
    bloodGroup: 'O+',
    lastDonationDate: Timestamp.fromMillis(Date.now() - 30 * 86_400_000),
  });
  const rid = await makeRequest(requester);
  await rejects(call('acceptRequest', { requestId: rid }, donor), 'failed-precondition');
});

test('unit capacity, review gate, own request, unavailable donor', async () => {
  const requester = await makeUser('req5');
  const d1 = await makeUser('d5a');
  const d2 = await makeUser('d5b');
  const off = await makeUser('d5c', { isAvailable: false });
  const rid = await makeRequest(requester, { unitsNeeded: 1 });
  await call('acceptRequest', { requestId: rid }, d1);
  await rejects(call('acceptRequest', { requestId: rid }, d2), 'failed-precondition'); // full
  await rejects(call('acceptRequest', { requestId: rid }, off), 'failed-precondition');
  await rejects(call('acceptRequest', { requestId: rid }, requester), 'failed-precondition');
  const pending = await makeRequest(requester, { urgency: 'critical', reviewStatus: 'pending_review' });
  await rejects(call('acceptRequest', { requestId: pending }, d2), 'failed-precondition');
  await rejects(call('acceptRequest', { requestId: 'does-not-exist' }, d2), 'not-found');
});

test('auth, account status and payload validation', async () => {
  const u = await makeUser('val1');
  const suspended = await makeUser('val2', { accountStatus: 'suspended' });
  await rejects(call('acceptRequest', { requestId: 'x' }), 'unauthenticated');
  await rejects(call('acceptRequest', { requestId: 'x' }, suspended), 'permission-denied');
  await rejects(call('acceptRequest', {}, u), 'invalid-argument');
  await rejects(call('acceptRequest', { requestId: 'a/b' }, u), 'invalid-argument');
  await rejects(call('acceptRequest', { requestId: 'x', extra: 1 }, u), 'invalid-argument');
  await rejects(call('updateCommitment', { requestId: 'x', action: 'finish' }, u), 'invalid-argument');
  await rejects(call('discoverRequests', { lat: 31.5, lng: 74.3, radiusKm: 2, limit: 20 }, u), 'invalid-argument');
  await rejects(call('discoverRequests', { lat: 95, lng: 74.3, radiusKm: 10, limit: 20 }, u), 'invalid-argument');
  await rejects(call('findDonors', { lat: 31.5, lng: 74.3, bloodGroup: 'C+', radiusKm: 5, urgency: 'normal' }, u), 'invalid-argument');
});

test('releaseDonor (requester only) frees the donor and hides them from findDonors', async () => {
  const requester = await makeUser('req6', { bloodGroup: 'AB+' });
  const donor = await makeUser('donor6', { bloodGroup: 'AB+', approxLat: 31.53, approxLng: 74.36 });
  const rid = await makeRequest(requester, { bloodGroup: 'AB+' });
  await call('acceptRequest', { requestId: rid }, donor);
  await rejects(call('releaseDonor', { requestId: rid, donorId: donor.uid }, donor), 'permission-denied');
  await call('releaseDonor', { requestId: rid, donorId: donor.uid }, requester);
  assert.equal((await get(`blood_requests/${rid}/commitments/${donor.uid}`)).status, 'released');
  assert.equal((await get(`users/${donor.uid}`)).activeCommitmentRequestId, null);
  assert.equal((await get(`blood_requests/${rid}`)).status, 'pending');
  await rejects(call('acceptRequest', { requestId: rid }, donor), 'failed-precondition');
  const found = await call<{ donors: { uid: string }[] }>(
    'findDonors',
    { lat: 31.52, lng: 74.35, bloodGroup: 'AB+', radiusKm: 10, urgency: 'normal', requestId: rid, limit: 50 },
    requester,
  );
  assert.ok(!found.donors.some((d) => d.uid === donor.uid));
});

test('findDonors: compatible, available, eligible, shareLocation, within radius, paginated', async () => {
  const requester = await makeUser('req7');
  const tag = `fd${run}`;
  const near = await makeUser(`${tag}near`, { bloodGroup: 'O-', approxLat: 33.7, approxLng: 73.05, verificationStatus: 'verified' });
  const near2 = await makeUser(`${tag}near2`, { bloodGroup: 'B-', approxLat: 33.71, approxLng: 73.06 });
  const far = await makeUser(`${tag}far`, { bloodGroup: 'O-', approxLat: 24.86, approxLng: 67.0 });
  const incompatible = await makeUser(`${tag}inc`, { bloodGroup: 'A+', approxLat: 33.7, approxLng: 73.05 });
  const hidden = await makeUser(`${tag}hid`, { bloodGroup: 'O-', shareLocation: false, approxLat: 33.7, approxLng: 73.05 });
  const recent = await makeUser(`${tag}rec`, {
    bloodGroup: 'O-', approxLat: 33.7, approxLng: 73.05, lastDonationDate: Timestamp.fromMillis(Date.now() - 10 * 86_400_000),
  });
  const args = { lat: 33.6844, lng: 73.0479, bloodGroup: 'B-', radiusKm: 20, urgency: 'urgent', limit: 1 };
  const p1 = await call<{ donors: Record<string, unknown>[]; nextCursor: string | null }>('findDonors', args, requester);
  assert.equal(p1.donors.length, 1);
  assert.ok(p1.nextCursor);
  const p2 = await call<{ donors: Record<string, unknown>[]; nextCursor: string | null }>(
    'findDonors', { ...args, cursor: p1.nextCursor }, requester);
  const all = [...p1.donors, ...p2.donors];
  const ids = all.map((d) => d.uid);
  assert.ok(ids.includes(near.uid) && ids.includes(near2.uid), JSON.stringify(ids));
  for (const x of [far, incompatible, hidden, recent, requester]) assert.ok(!ids.includes(x.uid));
  const first = p1.donors[0];
  assert.deepEqual(Object.keys(first).sort(),
    ['approxLat', 'approxLng', 'bloodGroup', 'distanceKm', 'name', 'profileImageUrl', 'uid', 'verified']);
  assert.equal(first.uid, near.uid); // nearest first
  assert.equal(first.verified, true);
});

test('discoverRequests: compatible, open, not own, not declined, ranked, coords rounded', async () => {
  const donor = await makeUser('donor8', { bloodGroup: 'B-' }); // can give to B-, B+, AB-, AB+
  const req = await makeUser('req8');
  const base = { hospitalLat: 25.5123, hospitalLng: 62.5167 }; // isolated area (inside Pakistan)
  const crit = await makeRequest(req, { ...base, bloodGroup: 'B+', urgency: 'critical', reviewStatus: 'approved' });
  const norm = await makeRequest(req, { ...base, bloodGroup: 'AB-', urgency: 'normal' });
  const farUrgent = await makeRequest(req, { hospitalLat: 26.0, hospitalLng: 62.5, bloodGroup: 'AB+', urgency: 'urgent' });
  const incompatible = await makeRequest(req, { ...base, bloodGroup: 'O-' });
  const inReview = await makeRequest(req, { ...base, bloodGroup: 'B+', urgency: 'critical', reviewStatus: 'pending_review' });
  const expired = await makeRequest(req, { ...base, bloodGroup: 'B+', requiredBy: Timestamp.fromMillis(Date.now() - 1000) });
  const done = await makeRequest(req, { ...base, bloodGroup: 'B+', status: 'fulfilled' });
  const own = await makeRequest(donor, { ...base, bloodGroup: 'B+' });
  const declined = await makeRequest(req, { ...base, bloodGroup: 'B+' });
  await call('declineRequest', { requestId: declined }, donor);
  assert.ok((await db.doc(`blood_requests/${declined}/declines/${donor.uid}`).get()).exists);

  const out = await call<{ requests: Record<string, unknown>[]; nextCursor: string | null }>(
    'discoverRequests', { lat: 25.5, lng: 62.5, radiusKm: 100, limit: 50 }, donor);
  const ids = out.requests.map((r) => r.id);
  for (const x of [incompatible, inReview, expired, done, own, declined]) assert.ok(!ids.includes(x), `leaked ${x}`);
  const mine = out.requests.filter((r) => [crit, norm, farUrgent].includes(r.id as string));
  assert.deepEqual(mine.map((r) => r.id), [crit, farUrgent, norm]);
  const c = mine[0];
  assert.equal(c.hospitalLat, 25.51);
  assert.equal(c.hospitalLng, 62.52);
  assert.equal(typeof c.distanceKm, 'number');
  assert.equal(typeof c.requiredBy, 'string'); // ISO
  // Redacted before acceptance (spec 5.1 step 5).
  for (const k of ['patientName', 'patientAge', 'patientGender', 'notes', 'hospitalAddress', 'requesterName', 'requesterId']) {
    assert.equal(k in c, false, `leaks ${k}`);
  }
  const crit2 = await call<{ requests: Record<string, unknown>[] }>(
    'discoverRequests', { lat: 25.5, lng: 62.5, radiusKm: 100, urgency: 'critical', limit: 50 }, donor);
  assert.ok(crit2.requests.every((r) => r.urgency === 'critical'));
});

test('inviteDonor → invite doc + notification; decline marks invite declined', async () => {
  const requester = await makeUser('req9', { name: 'Ayesha' });
  const donor = await makeUser('donor9', { bloodGroup: 'O-' });
  const rid = await makeRequest(requester, { requesterName: 'Ayesha' });
  await rejects(call('inviteDonor', { requestId: rid, donorId: donor.uid }, donor), 'invalid-argument');
  const stranger = await makeUser('str9');
  await rejects(call('inviteDonor', { requestId: rid, donorId: donor.uid }, stranger), 'permission-denied');
  await call('inviteDonor', { requestId: rid, donorId: donor.uid }, requester);
  const inv = await get(`blood_requests/${rid}/invites/${donor.uid}`);
  assert.equal(inv.status, 'pending');
  assert.equal(inv.donorId, donor.uid);
  assert.equal(inv.requesterName, 'Ayesha');
  assert.ok(inv.createdAt instanceof Timestamp);
  const n = await db.collection('notifications').where('userId', '==', donor.uid).where('type', '==', 'invitation').get();
  assert.equal(n.size, 1);
  await call('declineRequest', { requestId: rid }, donor);
  assert.equal((await get(`blood_requests/${rid}/invites/${donor.uid}`)).status, 'declined');
});

test('SOS: creates linked request + sosRequests, alerts 5 km donors, 4th call in an hour rejected, resolve', async () => {
  const requester = await makeUser('sosreq', { bloodGroup: 'A+' });
  const nearDonor = await makeUser('sosnear', { bloodGroup: 'O-', approxLat: 27.01, approxLng: 63.01 });
  const muted = await makeUser('sosmuted', { bloodGroup: 'O-', approxLat: 27.01, approxLng: 63.0, notificationPrefs: { sos: false } });
  const farDonor = await makeUser('sosfar', { bloodGroup: 'O-', approxLat: 27.2, approxLng: 63.0 });
  const payloadSos = {
    lat: 27.0, lng: 63.0, bloodGroup: 'A+', hospitalName: 'Services Hospital', hospitalAddress: 'Jail Road',
    unitsNeeded: 2, patientName: 'Ali', contactPhone: '03001234567',
  };
  await rejects(call('createSosAlert', { ...payloadSos, contactPhone: '12345' }, requester), 'invalid-argument');
  const s1 = await call<{ sosId: string; requestId: string }>('createSosAlert', payloadSos, requester);
  const sos = await get(`sosRequests/${s1.sosId}`);
  assert.equal(sos.status, 'active');
  assert.equal(sos.requestId, s1.requestId);
  assert.equal(sos.radiusStepKm, 5);
  assert.equal(sos.unitsNeeded, 2);
  assert.equal(sos.bloodGroup, 'A+');
  assert.equal(sos.lat, 27.0);
  assert.ok(sos.createdAt instanceof Timestamp);
  assert.ok(sos.notifiedDonorIds.includes(nearDonor.uid));
  assert.ok(!sos.notifiedDonorIds.includes(farDonor.uid));
  const r = await get(`blood_requests/${s1.requestId}`);
  assert.equal(r.isSos, true);
  assert.equal(r.urgency, 'critical');
  assert.equal(r.reviewStatus, 'approved');
  assert.equal(r.unitsNeeded, 2);
  assert.equal((await get(`blood_requests/${s1.requestId}/private/details`)).contactPhone, '+923001234567');
  const alerts = await db.collection('notifications').where('userId', '==', nearDonor.uid).where('type', '==', 'sos_alert').get();
  assert.equal(alerts.size, 1);
  assert.equal(alerts.docs[0].get('data').sosId, s1.sosId);
  const mutedAlerts = await db.collection('notifications').where('userId', '==', muted.uid).where('type', '==', 'sos_alert').get();
  assert.equal(mutedAlerts.size, 0);

  await call('createSosAlert', payloadSos, requester);
  await call('createSosAlert', payloadSos, requester);
  await rejects(call('createSosAlert', payloadSos, requester), 'resource-exhausted');

  const stranger = await makeUser('sosstr');
  await rejects(call('resolveSos', { sosId: s1.sosId }, stranger), 'permission-denied');
  await call('acceptRequest', { requestId: s1.requestId }, nearDonor);
  await call('resolveSos', { sosId: s1.sosId }, requester);
  assert.equal((await get(`sosRequests/${s1.sosId}`)).status, 'resolved');
  assert.equal((await get(`blood_requests/${s1.requestId}`)).status, 'cancelled');
  assert.equal((await get(`blood_requests/${s1.requestId}/commitments/${nearDonor.uid}`)).status, 'released');
  assert.equal((await get(`users/${nearDonor.uid}`)).activeCommitmentRequestId, null);
});

test('reviewEmergencyRequest: admin only, audit log, reject releases donors', async () => {
  const admin = await makeUser('admin1', { role: 'admin' });
  const requester = await makeUser('req10');
  const donor = await makeUser('donor10', { bloodGroup: 'O-' });
  const rid = await makeRequest(requester, { urgency: 'urgent', reviewStatus: 'pending_review' });
  await rejects(call('reviewEmergencyRequest', { requestId: rid, decision: 'approve', note: 'ok' }, requester), 'permission-denied');
  await rejects(call('reviewEmergencyRequest', { requestId: rid, decision: 'approve', note: '' }, admin), 'invalid-argument');
  await call('reviewEmergencyRequest', { requestId: rid, decision: 'approve', note: 'Verified with hospital' }, admin);
  assert.equal((await get(`blood_requests/${rid}`)).reviewStatus, 'approved');
  await call('acceptRequest', { requestId: rid }, donor);
  await call('reviewEmergencyRequest', { requestId: rid, decision: 'reject', note: 'Fake' }, admin);
  assert.equal((await get(`blood_requests/${rid}`)).reviewStatus, 'rejected');
  assert.equal((await get(`blood_requests/${rid}/commitments/${donor.uid}`)).status, 'released');
  const logs = await db.collection('audit_logs').where('targetId', '==', rid).get();
  assert.equal(logs.size, 2);
  assert.ok(logs.docs.every((d) => d.get('actorId') === admin.uid));
});

test('onRequestCreated notifies nearby compatible donors; pending_review notifies admins', async () => {
  const admin = await makeUser('admin2', { role: 'admin', isAvailable: false });
  const requester = await makeUser('req11');
  const donor = await makeUser('donor11', { bloodGroup: 'O-', approxLat: 29.0, approxLng: 61.5 });
  const rid = await makeRequest(requester, { hospitalLat: 29.01, hospitalLng: 61.51, bloodGroup: 'B+' });
  const review = await makeRequest(requester, {
    hospitalLat: 29.01, hospitalLng: 61.51, urgency: 'critical', reviewStatus: 'pending_review',
  });
  const waitFor = async (q: Query) => {
    for (let i = 0; i < 40; i++) {
      const s = await q.get();
      if (s.size) return s;
      await new Promise((r) => setTimeout(r, 250));
    }
    return q.get();
  };
  const n = await waitFor(db.collection('notifications').where('userId', '==', donor.uid).where('type', '==', 'new_request'));
  assert.equal(n.docs.filter((d) => d.get('data').requestId === rid).length, 1);
  assert.ok(!n.docs.some((d) => d.get('data').requestId === review));
  const a = await waitFor(db.collection('notifications').where('userId', '==', admin.uid).where('type', '==', 'request_review'));
  assert.ok(a.docs.some((d) => d.get('data').requestId === review));
});
