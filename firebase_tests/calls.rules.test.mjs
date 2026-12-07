// Voice-call + pre-accept chat rules tests (DATA_CONTRACT v4). Run from repo root:
// firebase emulators:exec --only firestore,storage --project demo-bloodconnect "node firebase_tests/calls.rules.test.mjs"
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, getDoc, getDocs, deleteDoc, addDoc, serverTimestamp, Timestamp,
  collection, query, where, orderBy } from 'firebase/firestore';
import fs from 'fs';

const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
// Emulator hosts from `firebase emulators:exec` (defaults: firebase.json ports).
const [FS_HOST, FS_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':'));
const [ST_HOST, ST_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':'));
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect-calls',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host: FS_HOST, port: FS_PORT },
});
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }

const user = (uid, extra = {}) => ({ uid, name: uid, role: 'user', accountStatus: 'active', createdAt: Timestamp.now(), ...extra });
const session = (extra = {}) => ({ requestId: 'r1', callerId: 'req', calleeId: 'don', participants: ['req', 'don'],
  callerName: 'R', calleeName: 'D', channel: 'bc_c1', status: 'ringing', createdAt: Timestamp.now(),
  expiresAt: Timestamp.fromMillis(Date.now() + 45000), acceptedAt: null, endedAt: null, endedBy: null, durationSec: 0, ...extra });
const conv = (extra = {}) => ({ requestId: 'r1', requesterId: 'req', donorId: 'don', participants: ['req', 'don'],
  participantNames: { req: 'R', don: 'D' }, lastMessage: '', lastMessageAt: Timestamp.now(), lastSenderId: null,
  unread: { req: 0, don: 0 }, lastReadAt: {}, sharedPhones: {}, blockedBy: [], closed: false, closedReason: null,
  preAccept: true, startedBy: 'req', createdAt: Timestamp.now(), ...extra });

await env.withSecurityRulesDisabled(async (c) => {
  const f = c.firestore();
  for (const u of ['req', 'don', 'eve']) await setDoc(doc(f, `users/${u}`), user(u));
  await setDoc(doc(f, 'users/admin'), user('admin', { role: 'admin' }));
  await setDoc(doc(f, 'callSessions/c1'), session());
  await setDoc(doc(f, 'callSessions/c2'), session({ callerId: 'don', calleeId: 'req', status: 'missed' }));
  await setDoc(doc(f, 'conversations/r1_don'), conv());
  await setDoc(doc(f, 'conversations/r2_don'), conv({ requestId: 'r2', closed: true, closedReason: 'donor_declined' }));
});

const req = env.authenticatedContext('req').firestore();
const don = env.authenticatedContext('don').firestore();
const eve = env.authenticatedContext('eve').firestore();
const adm = env.authenticatedContext('admin').firestore();
const anon = env.unauthenticatedContext().firestore();

// callSessions read
await t('caller reads session', assertSucceeds(getDoc(doc(req, 'callSessions/c1'))));
await t('callee reads session', assertSucceeds(getDoc(doc(don, 'callSessions/c1'))));
await t('stranger read denied', assertFails(getDoc(doc(eve, 'callSessions/c1'))));
await t('anon read denied', assertFails(getDoc(doc(anon, 'callSessions/c1'))));
await t('admin read denied (participants only)', assertFails(getDoc(doc(adm, 'callSessions/c1'))));
await t('history query as caller ok', assertSucceeds(getDocs(query(collection(req, 'callSessions'),
  where('callerId', '==', 'req'), orderBy('createdAt', 'desc')))));
await t('history query as callee ok', assertSucceeds(getDocs(query(collection(req, 'callSessions'),
  where('calleeId', '==', 'req'), orderBy('createdAt', 'desc')))));
await t('history query for other uid denied', assertFails(getDocs(query(collection(eve, 'callSessions'),
  where('callerId', '==', 'req')))));
await t('unfiltered list denied', assertFails(getDocs(collection(req, 'callSessions'))));

// callSessions write (server only)
await t('client create denied', assertFails(setDoc(doc(req, 'callSessions/x'), session())));
await t('client addDoc denied', assertFails(addDoc(collection(req, 'callSessions'), session())));
await t('callee accept via write denied', assertFails(updateDoc(doc(don, 'callSessions/c1'), { status: 'accepted' })));
await t('caller end via write denied', assertFails(updateDoc(doc(req, 'callSessions/c1'), { status: 'ended' })));
await t('participant delete denied', assertFails(deleteDoc(doc(req, 'callSessions/c1'))));

// pre-accept conversations behave like v3 chats
const msg = (sender, extra = {}) => ({ senderId: sender, type: 'text', text: 'hello', createdAt: serverTimestamp(), ...extra });
await t('pre-accept: requester reads', assertSucceeds(getDoc(doc(req, 'conversations/r1_don'))));
await t('pre-accept: donor reads', assertSucceeds(getDoc(doc(don, 'conversations/r1_don'))));
await t('pre-accept: stranger read denied', assertFails(getDoc(doc(eve, 'conversations/r1_don'))));
await t('pre-accept: requester sends', assertSucceeds(addDoc(collection(req, 'conversations/r1_don/messages'), msg('req'))));
await t('pre-accept: donor replies', assertSucceeds(addDoc(collection(don, 'conversations/r1_don/messages'), msg('don'))));
await t('pre-accept: stranger send denied', assertFails(addDoc(collection(eve, 'conversations/r1_don/messages'), msg('eve'))));
await t('pre-accept: client create conversation denied', assertFails(setDoc(doc(req, 'conversations/r9_don'), conv({ requestId: 'r9' }))));
await t('pre-accept: client flip preAccept denied', assertFails(updateDoc(doc(req, 'conversations/r1_don'), { preAccept: false })));
await t('pre-accept: declined (closed) chat send denied', assertFails(addDoc(collection(don, 'conversations/r2_don/messages'), msg('don'))));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
