/**
 * Admin panel callables (adminPanel.ts) against the Auth + Firestore + Functions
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

// --------------------------------------------------------------------------

test('admin callables reject non-admins and unauthenticated callers', async () => {
  const user = await makeUser('plain');
  for (const [name, data] of [
    ['adminAnalytics', {}],
    ['adminSetUserStatus', { uid: user.uid, status: 'suspended' }],
    ['sendBroadcast', { title: 't', body: 'b', audience: 'all' }],
    ['exportPage', { collection: 'users' }],
    ['manageAwarenessBanner', { action: 'create', banner: { titleEn: 't', bodyEn: 'b' } }],
    ['reviewVerification', { verificationId: 'x', decision: 'approve', note: 'n' }],
  ] as const) {
    await rejects(call(name, data, user), 'permission-denied');
  }
  await rejects(call('adminAnalytics', {}), 'unauthenticated');
  // A suspended admin is refused too.
  const susp = await makeUser('suspadmin', { role: 'admin', accountStatus: 'suspended' });
  await rejects(call('adminAnalytics', {}, susp), 'permission-denied');
});

test('adminAnalytics returns totals, caches for 5 minutes, audits', async () => {
  const admin = await makeUser('adm-an', { role: 'admin' });
  const r = await makeUser('an-req');
  await makeRequest(r, { bloodGroup: 'B-' });
  const a = await call<Record<string, any>>('adminAnalytics', { bloodGroup: 'B-', refresh: true }, admin);
  assert.equal(a.cached, false);
  assert.ok(a.totals.users >= 2);
  assert.ok(a.totals.requests >= 1);
  assert.ok(a.requestsByBloodGroup['B-'] >= 1);
  assert.equal(a.requestsByBloodGroup['A+'], 0);
  assert.ok(typeof a.donors.total === 'number');
  const b = await call<Record<string, any>>('adminAnalytics', { bloodGroup: 'B-', from: a.range.from, to: a.range.to }, admin);
  assert.equal(b.cached, true);
  assert.ok(await auditCount(admin.uid, 'view_analytics') >= 1);
  await rejects(call('adminAnalytics', { bloodGroup: 'Z+' }, admin), 'invalid-argument');
  await rejects(call('adminAnalytics', { from: 'bad' }, admin), 'invalid-argument');
});

test('adminSetUserStatus suspends/activates (not self, not admins)', async () => {
  const admin = await makeUser('adm-st', { role: 'admin' });
  const other = await makeUser('target');
  const otherAdmin = await makeUser('adm2', { role: 'admin' });
  await call('adminSetUserStatus', { uid: other.uid, status: 'suspended', note: 'spam' }, admin);
  assert.equal((await get(`users/${other.uid}`)).accountStatus, 'suspended');
  await rejects(call('acceptRequest', { requestId: 'abc' }, other), 'permission-denied');
  await call('adminSetUserStatus', { uid: other.uid, status: 'active' }, admin);
  assert.equal((await get(`users/${other.uid}`)).accountStatus, 'active');
  await rejects(call('adminSetUserStatus', { uid: admin.uid, status: 'suspended' }, admin), 'failed-precondition');
  await rejects(call('adminSetUserStatus', { uid: otherAdmin.uid, status: 'suspended' }, admin), 'failed-precondition');
  assert.equal(await auditCount(admin.uid, 'set_user_status'), 2);
});

test('adminDeleteUser removes docs, cancels open requests, audits', async () => {
  const admin = await makeUser('adm-del', { role: 'admin' });
  const victim = await makeUser('victim');
  const rid = await makeRequest(victim);
  await db.doc(`users/${victim.uid}/private/contact`).set({ phone: '+923001234567' });
  await rejects(call('adminDeleteUser', { uid: victim.uid }, admin), 'invalid-argument'); // note required
  const out = await call<{ requestsCancelled: number }>('adminDeleteUser', { uid: victim.uid, note: 'fraud' }, admin);
  assert.equal(out.requestsCancelled, 1);
  assert.equal((await db.doc(`users/${victim.uid}`).get()).exists, false);
  assert.equal((await db.doc(`users/${victim.uid}/private/contact`).get()).exists, false);
  assert.equal((await get(`blood_requests/${rid}`)).status, 'cancelled');
  assert.equal(await auditCount(admin.uid, 'admin_delete_user'), 1);
  await rejects(call('adminDeleteUser', { uid: admin.uid, note: 'x' }, admin), 'failed-precondition');
});

test('emergency review clarification → requester reply → pending_review', async () => {
  const admin = await makeUser('adm-cl', { role: 'admin' });
  const req = await makeUser('cl-req');
  const stranger = await makeUser('cl-x');
  const rid = await makeRequest(req, { urgency: 'critical', reviewStatus: 'pending_review' });
  await call('reviewEmergencyRequest', { requestId: rid, decision: 'clarification', note: 'Which ward?' }, admin);
  assert.equal((await get(`blood_requests/${rid}`)).reviewStatus, 'clarification');
  await rejects(call('replyEmergencyClarification', { requestId: rid, note: 'Ward 3' }, stranger), 'permission-denied');
  await call('replyEmergencyClarification', { requestId: rid, note: 'Ward 3' }, req);
  const r = await get(`blood_requests/${rid}`);
  assert.equal(r.reviewStatus, 'pending_review');
  assert.equal(r.clarificationReply, 'Ward 3');
  await rejects(call('replyEmergencyClarification', { requestId: rid, note: 'again' }, req), 'failed-precondition');
});

test('adminRequestAction close/cancel open requests only', async () => {
  const admin = await makeUser('adm-ra', { role: 'admin' });
  const req = await makeUser('ra-req');
  const r1 = await makeRequest(req);
  const r2 = await makeRequest(req);
  await call('adminRequestAction', { requestId: r1, action: 'close', note: 'Fulfilled by hospital' }, admin);
  await call('adminRequestAction', { requestId: r2, action: 'cancel', note: 'Duplicate' }, admin);
  assert.equal((await get(`blood_requests/${r1}`)).status, 'fulfilled');
  assert.equal((await get(`blood_requests/${r2}`)).status, 'cancelled');
  await rejects(call('adminRequestAction', { requestId: r1, action: 'cancel', note: 'x' }, admin), 'failed-precondition');
  assert.ok((await notesFor(req.uid, 'request_review')).length >= 2);
});

test('verification submit → more info → resubmit → approve → revoke', async () => {
  const admin = await makeUser('adm-ver', { role: 'admin' });
  const donor = await makeUser('ver-donor');
  await rejects(
    call('submitVerification', { documentType: 'cnic', filePaths: ['verification/someone/x.jpg'] }, donor),
    'invalid-argument',
  );
  const s1 = await call<{ verificationId: string }>('submitVerification', { documentType: 'cnic', filePaths: [`verification/${donor.uid}/cnic.jpg`] }, donor);
  assert.equal((await get(`users/${donor.uid}`)).verificationStatus, 'pending');
  assert.equal((await get(`verification_requests/${s1.verificationId}`)).status, 'pending');
  await rejects(call('submitVerification', { documentType: 'cnic', filePaths: [`verification/${donor.uid}/b.jpg`] }, donor), 'failed-precondition');

  await call('reviewVerification', { verificationId: s1.verificationId, decision: 'more_info_needed', note: 'Blurry' }, admin);
  assert.equal((await get(`users/${donor.uid}`)).verificationStatus, 'unverified');
  await rejects(call('reviewVerification', { verificationId: s1.verificationId, decision: 'approve', note: 'x' }, admin), 'failed-precondition');

  const s2 = await call<{ verificationId: string }>('submitVerification', { documentType: 'donor_card', filePaths: [`verification/${donor.uid}/card.pdf`], note: 'clear' }, donor);
  await call('reviewVerification', { verificationId: s2.verificationId, decision: 'approve', note: 'Looks good' }, admin);
  assert.equal((await get(`users/${donor.uid}`)).verificationStatus, 'verified');
  assert.equal((await get(`verification_requests/${s2.verificationId}`)).status, 'approved');
  assert.ok((await notesFor(donor.uid, 'verification_update')).length >= 2);

  await call('revokeVerification', { uid: donor.uid, note: 'Fake card' }, admin);
  assert.equal((await get(`users/${donor.uid}`)).verificationStatus, 'revoked');
  assert.equal((await get(`verification_requests/${s2.verificationId}`)).status, 'revoked');
  await rejects(call('revokeVerification', { uid: donor.uid, note: 'again' }, admin), 'failed-precondition');
  assert.equal(await auditCount(admin.uid, 'review_verification'), 2);
});

test('adminUpdateReport changes status with note and notifies reporter', async () => {
  const admin = await makeUser('adm-rep', { role: 'admin' });
  const reporter = await makeUser('reporter');
  const ref = await db.collection('misuse_reports').add({
    reporterId: reporter.uid, reportType: 'fraud', title: 't', description: 'd', status: 'pending', createdAt: Timestamp.now(),
  });
  await rejects(call('adminUpdateReport', { reportId: ref.id, status: 'closed', note: 'x' }, admin), 'invalid-argument');
  await call('adminUpdateReport', { reportId: ref.id, status: 'resolved', note: 'User warned' }, admin);
  const r = await get(`misuse_reports/${ref.id}`);
  assert.equal(r.status, 'resolved');
  assert.equal(r.adminNotes, 'User warned');
  assert.ok(r.resolvedAt);
  assert.equal((await notesFor(reporter.uid, 'report_update')).length, 1);
});

test('sendBroadcast fans out to audience and respects announcements pref', async () => {
  const admin = await makeUser('adm-bc', { role: 'admin' });
  const donor = await makeUser('bc-donor', { isDonor: true, isReceiver: false });
  const receiver = await makeUser('bc-recv', { isDonor: false, isReceiver: true });
  const muted = await makeUser('bc-muted', { isDonor: true, notificationPrefs: { announcements: false } });
  const tag = `drive-${run}-${Math.random()}`;
  const out = await call<{ broadcastId: string; recipientCount: number }>('sendBroadcast', { title: 'Blood drive', body: tag, audience: 'donors' }, admin);
  const bc = await get(`broadcasts/${out.broadcastId}`);
  assert.equal(bc.status, 'sent');
  assert.equal(bc.recipientCount, out.recipientCount);
  const has = async (u: TestUser) => (await notesFor(u.uid, 'admin_broadcast')).some((n) => n.body === tag);
  assert.equal(await has(donor), true);
  assert.equal(await has(receiver), false);
  assert.equal(await has(muted), false);
  await rejects(call('sendBroadcast', { title: 't', body: 'b', audience: 'admins' }, admin), 'invalid-argument');
});

test('awareness banners CRUD + view/click counted once per user per day', async () => {
  const admin = await makeUser('adm-ban', { role: 'admin' });
  const donor = await makeUser('ban-donor');
  await rejects(call('manageAwarenessBanner', { action: 'create', banner: { titleEn: '', bodyEn: 'b' } }, admin), 'invalid-argument');
  const { bannerId } = await call<{ bannerId: string }>('manageAwarenessBanner', {
    action: 'create',
    banner: { titleEn: 'Donate', titleUr: 'عطیہ', bodyEn: 'Save lives', bodyUr: 'زندگی بچائیں', priority: 90 },
  }, admin);
  let b = await get(`awareness_banners/${bannerId}`);
  assert.equal(b.priority, 90);
  assert.equal(b.viewCount, 0);
  assert.equal((await call<{ counted: boolean }>('recordBannerEvent', { bannerId, event: 'view' }, donor)).counted, true);
  assert.equal((await call<{ counted: boolean }>('recordBannerEvent', { bannerId, event: 'view' }, donor)).counted, false);
  await call('recordBannerEvent', { bannerId, event: 'click' }, donor);
  b = await get(`awareness_banners/${bannerId}`);
  assert.equal(b.viewCount, 1);
  assert.equal(b.clickCount, 1);
  await call('manageAwarenessBanner', { action: 'update', bannerId, banner: { titleEn: 'Donate now', bodyEn: 'Save lives', active: false } }, admin);
  b = await get(`awareness_banners/${bannerId}`);
  assert.equal(b.titleEn, 'Donate now');
  assert.equal(b.active, false);
  assert.equal((await call<{ counted: boolean }>('recordBannerEvent', { bannerId, event: 'click' }, donor)).counted, false);
  await call('manageAwarenessBanner', { action: 'delete', bannerId }, admin);
  assert.equal((await db.doc(`awareness_banners/${bannerId}`).get()).exists, false);
  assert.equal(await auditCount(admin.uid, 'create_banner'), 1);
});

test('exportPage returns allowlisted rows without private fields', async () => {
  const admin = await makeUser('adm-exp', { role: 'admin' });
  await makeUser('exp-legacy', { phoneNumber: '03001234567', approxLat: 31.5 });
  const out = await call<{ rows: Record<string, unknown>[]; count: number; nextCursor: string | null }>('exportPage', { collection: 'users' }, admin);
  assert.ok(out.count >= 2);
  assert.equal(out.rows.length, out.count);
  for (const r of out.rows) {
    assert.equal('phoneNumber' in r, false);
    assert.equal('approxLat' in r, false);
    assert.equal('notificationPrefs' in r, false);
    assert.ok(typeof r.id === 'string');
  }
  await rejects(call('exportPage', { collection: 'rate_limits' }, admin), 'invalid-argument');
  await rejects(call('exportPage', { collection: 'notifications' }, admin), 'invalid-argument');
  assert.ok(await auditCount(admin.uid, 'export_page') >= 1);
});
