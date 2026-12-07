// Chat rules tests (DATA_CONTRACT v3). Run from repo root:
// firebase emulators:exec --only firestore,storage --project demo-bloodconnect "node firebase_tests/chat.rules.test.mjs"
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, getDoc, getDocs, deleteDoc, addDoc, serverTimestamp, Timestamp,
  collection, query, where, orderBy } from 'firebase/firestore';
import { ref, uploadBytes, getBytes } from 'firebase/storage';
import fs from 'fs';

const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect-chat',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host: (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':')[0], port: Number((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':')[1]) },
  storage: { rules: fs.readFileSync(root + '/storage.rules', 'utf8'), host: (process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':')[0], port: Number((process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':')[1]) },
});
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }

const user = (uid, extra = {}) => ({ uid, name: uid, role: 'user', accountStatus: 'active', createdAt: Timestamp.now(), ...extra });
const conv = (extra = {}) => ({ requestId: 'r1', requesterId: 'req', donorId: 'don', participants: ['req', 'don'],
  participantNames: { req: 'R', don: 'D' }, lastMessage: '', lastMessageAt: Timestamp.now(), lastSenderId: null,
  unread: { req: 0, don: 0 }, lastReadAt: {}, sharedPhones: {}, blockedBy: [], closed: false, closedReason: null,
  createdAt: Timestamp.now(), ...extra });

await env.withSecurityRulesDisabled(async (c) => {
  const f = c.firestore();
  for (const u of ['req', 'don', 'eve']) await setDoc(doc(f, `users/${u}`), user(u));
  await setDoc(doc(f, 'users/admin'), user('admin', { role: 'admin' }));
  await setDoc(doc(f, 'users/sus'), user('sus', { accountStatus: 'suspended' }));
  await setDoc(doc(f, 'conversations/r1_don'), conv());
  await setDoc(doc(f, 'conversations/r1_sus'), conv({ donorId: 'sus', participants: ['req', 'sus'] }));
  await setDoc(doc(f, 'conversations/r2_don'), conv({ requestId: 'r2', closed: true, closedReason: 'request_fulfilled' }));
  await setDoc(doc(f, 'conversations/r3_don'), conv({ requestId: 'r3', blockedBy: ['req'] }));
  await setDoc(doc(f, 'conversations/r1_don/messages/m0'), { senderId: 'don', type: 'text', text: 'hi', createdAt: Timestamp.now() });
});

const req = env.authenticatedContext('req').firestore();
const don = env.authenticatedContext('don').firestore();
const eve = env.authenticatedContext('eve').firestore();
const adm = env.authenticatedContext('admin').firestore();
const sus = env.authenticatedContext('sus').firestore();
const anon = env.unauthenticatedContext().firestore();
const msg = (sender, extra = {}) => ({ senderId: sender, type: 'text', text: 'hello', createdAt: serverTimestamp(), ...extra });

// conversation reads
await t('participant reads conversation', assertSucceeds(getDoc(doc(req, 'conversations/r1_don'))));
await t('other participant reads conversation', assertSucceeds(getDoc(doc(don, 'conversations/r1_don'))));
await t('stranger read denied', assertFails(getDoc(doc(eve, 'conversations/r1_don'))));
await t('anon read denied', assertFails(getDoc(doc(anon, 'conversations/r1_don'))));
await t('admin reads conversation', assertSucceeds(getDoc(doc(adm, 'conversations/r1_don'))));
await t('inbox query (array-contains + orderBy) ok', assertSucceeds(getDocs(query(collection(don, 'conversations'),
  where('participants', 'array-contains', 'don'), orderBy('lastMessageAt', 'desc')))));
await t('inbox query for other uid denied', assertFails(getDocs(query(collection(eve, 'conversations'),
  where('participants', 'array-contains', 'don')))));

// conversation writes
await t('client create conversation denied', assertFails(setDoc(doc(eve, 'conversations/x_eve'), conv({ participants: ['eve', 'req'] }))));
await t('participant reset unread denied', assertFails(updateDoc(doc(req, 'conversations/r1_don'), { 'unread.req': 0 })));
await t('participant unblock via write denied', assertFails(updateDoc(doc(req, 'conversations/r3_don'), { blockedBy: [] })));
await t('participant reopen denied', assertFails(updateDoc(doc(don, 'conversations/r2_don'), { closed: false })));
await t('participant delete denied', assertFails(deleteDoc(doc(req, 'conversations/r1_don'))));

// messages read
await t('participant reads messages', assertSucceeds(getDocs(query(collection(req, 'conversations/r1_don/messages'), orderBy('createdAt')))));
await t('stranger reads messages denied', assertFails(getDocs(collection(eve, 'conversations/r1_don/messages'))));
await t('admin reads messages', assertSucceeds(getDocs(collection(adm, 'conversations/r1_don/messages'))));

// messages create
await t('participant sends text', assertSucceeds(addDoc(collection(req, 'conversations/r1_don/messages'), msg('req'))));
await t('donor sends text', assertSucceeds(addDoc(collection(don, 'conversations/r1_don/messages'), msg('don'))));
await t('2000 chars ok', assertSucceeds(addDoc(collection(don, 'conversations/r1_don/messages'), msg('don', { text: 'x'.repeat(2000) }))));
await t('2001 chars denied', assertFails(addDoc(collection(don, 'conversations/r1_don/messages'), msg('don', { text: 'x'.repeat(2001) }))));
await t('blank text denied', assertFails(addDoc(collection(don, 'conversations/r1_don/messages'), msg('don', { text: '   ' }))));
await t('spoofed sender denied', assertFails(addDoc(collection(req, 'conversations/r1_don/messages'), msg('don'))));
await t('phone_share by client denied', assertFails(addDoc(collection(req, 'conversations/r1_don/messages'), msg('req', { type: 'phone_share', text: '+923001234567' }))));
await t('system by client denied', assertFails(addDoc(collection(req, 'conversations/r1_don/messages'), msg('req', { type: 'system' }))));
await t('extra field denied', assertFails(addDoc(collection(req, 'conversations/r1_don/messages'), msg('req', { read: true }))));
await t('client timestamp denied', assertFails(addDoc(collection(req, 'conversations/r1_don/messages'), msg('req', { createdAt: Timestamp.now() }))));
await t('stranger send denied', assertFails(addDoc(collection(eve, 'conversations/r1_don/messages'), msg('eve'))));
await t('send to closed chat denied', assertFails(addDoc(collection(don, 'conversations/r2_don/messages'), msg('don'))));
await t('blocker send denied', assertFails(addDoc(collection(req, 'conversations/r3_don/messages'), msg('req'))));
await t('blocked party send denied', assertFails(addDoc(collection(don, 'conversations/r3_don/messages'), msg('don'))));
await t('suspended participant send denied', assertFails(addDoc(collection(sus, 'conversations/r1_sus/messages'), msg('sus'))));
await t('send to missing conversation denied', assertFails(addDoc(collection(req, 'conversations/nope/messages'), msg('req'))));
await t('message update denied', assertFails(updateDoc(doc(don, 'conversations/r1_don/messages/m0'), { text: 'edited' })));
await t('message delete denied', assertFails(deleteDoc(doc(don, 'conversations/r1_don/messages/m0'))));

// ---- typing indicator (conversation update: typing.{ownUid} = request.time only)
await t('participant sets own typing', assertSucceeds(updateDoc(doc(req, 'conversations/r1_don'), { 'typing.req': serverTimestamp() })));
await t('typing again within 2 s denied (debounce)', assertFails(updateDoc(doc(req, 'conversations/r1_don'), { 'typing.req': serverTimestamp() })));
await t('other participant sets own typing', assertSucceeds(updateDoc(doc(don, 'conversations/r1_don'), { 'typing.don': serverTimestamp() })));
await t('typing for someone else denied', assertFails(updateDoc(doc(eve, 'conversations/r1_don'), { 'typing.eve': serverTimestamp() })));
await t('typing other uid key denied', assertFails(updateDoc(doc(req, 'conversations/r1_sus'), { 'typing.sus': serverTimestamp() })));
await t('typing client timestamp denied', assertFails(updateDoc(doc(req, 'conversations/r1_sus'), { 'typing.req': Timestamp.now() })));
await t('typing + other field denied', assertFails(updateDoc(doc(req, 'conversations/r1_sus'), { 'typing.req': serverTimestamp(), 'unread.req': 5 })));
await t('typing in closed chat denied', assertFails(updateDoc(doc(don, 'conversations/r2_don'), { 'typing.don': serverTimestamp() })));
await t('typing in blocked chat denied', assertFails(updateDoc(doc(don, 'conversations/r3_don'), { 'typing.don': serverTimestamp() })));

// ---- image messages
const img = (sender, id, extra = {}) => ({ senderId: sender, type: 'image', imagePath: `chat/r1_don/${id}.jpg`, createdAt: serverTimestamp(), ...extra });
await t('participant sends image', assertSucceeds(setDoc(doc(req, 'conversations/r1_don/messages/img1'), img('req', 'img1'))));
await t('image path for other message denied', assertFails(setDoc(doc(req, 'conversations/r1_don/messages/img2'), img('req', 'img1'))));
await t('image path in other chat denied', assertFails(setDoc(doc(req, 'conversations/r1_don/messages/img3'), img('req', 'img3', { imagePath: 'chat/r2_don/img3.jpg' }))));
await t('image with text field denied', assertFails(setDoc(doc(req, 'conversations/r1_don/messages/img4'), img('req', 'img4', { text: 'x' }))));
await t('image in closed chat denied', assertFails(setDoc(doc(don, 'conversations/r2_don/messages/img5'), { ...img('don', 'img5'), imagePath: 'chat/r2_don/img5.jpg' })));
await t('stranger image denied', assertFails(setDoc(doc(eve, 'conversations/r1_don/messages/img6'), img('eve', 'img6'))));

// ---- chat photos in Storage (cross-service rules read the conversation)
const jpg = { contentType: 'image/jpeg' };
const sReq = env.authenticatedContext('req').storage();
const sEve = env.authenticatedContext('eve').storage();
const sDon = env.authenticatedContext('don').storage();
await t('participant uploads chat photo', assertSucceeds(uploadBytes(ref(sReq, 'chat/r1_don/p1.jpg'), new Uint8Array([1, 2, 3]), jpg)));
await t('other participant reads chat photo', assertSucceeds(getBytes(ref(sDon, 'chat/r1_don/p1.jpg'))));
await t('stranger reads chat photo denied', assertFails(getBytes(ref(sEve, 'chat/r1_don/p1.jpg'))));
await t('stranger uploads chat photo denied', assertFails(uploadBytes(ref(sEve, 'chat/r1_don/p2.jpg'), new Uint8Array([1]), jpg)));
await t('chat photo overwrite denied', assertFails(uploadBytes(ref(sReq, 'chat/r1_don/p1.jpg'), new Uint8Array([1]), jpg)));
await t('chat non-image denied', assertFails(uploadBytes(ref(sReq, 'chat/r1_don/p3.jpg'), new Uint8Array([1]), { contentType: 'application/pdf' })));
await t('chat photo >5MB denied', assertFails(uploadBytes(ref(sReq, 'chat/r1_don/p4.jpg'), new Uint8Array(5 * 1024 * 1024 + 1), jpg)));
await t('chat photo in closed chat denied', assertFails(uploadBytes(ref(sDon, 'chat/r2_don/p5.jpg'), new Uint8Array([1]), jpg)));
await t('chat photo in blocked chat denied', assertFails(uploadBytes(ref(sDon, 'chat/r3_don/p6.jpg'), new Uint8Array([1]), jpg)));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
