/**
 * deleteAccount / exportMyData against the Auth + Firestore + Functions emulators.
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
  email: string;
}

async function signUp(label: string): Promise<TestUser> {
  const email = `${label}-${run}-${Math.random().toString(36).slice(2, 6)}@test.dev`;
  const res = await fetch(`http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password: 'Passw0rd!x', returnSecureToken: true }),
  });
  const j = (await res.json()) as { localId: string; idToken: string };
  return { uid: j.localId, token: j.idToken, email };
}

async function makeUser(label: string, extra: Record<string, unknown> = {}): Promise<TestUser> {
  const u = await signUp(label);
  await db.doc(`users/${u.uid}`).set({
    uid: u.uid,
    email: u.email,
    name: label,
    bloodGroup: 'O+',
    role: 'user',
    isDonor: true,
    isReceiver: true,
    isAvailable: true,
    shareLocation: true,
    approxLat: 31.52,
    approxLng: 74.35,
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
  await db.doc(`users/${u.uid}/private/contact`).set({ phone: '+923001234567', cnic: null, phoneVerified: false });
  return u;
}

async function makeRequest(requester: TestUser, extra: Record<string, unknown> = {}): Promise<string> {
  const ref = db.collection('blood_requests').doc();
  await ref.set({
    requesterId: requester.uid,
    requesterName: 'Real Name',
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
  await ref.collection('private').doc('details').set({ requesterId: requester.uid, contactPhone: '+923001234567' });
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

const get = async (path: string) => (await db.doc(path).get()).data();

// --------------------------------------------------------------------------

test('exportMyData returns profile, contact, requests, commitments, donations', async () => {
  const me = await makeUser('exp');
  const other = await makeUser('exp-other');
  const rid = await makeRequest(me);
  const otherRid = await makeRequest(other);
  await db.doc(`blood_requests/${otherRid}/commitments/${me.uid}`).set({
    requestId: otherRid,
    donorId: me.uid,
    status: 'completed',
    updatedAt: Timestamp.now(),
  });
  await db.doc(`donations/${otherRid}_${me.uid}`).set({
    donorId: me.uid,
    requesterId: other.uid,
    requestId: otherRid,
    bloodGroup: 'O+',
    hospitalName: 'Mayo Hospital',
    donationDate: Timestamp.now(),
    pointsEarned: 50,
    status: 'completed',
  });

  await rejects(call('exportMyData', {}), 'unauthenticated');
  const out = await call<Record<string, any>>('exportMyData', null, me);
  assert.equal(out.uid, me.uid);
  assert.equal(out.profile.name, 'exp');
  assert.equal(typeof out.profile.createdAt, 'string'); // timestamps serialised
  assert.equal(out.privateContact.phone, '+923001234567');
  assert.deepEqual(
    out.requests.map((r: any) => r.id),
    [rid],
  );
  assert.equal(out.requests[0].contactPhone, '+923001234567');
  assert.equal(out.commitments.length, 1);
  assert.equal(out.commitments[0].requestId, otherRid);
  assert.equal(out.donations.length, 1);
  assert.equal(out.donations[0].pointsEarned, 50);
  // Other user's data is not included.
  assert.ok(!JSON.stringify(out).includes(other.email));
  await rejects(call('exportMyData', { extra: 1 }, me), 'invalid-argument');
});

test('deleteAccount anonymises requests, withdraws commitments and deletes the user', async () => {
  const me = await makeUser('del');
  const requester = await makeUser('del-req');
  const donor = await makeUser('del-donor');

  const openRid = await makeRequest(me);
  const doneRid = await makeRequest(me, { status: 'fulfilled', unitsFulfilled: 1 });
  // A donor committed to my open request.
  await db.doc(`blood_requests/${openRid}/commitments/${donor.uid}`).set({
    requestId: openRid,
    donorId: donor.uid,
    status: 'accepted',
    updatedAt: Timestamp.now(),
  });
  await db.doc(`blood_requests/${openRid}`).update({ status: 'accepted' });
  await db.doc(`users/${donor.uid}`).update({ activeCommitmentRequestId: openRid });
  // I committed to someone else's request.
  const theirRid = await makeRequest(requester);
  await db.doc(`blood_requests/${theirRid}/commitments/${me.uid}`).set({
    requestId: theirRid,
    donorId: me.uid,
    status: 'agreed',
    updatedAt: Timestamp.now(),
  });
  await db.doc(`blood_requests/${theirRid}`).update({ status: 'accepted' });
  await db.doc(`devices/${me.uid}`).set({ tokens: ['t1'], updatedAt: Timestamp.now() });
  await db.collection('notifications').add({ userId: me.uid, title: 't', body: 'b', type: 'new_request', data: {}, read: false, createdAt: Timestamp.now() });

  await rejects(call('deleteAccount', {}, me), 'invalid-argument');
  await rejects(call('deleteAccount', { confirm: 'delete' }, me), 'invalid-argument');
  await rejects(call('deleteAccount', { confirm: 'DELETE' }), 'unauthenticated');

  const res = await call<{ requestsClosed: number; commitmentsWithdrawn: number }>('deleteAccount', { confirm: 'DELETE' }, me);
  assert.deepEqual(res, { requestsClosed: 1, commitmentsWithdrawn: 1 });

  // Own requests anonymised; open one cancelled; contact details gone.
  const open = (await get(`blood_requests/${openRid}`))!;
  assert.equal(open.requesterName, 'Deleted user');
  assert.equal(open.status, 'cancelled');
  assert.equal(await get(`blood_requests/${openRid}/private/details`), undefined);
  const done = (await get(`blood_requests/${doneRid}`))!;
  assert.equal(done.requesterName, 'Deleted user');
  assert.equal(done.status, 'fulfilled');
  // Donor on my request released.
  assert.equal((await get(`blood_requests/${openRid}/commitments/${donor.uid}`))!.status, 'released');
  assert.equal((await get(`users/${donor.uid}`))!.activeCommitmentRequestId, null);
  // My commitment withdrawn, their request back to pending, requester notified.
  assert.equal((await get(`blood_requests/${theirRid}/commitments/${me.uid}`))!.status, 'withdrawn');
  assert.equal((await get(`blood_requests/${theirRid}`))!.status, 'pending');
  const n = await db.collection('notifications').where('userId', '==', requester.uid).where('type', '==', 'donor_withdrew').get();
  assert.equal(n.size, 1);

  // Personal docs deleted.
  assert.equal(await get(`users/${me.uid}`), undefined);
  assert.equal(await get(`users/${me.uid}/private/contact`), undefined);
  assert.equal(await get(`devices/${me.uid}`), undefined);
  assert.equal((await db.collection('notifications').where('userId', '==', me.uid).get()).size, 0);
  // Audit log.
  const logs = await db.collection('audit_logs').where('targetId', '==', me.uid).get();
  assert.equal(logs.size, 1);
  assert.equal(logs.docs[0].get('action'), 'delete_account');
  // Auth user gone.
  await assert.rejects(getAuth().getUser(me.uid));
});

test('deleteAccount refuses suspended accounts', async () => {
  const me = await makeUser('del-susp', { accountStatus: 'suspended' });
  await rejects(call('deleteAccount', { confirm: 'DELETE' }, me), 'permission-denied');
  assert.ok(await get(`users/${me.uid}`));
});
