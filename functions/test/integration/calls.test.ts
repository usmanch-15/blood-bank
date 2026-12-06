/**
 * Voice calls + pre-accept chat (DATA_CONTRACT v4) against Auth + Firestore + Functions emulators.
 * Run from functions/: `npm run test:integration`.
 * Agora secrets come from functions/.secret.local (fake values, emulator only).
 * Rules are covered by firebase_tests/calls.rules.test.mjs. Real audio (Agora)
 * cannot be exercised here: that needs an Agora project and two devices.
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

async function makeUser(label: string, extra: Record<string, unknown> = {}): Promise<TestUser> {
  const res = await fetch(`http://${AUTH_HOST}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `call-${label}-${run}-${Math.random().toString(36).slice(2, 6)}@test.dev`, password: 'Passw0rd!x', returnSecureToken: true }),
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


async function setup(label: string) {
  const requester = await makeUser(`${label}r`, { bloodGroup: 'A+' });
  const donor = await makeUser(`${label}d`, { bloodGroup: 'O+' });
  const rid = await makeRequest(requester);
  await call('acceptRequest', { requestId: rid }, donor);
  const cid = `${rid}_${donor.uid}`;
  const conv = await eventually(() => get(`conversations/${cid}`), (c) => c.closed === false, 'conversation created');
  return { requester, donor, rid, cid, conv };
}

// --------------------------------------------------------------------------

const notes = (uid: string, type: string) =>
  db.collection('notifications').where('userId', '==', uid).where('type', '==', type).get();

test('only the requester and committed donor may call; busy and token rules', async () => {
  const { requester, donor, rid } = await setup('k1');
  const stranger = await makeUser('k1x');

  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, stranger), 'permission-denied');
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: requester.uid }, requester), 'permission-denied');
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }), 'unauthenticated');

  const res = await call<{ callId: string; channel: string; status: string }>(
    'createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester);
  assert.equal(res.status, 'ringing');
  const s = await get(`callSessions/${res.callId}`);
  assert.equal(s.callerId, requester.uid);
  assert.equal(s.calleeId, donor.uid);
  assert.equal(s.requestId, rid);
  assert.equal(s.channel, res.channel);
  assert.equal(s.status, 'ringing');
  assert.equal(s.expiresAt.toMillis() - s.createdAt.toMillis(), 45_000);

  // busy: either side already in a ringing call
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: requester.uid }, donor), 'failed-precondition');
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester), 'failed-precondition');

  // tokens: participants only
  await rejects(call('getVoiceCallToken', { callId: res.callId }, stranger), 'permission-denied');
  const tok = await call<{ token: string; uid: number; channel: string; appId: string }>('getVoiceCallToken', { callId: res.callId }, requester);
  assert.ok(tok.token.length > 20);
  assert.equal(tok.channel, res.channel);
  assert.equal(tok.appId, '0123456789abcdef0123456789abcdef');
  const tok2 = await call<{ uid: number }>('getVoiceCallToken', { callId: res.callId }, donor);
  assert.notEqual(tok.uid, tok2.uid);
  const again = await call<{ uid: number }>('getVoiceCallToken', { callId: res.callId }, requester);
  assert.equal(again.uid, tok.uid, 'uid is deterministic');

  // accept: callee only; then end
  await rejects(call('updateVoiceCallSession', { callId: res.callId, action: 'accept' }, requester), 'permission-denied');
  await rejects(call('updateVoiceCallSession', { callId: res.callId, action: 'accept' }, stranger), 'permission-denied');
  assert.deepEqual(await call('updateVoiceCallSession', { callId: res.callId, action: 'accept' }, donor), { status: 'accepted' });
  assert.ok((await get(`callSessions/${res.callId}`)).acceptedAt);
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester), 'failed-precondition');
  assert.deepEqual(await call('updateVoiceCallSession', { callId: res.callId, action: 'end' }, requester), { status: 'ended' });
  const ended = await get(`callSessions/${res.callId}`);
  assert.equal(ended.endedBy, requester.uid);
  assert.equal(typeof ended.durationSec, 'number');
  // ended call: no more tokens, end is idempotent
  await rejects(call('getVoiceCallToken', { callId: res.callId }, requester), 'failed-precondition');
  assert.deepEqual(await call('updateVoiceCallSession', { callId: res.callId, action: 'end' }, donor), { status: 'ended' });

  // donor may call the requester back; requester declines
  const back = await call<{ callId: string }>('createVoiceCallSession', { requestId: rid, calleeId: requester.uid }, donor);
  assert.deepEqual(await call('updateVoiceCallSession', { callId: back.callId, action: 'reject' }, requester), { status: 'rejected' });
});

test('ringing past 45 s becomes missed and both sides get missed_call', async () => {
  const { requester, donor, rid } = await setup('k2');
  const { callId } = await call<{ callId: string }>('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester);
  await db.doc(`callSessions/${callId}`).update({ expiresAt: Timestamp.fromMillis(Date.now() - 1000) });
  await rejects(call('updateVoiceCallSession', { callId, action: 'accept' }, donor), 'failed-precondition');
  const s = await get(`callSessions/${callId}`);
  assert.equal(s.status, 'missed');
  const [toCallee, toCaller] = await Promise.all([notes(donor.uid, 'missed_call'), notes(requester.uid, 'missed_call')]);
  assert.equal(toCallee.size, 1);
  assert.equal(toCaller.size, 1);
  assert.equal(toCallee.docs[0].get('data').callId, callId);
  assert.match(toCallee.docs[0].get('body'), /missed a call/);
  // an expired ring no longer blocks new calls
  const next = await call<{ callId: string }>('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester);
  // caller hangs up while ringing → cancelled, callee gets a missed call
  assert.deepEqual(await call('updateVoiceCallSession', { callId: next.callId, action: 'end' }, requester), { status: 'cancelled' });
  assert.equal((await notes(donor.uid, 'missed_call')).size, 2);
  assert.equal((await notes(requester.uid, 'missed_call')).size, 1);
});

test('pre-accept chat: requester messages a compatible donor, calls, then accept converts it', async () => {
  const requester = await makeUser('k3r', { bloodGroup: 'A+' });
  const donor = await makeUser('k3d', { bloodGroup: 'O+' });
  const wrong = await makeUser('k3w', { bloodGroup: 'B+' });
  const stranger = await makeUser('k3x');
  const rid = await makeRequest(requester);
  const cid = `${rid}_${donor.uid}`;

  await rejects(call('startPreAcceptChat', { requestId: rid, donorId: donor.uid }, stranger), 'permission-denied');
  await rejects(call('startPreAcceptChat', { requestId: rid, donorId: donor.uid }, donor), 'permission-denied'); // not invited
  await rejects(call('startPreAcceptChat', { requestId: rid, donorId: wrong.uid }, requester), 'failed-precondition');
  // no chat yet → no call
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester), 'permission-denied');

  const r = await call<{ conversationId: string; created: boolean }>('startPreAcceptChat', { requestId: rid, donorId: donor.uid }, requester);
  assert.deepEqual(r, { conversationId: cid, created: true });
  const conv = await get(`conversations/${cid}`);
  assert.equal(conv.preAccept, true);
  assert.equal(conv.closed, false);
  assert.deepEqual(conv.participants, [requester.uid, donor.uid]);
  assert.equal(conv.participantNames[donor.uid], 'k3d');
  const sys = await db.collection(`conversations/${cid}/messages`).get();
  assert.equal(sys.size, 1);
  assert.equal(sys.docs[0].get('type'), 'system');
  assert.deepEqual(await call('startPreAcceptChat', { requestId: rid, donorId: donor.uid }, requester), { conversationId: cid, created: false });
  // donor can open it too once it exists
  assert.deepEqual(await call('startPreAcceptChat', { requestId: rid, donorId: donor.uid }, donor), { conversationId: cid, created: false });

  // calls are allowed in a pre-accept chat
  const c = await call<{ callId: string }>('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester);
  await call('updateVoiceCallSession', { callId: c.callId, action: 'reject' }, donor);

  // donor accepts → same conversation becomes a normal chat
  await call('acceptRequest', { requestId: rid }, donor);
  const after = await eventually(() => get(`conversations/${cid}`), (x) => x.preAccept === false, 'preAccept cleared');
  assert.equal(after.closed, false);
  await eventually(
    () => db.collection(`conversations/${cid}/messages`).get(),
    (s) => s.docs.some((d) => /accepted the request/.test(d.get('text'))),
    'accepted system message',
  );
});

test('pre-accept chat: invited donor may start it; declining makes it read-only; blocked chat cannot call', async () => {
  const requester = await makeUser('k4r', { bloodGroup: 'A+' });
  const donor = await makeUser('k4d', { bloodGroup: 'O+' });
  const rid = await makeRequest(requester);
  const cid = `${rid}_${donor.uid}`;
  await call('inviteDonor', { requestId: rid, donorId: donor.uid }, requester);
  assert.equal((await call<{ created: boolean }>('startPreAcceptChat', { requestId: rid, donorId: donor.uid }, donor)).created, true);

  await call('blockUser', { conversationId: cid }, donor);
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester), 'permission-denied');
  await call('unblockUser', { conversationId: cid }, donor);

  await call('declineRequest', { requestId: rid }, donor);
  const closed = await eventually(() => get(`conversations/${cid}`), (x) => x.closed === true, 'closed on decline');
  assert.equal(closed.closedReason, 'donor_declined');
  await rejects(call('createVoiceCallSession', { requestId: rid, calleeId: donor.uid }, requester), 'permission-denied');
});
