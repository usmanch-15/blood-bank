/**
 * Chat workflows (DATA_CONTRACT v3) against Auth + Firestore + Functions emulators.
 * Run from functions/: `npm run test:integration`.
 * Client message writes are simulated with the Admin SDK (rules are covered by
 * firebase_tests/chat.rules.test.mjs); triggers and callables run for real.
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
    body: JSON.stringify({ email: `chat-${label}-${run}-${Math.random().toString(36).slice(2, 6)}@test.dev`, password: 'Passw0rd!x', returnSecureToken: true }),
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

const sendText = (cid: string, sender: string, text: string) =>
  db.collection(`conversations/${cid}/messages`).add({ senderId: sender, type: 'text', text, createdAt: FieldValue.serverTimestamp() });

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

test('accept creates conversation; messages update preview, unread and notify', async () => {
  const { requester, donor, rid, cid, conv } = await setup('c1');
  assert.equal(conv.requestId, rid);
  assert.equal(conv.requesterId, requester.uid);
  assert.equal(conv.donorId, donor.uid);
  assert.deepEqual(conv.participants, [requester.uid, donor.uid]);
  assert.equal(conv.participantNames[requester.uid], 'Req Person');
  assert.equal(conv.participantNames[donor.uid], 'c1d');
  assert.equal(conv.requestBloodGroup, 'A+');
  assert.deepEqual(conv.blockedBy, []);

  await sendText(cid, donor.uid, 'On my way');
  const c = await eventually(() => get(`conversations/${cid}`), (x) => x.unread?.[requester.uid] === 1, 'unread=1');
  assert.equal(c.lastMessage, 'On my way');
  assert.equal(c.lastSenderId, donor.uid);
  assert.equal(c.unread[donor.uid], 0);

  const notes = await eventually(
    () => db.collection('notifications').where('userId', '==', requester.uid).where('type', '==', 'chat_message').get(),
    (s) => s.size === 1,
    'chat notification',
  );
  const n = notes.docs[0].data();
  assert.equal(n.data.conversationId, cid);
  assert.equal(n.data.requestId, rid);
  assert.equal(n.title, 'c1d');
  assert.equal(n.body, 'On my way');

  // mark read: unread reset, lastReadAt set, chat notification marked read
  await rejects(call('markConversationRead', { conversationId: cid }), 'unauthenticated');
  const stranger = await makeUser('c1x');
  await rejects(call('markConversationRead', { conversationId: cid }, stranger), 'permission-denied');
  await rejects(call('markConversationRead', { conversationId: 'nope_nope' }, requester), 'not-found');
  await rejects(call('markConversationRead', { conversationId: 'a/b' }, requester), 'invalid-argument');
  await call('markConversationRead', { conversationId: cid }, requester);
  const after = await get(`conversations/${cid}`);
  assert.equal(after.unread[requester.uid], 0);
  assert.ok(after.lastReadAt[requester.uid] instanceof Timestamp);
  assert.equal((await notes.docs[0].ref.get()).get('read'), true);
});

test('sharePhoneNumber posts a phone_share message once and records the number', async () => {
  const { requester, donor, cid } = await setup('c2');
  await rejects(call('sharePhoneNumber', { conversationId: cid }, donor), 'failed-precondition'); // no phone yet
  await db.doc(`users/${donor.uid}/private/contact`).set({ phone: '+923001112233', phoneVerified: false });
  const r1 = await call<{ shared: boolean }>('sharePhoneNumber', { conversationId: cid }, donor);
  assert.equal(r1.shared, true);
  const r2 = await call<{ shared: boolean }>('sharePhoneNumber', { conversationId: cid }, donor);
  assert.equal(r2.shared, false);
  const c = await eventually(() => get(`conversations/${cid}`), (x) => x.unread?.[requester.uid] === 1, 'unread after share');
  assert.equal(c.sharedPhones[donor.uid], '+923001112233');
  assert.equal(c.lastMessage, 'Shared a phone number');
  const msgs = await db.collection(`conversations/${cid}/messages`).where('type', '==', 'phone_share').get();
  assert.equal(msgs.size, 1);
  assert.equal(msgs.docs[0].get('text'), '+923001112233');
  assert.equal(msgs.docs[0].get('senderId'), donor.uid);
  const stranger = await makeUser('c2x');
  await db.doc(`users/${stranger.uid}/private/contact`).set({ phone: '+923009998877', phoneVerified: false });
  await rejects(call('sharePhoneNumber', { conversationId: cid }, stranger), 'permission-denied');
});

test('block / unblock / report', async () => {
  const { requester, donor, rid, cid } = await setup('c3');
  await call('blockUser', { conversationId: cid }, requester);
  assert.deepEqual((await get(`conversations/${cid}`)).blockedBy, [requester.uid]);
  await db.doc(`users/${donor.uid}/private/contact`).set({ phone: '+923001112233', phoneVerified: false });
  await rejects(call('sharePhoneNumber', { conversationId: cid }, donor), 'failed-precondition');
  // donor cannot lift the requester's block
  await call('unblockUser', { conversationId: cid }, donor);
  assert.deepEqual((await get(`conversations/${cid}`)).blockedBy, [requester.uid]);
  await call('unblockUser', { conversationId: cid }, requester);
  assert.deepEqual((await get(`conversations/${cid}`)).blockedBy, []);

  await rejects(call('reportConversation', { conversationId: cid, reason: 'spam' }, requester), 'invalid-argument');
  const { reportId } = await call<{ reportId: string }>(
    'reportConversation',
    { conversationId: cid, reason: 'harassment', details: 'Rude messages' },
    requester,
  );
  const rep = await get(`misuse_reports/${reportId}`);
  assert.equal(rep.reporterId, requester.uid);
  assert.equal(rep.reportedUserId, donor.uid);
  assert.equal(rep.requestId, rid);
  assert.equal(rep.conversationId, cid);
  assert.equal(rep.reportType, 'harassment');
  assert.equal(rep.description, 'Rude messages');
  assert.equal(rep.status, 'pending');
});

test('withdraw closes the chat, re-accept reopens, request fulfilment closes it', async () => {
  const { requester, donor, rid, cid } = await setup('c4');
  await call('updateCommitment', { requestId: rid, action: 'withdraw' }, donor);
  let c = await eventually(() => get(`conversations/${cid}`), (x) => x.closed === true, 'closed on withdraw');
  assert.equal(c.closedReason, 'commitment_withdrawn');
  const sys = await db.collection(`conversations/${cid}/messages`).where('type', '==', 'system').get();
  assert.equal(sys.size, 1);
  await db.doc(`users/${donor.uid}/private/contact`).set({ phone: '+923001112233', phoneVerified: false });
  await rejects(call('sharePhoneNumber', { conversationId: cid }, donor), 'failed-precondition');

  await call('acceptRequest', { requestId: rid }, donor);
  c = await eventually(() => get(`conversations/${cid}`), (x) => x.closed === false, 'reopened');
  assert.equal(c.closedReason, null);

  await db.doc(`blood_requests/${rid}`).update({ unitsNeeded: 1 });
  await call('updateCommitment', { requestId: rid, action: 'agree' }, donor);
  await call('updateCommitment', { requestId: rid, action: 'ready' }, donor);
  await call('confirmDonation', { requestId: rid, donorId: donor.uid }, requester);
  c = await eventually(() => get(`conversations/${cid}`), (x) => x.closed === true, 'closed on fulfil');
  assert.equal(c.closedReason, 'request_fulfilled');
  // system messages never count as unread
  assert.equal(c.unread[requester.uid], 0);
  assert.equal(c.unread[donor.uid], 0);
});

test('requester cancel closes every chat of the request', async () => {
  const { requester, rid, cid } = await setup('c5');
  const donor2 = await makeUser('c5e', { bloodGroup: 'O-' });
  await call('acceptRequest', { requestId: rid }, donor2);
  const cid2 = `${rid}_${donor2.uid}`;
  await eventually(() => get(`conversations/${cid2}`), (x) => x.closed === false, 'second chat');
  await db.doc(`blood_requests/${rid}`).update({ status: 'cancelled', updatedAt: Timestamp.now() });
  for (const id of [cid, cid2]) {
    const c = await eventually(() => get(`conversations/${id}`), (x) => x.closed === true, `closed ${id}`);
    assert.equal(c.closedReason, 'request_cancelled');
  }
  const inbox = await db
    .collection('conversations')
    .where('participants', 'array-contains', requester.uid)
    .orderBy('lastMessageAt', 'desc')
    .get();
  assert.equal(inbox.size, 2);
});
