/**
 * Certificates, disputes and rewards (donations.ts, rewards.ts) against the Auth + Firestore + Functions
 * emulators. Run from functions/: `npm run test:integration`.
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
    shareLocation: false,
    approxLat: null,
    approxLng: null,
    city: 'Lahore',
    profileImageUrl: null,
    lastDonationDate: null,
    totalDonations: 0,
    rewardPoints: 0,
    accountStatus: 'active',
    verificationStatus: 'unverified',
    notificationPrefs: {},
    createdAt: Timestamp.now(),
    lastLoginAt: Timestamp.now(),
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
const auditCount = async (actorId: string, action: string) =>
  (await db.collection('audit_logs').where('actorId', '==', actorId).where('action', '==', action).get()).size;
const notesFor = async (uid: string, type: string) =>
  (await db.collection('notifications').where('userId', '==', uid).where('type', '==', type).get()).docs.map((d) => d.data());
async function makeDonation(donor: TestUser, requester: TestUser, extra: Record<string, unknown> = {}): Promise<string> {
  const rid = `r${Math.random().toString(36).slice(2, 10)}`;
  const id = `${rid}_${donor.uid}`;
  await db.doc(`donations/${id}`).set({
    donorId: donor.uid,
    donorName: 'Ali Khan',
    requesterId: requester.uid,
    requestId: rid,
    bloodGroup: 'O+',
    hospitalName: 'Mayo Hospital',
    donationDate: Timestamp.now(),
    pointsEarned: 50,
    status: 'completed',
    confirmedBy: requester.uid,
    createdAt: Timestamp.now(),
    ...extra,
  });
  return id;
}

const HTTP_BASE = `http://${FN_HOST}/${PROJECT}/${REGION}`;

// --------------------------------------------------------------------------

test('verifyCertificate returns only public fields; HTTP GET works; disputed is invalid', async () => {
  const donor = await makeUser('cert-d');
  const req = await makeUser('cert-r');
  const viewer = await makeUser('cert-v');
  const id = await makeDonation(donor, req);
  const r = await call<Record<string, unknown>>('verifyCertificate', { donationId: `BLOODBANK-CERT:${id}` }, viewer);
  assert.equal(r.valid, true);
  assert.deepEqual(Object.keys(r).sort(), ['bloodGroup', 'donationDate', 'donorFirstName', 'hospitalName', 'status', 'valid']);
  assert.equal(r.donorFirstName, 'Ali');
  assert.equal(r.hospitalName, 'Mayo Hospital');
  const json = JSON.stringify(r);
  for (const secret of [donor.uid, req.uid, 'Khan']) assert.ok(!json.includes(secret), `leaked ${secret}`);
  await rejects(call('verifyCertificate', { donationId: id }), 'unauthenticated');
  const missing = await call<Record<string, unknown>>('verifyCertificate', { donationId: 'nope_nope' }, viewer);
  assert.deepEqual(missing, { valid: false, reason: 'not_found' });

  const http = await fetch(`${HTTP_BASE}/verifyCertificateHttp?id=${encodeURIComponent('BLOODBANK-CERT:' + id)}`);
  assert.equal(http.status, 200);
  const hj = (await http.json()) as Record<string, unknown>;
  assert.equal(hj.valid, true);
  assert.ok(!JSON.stringify(hj).includes(donor.uid));

  await db.doc(`donations/${id}`).update({ status: 'disputed' });
  const d = await call<Record<string, unknown>>('verifyCertificate', { donationId: id }, viewer);
  assert.equal(d.valid, false);
  assert.equal(d.reason, 'disputed');
});

test('acknowledgeDonation: donor only, idempotent', async () => {
  const donor = await makeUser('ack-d');
  const req = await makeUser('ack-r');
  const id = await makeDonation(donor, req);
  await rejects(call('acknowledgeDonation', { donationId: id }, req), 'permission-denied');
  assert.deepEqual(await call('acknowledgeDonation', { donationId: id }, donor), { alreadyAcknowledged: false });
  assert.ok((await get(`donations/${id}`)).acknowledgedAt);
  assert.deepEqual(await call('acknowledgeDonation', { donationId: id }, donor), { alreadyAcknowledged: true });
  await rejects(call('acknowledgeDonation', { donationId: 'missing_x' }, donor), 'not-found');
});

test('disputeDonation creates a donation_dispute report, notifies admins, rate-limits 5/hour', async () => {
  const admin = await makeUser('disp-adm', { role: 'admin' });
  const donor = await makeUser('disp-d');
  const req = await makeUser('disp-r');
  const stranger = await makeUser('disp-x');
  const ids = await Promise.all(Array.from({ length: 6 }, () => makeDonation(donor, req)));

  await rejects(call('disputeDonation', { donationId: ids[0], reason: 'other' }, req), 'invalid-argument'); // details required
  await rejects(call('disputeDonation', { donationId: ids[0], reason: 'nope' }, req), 'invalid-argument');
  await rejects(call('disputeDonation', { donationId: ids[0], reason: 'wrong_details' }, stranger), 'permission-denied');

  const out = await call<{ reportId: string }>('disputeDonation', { donationId: ids[0], reason: 'blood_not_received', details: 'Never arrived' }, req);
  const d = await get(`donations/${ids[0]}`);
  assert.equal(d.status, 'disputed');
  assert.equal(d.disputeReportId, out.reportId);
  assert.equal(d.disputedByRole, 'requester');
  const rep = await get(`misuse_reports/${out.reportId}`);
  assert.equal(rep.reportType, 'donation_dispute');
  assert.equal(rep.donationId, ids[0]);
  assert.equal(rep.reportedUserId, donor.uid);
  assert.equal(rep.status, 'pending');
  assert.ok((await notesFor(admin.uid, 'donation_dispute')).length >= 1);
  assert.equal((await notesFor(donor.uid, 'donation_dispute')).length, 1);
  await rejects(call('disputeDonation', { donationId: ids[0], reason: 'wrong_details' }, donor), 'failed-precondition'); // already disputed

  // The rejected attempt above already counted for the donor; requester has used 1 of 5.
  for (const id of ids.slice(1, 5)) await call('disputeDonation', { donationId: id, reason: 'wrong_details' }, req);
  await rejects(call('disputeDonation', { donationId: ids[5], reason: 'wrong_details' }, req), 'resource-exhausted');
  assert.equal((await get(`donations/${ids[5]}`)).status, 'completed');
});

test('adminResolveDispute: cancel reverses points once (never below 0); completed keeps them', async () => {
  const admin = await makeUser('res-adm', { role: 'admin' });
  const donor = await makeUser('res-d', { rewardPoints: 30, lifetimePoints: 100, totalDonations: 2 });
  const req = await makeUser('res-r');
  const id = await makeDonation(donor, req);
  const { reportId } = await call<{ reportId: string }>('disputeDonation', { donationId: id, reason: 'did_not_happen' }, req);
  await rejects(call('adminResolveDispute', { donationId: id, outcome: 'cancelled', note: 'x' }, donor), 'permission-denied');
  await rejects(call('adminResolveDispute', { donationId: id, outcome: 'cancelled' }, admin), 'invalid-argument');
  const out = await call<Record<string, unknown>>('adminResolveDispute', { donationId: id, outcome: 'cancelled', note: 'No record at hospital' }, admin);
  assert.deepEqual(out, { status: 'cancelled', pointsReversed: 50 });
  let u = await get(`users/${donor.uid}`);
  assert.equal(u.rewardPoints, 0); // 30 − 50 floors at 0
  assert.equal(u.lifetimePoints, 50);
  assert.equal(u.totalDonations, 1);
  const d = await get(`donations/${id}`);
  assert.equal(d.status, 'cancelled');
  assert.equal(d.pointsReversed, true);
  assert.equal((await get(`misuse_reports/${reportId}`)).status, 'resolved');
  assert.equal(await auditCount(admin.uid, 'resolve_dispute'), 1);
  // Second resolve is refused and nothing is reversed again.
  await rejects(call('adminResolveDispute', { donationId: id, outcome: 'cancelled', note: 'again' }, admin), 'failed-precondition');
  await rejects(call('disputeDonation', { donationId: id, reason: 'wrong_details' }, donor), 'failed-precondition');
  u = await get(`users/${donor.uid}`);
  assert.equal(u.lifetimePoints, 50);
  assert.equal(u.totalDonations, 1);

  // Kept as completed: points untouched, cannot be disputed again.
  const donor2 = await makeUser('res-d2', { rewardPoints: 50, totalDonations: 1 });
  const id2 = await makeDonation(donor2, req);
  await call('disputeDonation', { donationId: id2, reason: 'wrong_details' }, donor2);
  assert.deepEqual(await call('adminResolveDispute', { donationId: id2, outcome: 'completed', note: 'Verified' }, admin), { status: 'completed', pointsReversed: 0 });
  const u2 = await get(`users/${donor2.uid}`);
  assert.equal(u2.rewardPoints, 50);
  assert.equal(u2.totalDonations, 1);
  assert.equal((await get(`donations/${id2}`)).status, 'completed');
  await rejects(call('disputeDonation', { donationId: id2, reason: 'wrong_details' }, req), 'failed-precondition');
});

test('confirmDonation increments lifetimePoints (pre-v4 users start from rewardPoints)', async () => {
  const donor = await makeUser('lt-d', { rewardPoints: 300 });
  const req = await makeUser('lt-r');
  const rid = await makeRequest(req);
  await db.doc(`blood_requests/${rid}/commitments/${donor.uid}`).set({
    requestId: rid, requesterId: req.uid, donorId: donor.uid, donorName: 'lt-d', status: 'awaiting_confirmation', updatedAt: Timestamp.now(),
  });
  await call('confirmDonation', { requestId: rid, donorId: donor.uid }, req);
  const u = await get(`users/${donor.uid}`);
  assert.equal(u.rewardPoints, 350);
  assert.equal(u.lifetimePoints, 350);
});

test('rewards: admin catalog, redeem keeps tier, insufficient/stock/inactive rejected, cancel refunds', async () => {
  const admin = await makeUser('rw-adm', { role: 'admin' });
  const donor = await makeUser('rw-d', { rewardPoints: 1200 }); // pre-v4: no lifetimePoints
  const poor = await makeUser('rw-p', { rewardPoints: 100, lifetimePoints: 100 });

  await rejects(call('manageRewardItem', { action: 'create', item: { title: 'Mug', costPoints: 500 } }, donor), 'permission-denied');
  await rejects(call('manageRewardItem', { action: 'create', item: { title: '', costPoints: 500 } }, admin), 'invalid-argument');
  const { itemId } = await call<{ itemId: string }>('manageRewardItem', { action: 'create', item: { title: 'Mug', titleUr: 'مگ', costPoints: 500, stock: 2, active: true } }, admin);
  const { itemId: hidden } = await call<{ itemId: string }>('manageRewardItem', { action: 'create', item: { title: 'Hidden', costPoints: 10, active: false } }, admin);
  assert.equal(await auditCount(admin.uid, 'create_reward_item'), 2);

  await rejects(call('redeemReward', { itemId }, poor), 'failed-precondition');
  await rejects(call('redeemReward', { itemId: hidden }, donor), 'failed-precondition');
  await rejects(call('redeemReward', { itemId: 'missing' }, donor), 'failed-precondition');
  assert.equal((await get(`users/${poor.uid}`)).rewardPoints, 100);

  const r1 = await call<{ redemptionId: string; rewardPoints: number }>('redeemReward', { itemId }, donor);
  assert.equal(r1.rewardPoints, 700);
  let u = await get(`users/${donor.uid}`);
  assert.equal(u.rewardPoints, 700);
  assert.equal(u.lifetimePoints, 1200); // tier basis kept (Silver)
  assert.equal((await get(`reward_items/${itemId}`)).stock, 1);
  const red = await get(`redemptions/${r1.redemptionId}`);
  assert.equal(red.status, 'pending');
  assert.equal(red.userId, donor.uid);
  assert.equal(red.costPoints, 500);
  assert.equal(red.title, 'Mug');

  await call('redeemReward', { itemId }, donor);
  assert.equal((await get(`reward_items/${itemId}`)).stock, 0);
  // Out of stock (donor still has 200 points but item costs 500 anyway; give more points to isolate stock).
  await db.doc(`users/${donor.uid}`).update({ rewardPoints: 5000 });
  await rejects(call('redeemReward', { itemId }, donor), 'failed-precondition');
  await db.doc(`users/${donor.uid}`).update({ rewardPoints: 200 });

  // Cancel refunds points and stock, once.
  await rejects(call('adminUpdateRedemption', { redemptionId: r1.redemptionId, status: 'cancelled' }, donor), 'permission-denied');
  assert.deepEqual(await call('adminUpdateRedemption', { redemptionId: r1.redemptionId, status: 'cancelled', note: 'Out of mugs' }, admin), { status: 'cancelled', refunded: 500 });
  u = await get(`users/${donor.uid}`);
  assert.equal(u.rewardPoints, 700);
  assert.equal(u.lifetimePoints, 1200);
  assert.equal((await get(`reward_items/${itemId}`)).stock, 1);
  await rejects(call('adminUpdateRedemption', { redemptionId: r1.redemptionId, status: 'fulfilled' }, admin), 'failed-precondition');
  assert.equal((await notesFor(donor.uid, 'redemption_update')).length, 1);

  // Fulfil: no refund.
  const r3 = await call<{ redemptionId: string }>('redeemReward', { itemId }, donor);
  assert.deepEqual(await call('adminUpdateRedemption', { redemptionId: r3.redemptionId, status: 'fulfilled' }, admin), { status: 'fulfilled', refunded: 0 });
  assert.equal((await get(`users/${donor.uid}`)).rewardPoints, 200);

  // Update + delete.
  await call('manageRewardItem', { action: 'update', itemId, item: { title: 'Big mug', costPoints: 600, stock: null, active: true } }, admin);
  assert.equal((await get(`reward_items/${itemId}`)).stock, null);
  await call('manageRewardItem', { action: 'delete', itemId }, admin);
  assert.equal((await db.doc(`reward_items/${itemId}`).get()).exists, false);
  await rejects(call('manageRewardItem', { action: 'delete', itemId }, admin), 'not-found');
});
