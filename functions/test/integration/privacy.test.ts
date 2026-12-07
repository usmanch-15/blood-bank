/**
 * v5 privacy hardening (DATA_CONTRACT "v5 — Privacy hardening") against the
 * Auth + Firestore + Functions emulators (Storage checks run when the Storage
 * emulator is also running).
 * Run from functions/: `npm run test:integration`.
 */
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getFirestore, Timestamp, Firestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';

const PROJECT = 'demo-bloodconnect';
const FN_HOST = process.env.FUNCTIONS_EMULATOR_HOST_TEST ?? '127.0.0.1:5001';
const AUTH_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099';
const REGION = 'asia-south1';

let db: Firestore;
const run = Math.random().toString(36).slice(2, 8);

before(() => {
  if (!process.env.FIRESTORE_EMULATOR_HOST) throw new Error('Run inside firebase emulators:exec');
  if (getApps().length === 0) initializeApp({ projectId: PROJECT, storageBucket: `${PROJECT}.appspot.com` });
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


const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function waitFor<T>(fn: () => Promise<T | null | undefined | false>, ms = 15_000): Promise<T> {
  const end = Date.now() + ms;
  for (;;) {
    const v = await fn();
    if (v) return v;
    if (Date.now() > end) throw new Error('timed out waiting');
    await sleep(200);
  }
}
const auditCount = async (actorId: string, action: string) =>
  (await db.collection('audit_logs').where('actorId', '==', actorId).where('action', '==', action).get()).size;
const PII_KEYS = ['patientName', 'patientAge', 'patientGender', 'notes', 'requesterName', 'requesterId', 'hospitalAddress', 'hospitalLat', 'hospitalLng', 'contactPhone'];

// ----------------------------------------------------------- request preview

test('getRequestPreview returns a redacted preview (no patient details, no exact location)', async () => {
  const requester = await makeUser('pv-req');
  const donor = await makeUser('pv-don', { bloodGroup: 'O-', approxLat: 31.5, approxLng: 74.3 });
  const rid = await makeRequest(requester, { notes: 'Ward 7, bed 3', hospitalAddress: 'Hospital Rd, Lahore' });
  const pv = await call<Record<string, unknown>>('getRequestPreview', { requestId: rid }, donor);
  for (const k of PII_KEYS) assert.equal(k in pv, false, `preview leaks ${k}`);
  assert.equal(pv.bloodGroup, 'A+');
  assert.equal(pv.hospitalName, 'Mayo Hospital');
  assert.equal(pv.area, 'Lahore');
  assert.equal(pv.unitsNeeded, 1);
  assert.equal(typeof pv.distanceKm, 'number');
  assert.equal((pv.distanceKm as number) % 0.5, 0);
  assert.equal(pv.canAccept, true);
  assert.equal(pv.invited, false);
  assert.equal(pv.myCommitmentStatus, null);
  assert.ok(typeof pv.requiredBy === 'string');
  // Explicit (rounded server-side) location is accepted too.
  const pv2 = await call<Record<string, unknown>>('getRequestPreview', { requestId: rid, lat: 31.5204, lng: 74.3587 }, donor);
  assert.equal(pv2.distanceKm, 0.5);

  // Not visible to strangers while under admin review; requester still sees it.
  const pending = await makeRequest(requester, { urgency: 'critical', reviewStatus: 'pending_review' });
  await rejects(call('getRequestPreview', { requestId: pending }, donor), 'not-found');
  const own = await call<Record<string, unknown>>('getRequestPreview', { requestId: pending }, requester);
  assert.equal(own.canAccept, false);
  await rejects(call('getRequestPreview', { requestId: 'nope' }, donor), 'not-found');
  await rejects(call('getRequestPreview', { requestId: rid }), 'unauthenticated');
});

// ------------------------------------------------------------- submitReport

test('submitReport creates reports server-side, max 10 per hour', async () => {
  const me = await makeUser('rep');
  const target = await makeUser('rep-target');
  const first = await call<{ reportId: string; created: boolean }>('submitReport', {
    reportType: 'fraud', description: 'Asked for money', reportedUserId: target.uid, reportId: `rep-${run}`,
  }, me);
  assert.equal(first.created, true);
  const doc = await get(`misuse_reports/${first.reportId}`);
  assert.equal(doc?.reporterId, me.uid);
  assert.equal(doc?.status, 'pending');
  assert.equal(doc?.reportedUserId, target.uid);
  // Idempotent retry: not counted again.
  const retry = await call<{ created: boolean }>('submitReport', { reportType: 'fraud', description: 'Asked for money', reportId: `rep-${run}` }, me);
  assert.equal(retry.created, false);
  for (let i = 1; i < 10; i++) await call('submitReport', { reportType: 'other', description: `r${i}` }, me);
  await rejects(call('submitReport', { reportType: 'other', description: 'eleventh' }, me), 'resource-exhausted');
  await rejects(call('submitReport', { reportType: 'nope', description: 'x' }, target), 'invalid-argument');
  await rejects(call('submitReport', { reportType: 'other', description: 'x', reportedUserId: target.uid }, target), 'invalid-argument');
  await rejects(call('submitReport', { reportType: 'other', description: 'x', status: 'resolved' }, target), 'invalid-argument');
});

// --------------------------------------------------------------- admin users

test('adminGetUserContact returns contact and writes an audit entry', async () => {
  const admin = await makeUser('ct-adm', { role: 'admin' });
  const user = await makeUser('ct-user');
  await rejects(call('adminGetUserContact', { uid: user.uid }, user), 'permission-denied');
  const out = await call<{ contact: Record<string, unknown> | null }>('adminGetUserContact', { uid: user.uid, reason: 'fraud report' }, admin);
  assert.equal(out.contact?.phone, '+923001234567');
  assert.equal(out.contact?.phoneVerified, false);
  assert.equal(await auditCount(admin.uid, 'view_user_contact'), 1);
  const none = await makeUser('ct-none');
  await db.doc(`users/${none.uid}/private/contact`).delete();
  assert.equal((await call<{ contact: unknown }>('adminGetUserContact', { uid: none.uid }, admin)).contact, null);
  assert.equal(await auditCount(admin.uid, 'view_user_contact'), 2);
});

test('adminUpdateUser edits profile fields with an audit trail', async () => {
  const admin = await makeUser('up-adm', { role: 'admin' });
  const user = await makeUser('up-user');
  await rejects(call('adminUpdateUser', { uid: user.uid, changes: { name: 'X' } }, user), 'permission-denied');
  await call('adminUpdateUser', { uid: user.uid, changes: { name: 'Fixed Name', bloodGroup: 'B+', city: 'Karachi', isAvailable: false }, note: 'typo' }, admin);
  const u = await get(`users/${user.uid}`);
  assert.equal(u?.name, 'Fixed Name');
  assert.equal(u?.bloodGroup, 'B+');
  assert.equal(u?.city, 'Karachi');
  assert.equal(u?.isAvailable, false);
  const logs = await db.collection('audit_logs').where('actorId', '==', admin.uid).where('action', '==', 'admin_update_user').get();
  assert.equal(logs.size, 1);
  assert.equal(logs.docs[0].get('before').name, 'up-user');
  assert.equal(logs.docs[0].get('after').name, 'Fixed Name');
  await rejects(call('adminUpdateUser', { uid: user.uid, changes: { role: 'admin' } }, admin), 'invalid-argument');
  await rejects(call('adminUpdateUser', { uid: user.uid, changes: { rewardPoints: 5 } }, admin), 'invalid-argument');
  await rejects(call('adminUpdateUser', { uid: user.uid, changes: { bloodGroup: 'Z' } }, admin), 'invalid-argument');
  await rejects(call('adminUpdateUser', { uid: user.uid, changes: {} }, admin), 'invalid-argument');
  await rejects(call('adminUpdateUser', { uid: 'missing-user', changes: { name: 'x' } }, admin), 'not-found');
});

// ------------------------------------------------------------ public profile

test('public_profiles mirror users (public fields only) and are deleted with the user', async () => {
  const u = await makeUser('pp');
  const p = await waitFor(async () => (await db.doc(`public_profiles/${u.uid}`).get()).data());
  assert.deepEqual(Object.keys(p).sort(), ['bloodGroup', 'isDonor', 'name', 'profileImageUrl', 'updatedAt', 'verified']);
  assert.equal(p.name, 'pp');
  await db.doc(`users/${u.uid}`).update({ name: 'pp2', verificationStatus: 'verified' });
  await waitFor(async () => {
    const d = (await db.doc(`public_profiles/${u.uid}`).get()).data();
    return d?.name === 'pp2' && d?.verified === true;
  });
  await db.doc(`users/${u.uid}`).delete();
  await waitFor(async () => !(await db.doc(`public_profiles/${u.uid}`).get()).exists);

  const admin = await makeUser('pp-adm', { role: 'admin' });
  const out = await call<{ written: number }>('adminBackfillPublicProfiles', {}, admin);
  assert.ok(out.written >= 1);
});

// ------------------------------------------------------------------ deletion

async function seedPersonalData(u: TestUser, other: TestUser) {
  const conv = `conv-${u.uid}`;
  await db.doc(`conversations/${conv}`).set({
    participants: [u.uid, other.uid],
    participantNames: { [u.uid]: 'Real', [other.uid]: 'Other' },
    sharedPhones: { [u.uid]: '+923001234567' },
    closed: false,
  });
  await db.doc(`conversations/${conv}/messages/m1`).set({ senderId: u.uid, type: 'phone_share', text: '+923001234567', createdAt: Timestamp.now() });
  await db.doc(`conversations/${conv}/messages/m2`).set({ senderId: u.uid, type: 'text', text: 'hello', createdAt: Timestamp.now() });
  await db.doc(`conversations/${conv}/messages/m3`).set({ senderId: u.uid, type: 'image', imagePath: `chat/${conv}/m3.jpg`, createdAt: Timestamp.now() });
  const vr = await db.collection('verification_requests').add({ userId: u.uid, filePaths: [`verification/${u.uid}/id.jpg`], status: 'pending' });
  await db.doc(`live_locations/r_${u.uid}`).set({ donorId: u.uid, requesterId: other.uid, lat: 31.5, lng: 74.3, active: true });
  await db.doc(`devices/${u.uid}`).set({ tokens: ['t'] });
  const storage = !!process.env.FIREBASE_STORAGE_EMULATOR_HOST;
  if (storage) {
    const bucket = getStorage().bucket();
    await bucket.file(`verification/${u.uid}/id.jpg`).save(Buffer.from([1, 2, 3]), { contentType: 'image/jpeg' });
    await bucket.file(`chat/${conv}/m3.jpg`).save(Buffer.from([1, 2, 3]), { contentType: 'image/jpeg' });
  }
  return { conv, vr: vr.id, storage };
}

async function assertPurged(u: TestUser, s: { conv: string; vr: string; storage: boolean }) {
  assert.equal((await db.doc(`verification_requests/${s.vr}`).get()).exists, false, 'verification doc kept');
  assert.equal((await db.doc(`live_locations/r_${u.uid}`).get()).exists, false, 'live location kept');
  assert.equal((await db.doc(`devices/${u.uid}`).get()).exists, false, 'device kept');
  assert.equal((await db.doc(`users/${u.uid}`).get()).exists, false, 'profile kept');
  const conv = await get(`conversations/${s.conv}`);
  assert.equal(conv?.closed, true);
  assert.equal(conv?.participantNames[u.uid], 'Deleted user');
  assert.equal(conv?.sharedPhones?.[u.uid], undefined);
  assert.equal((await db.doc(`conversations/${s.conv}/messages/m1`).get()).exists, false, 'phone message kept');
  assert.equal((await db.doc(`conversations/${s.conv}/messages/m3`).get()).exists, false, 'photo message kept');
  assert.equal((await db.doc(`conversations/${s.conv}/messages/m2`).get()).exists, true);
  await waitFor(async () => !(await db.doc(`public_profiles/${u.uid}`).get()).exists);
  if (s.storage) {
    const bucket = getStorage().bucket();
    assert.equal((await bucket.file(`verification/${u.uid}/id.jpg`).exists())[0], false, 'verification file kept');
    assert.equal((await bucket.file(`chat/${s.conv}/m3.jpg`).exists())[0], false, 'chat photo kept');
  }
}

test('deleteAccount removes verification evidence, chats, live locations, public profile', async () => {
  const me = await makeUser('purge-self');
  const other = await makeUser('purge-other');
  const seeded = await seedPersonalData(me, other);
  await call('deleteAccount', { confirm: 'DELETE' }, me);
  await assertPurged(me, seeded);
});

test('adminDeleteUser purges the same data and anonymises requests', async () => {
  const admin = await makeUser('purge-adm', { role: 'admin' });
  const victim = await makeUser('purge-victim');
  const other = await makeUser('purge-other2');
  const seeded = await seedPersonalData(victim, other);
  const rid = await makeRequest(victim);
  await call('adminDeleteUser', { uid: victim.uid, note: 'fraud' }, admin);
  await assertPurged(victim, seeded);
  const r = await get(`blood_requests/${rid}`);
  assert.equal(r?.requesterName, 'Deleted user');
  assert.equal(r?.status, 'cancelled');
  assert.equal((await db.doc(`blood_requests/${rid}/private/details`).get()).exists, false);
});

// --------------------------------------------------------- server mirrors

test('admin-confirmed donations are audit-logged; requester confirmations are not', async () => {
  const admin = await makeUser('dn-adm', { role: 'admin' });
  const requester = await makeUser('dn-req');
  const base = { donorId: 'd1', requesterId: requester.uid, requestId: 'rq', status: 'completed', donationDate: Timestamp.now() };
  await db.doc(`donations/rq_a_${run}`).set({ ...base, confirmedBy: admin.uid });
  await db.doc(`donations/rq_b_${run}`).set({ ...base, confirmedBy: requester.uid });
  await waitFor(async () => (await db.doc(`audit_logs/confirm_donation_rq_a_${run}`).get()).exists);
  await sleep(1500);
  assert.equal((await db.doc(`audit_logs/confirm_donation_rq_b_${run}`).get()).exists, false);
  assert.equal((await get(`audit_logs/confirm_donation_rq_a_${run}`))?.action, 'admin_confirm_donation');
});

test('SOS doc carries server-written responder counts for alerted donors', async () => {
  const requester = await makeUser('sos-req');
  const rid = await makeRequest(requester, { isSos: true });
  await db.doc(`sosRequests/${rid}`).set({ requesterId: requester.uid, requestId: rid, status: 'active', notifiedDonorIds: [] });
  await db.doc(`blood_requests/${rid}/commitments/d1`).set({ donorId: 'd1', requestId: rid, status: 'accepted' });
  await waitFor(async () => (await get(`sosRequests/${rid}`))?.responderCount === 1);
  await db.doc(`blood_requests/${rid}/commitments/d1`).update({ status: 'completed' });
  await waitFor(async () => {
    const s = await get(`sosRequests/${rid}`);
    return s?.responderCount === 0 && s?.completedCount === 1;
  });
});
