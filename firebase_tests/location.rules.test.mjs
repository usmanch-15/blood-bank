// Live-location rules tests (DATA_CONTRACT v4). Run from repo root:
// firebase emulators:exec --only firestore --project demo-bloodconnect "node firebase_tests/location.rules.test.mjs"
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, getDoc, deleteDoc, serverTimestamp, Timestamp } from 'firebase/firestore';
import fs from 'fs';

const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
// Emulator hosts from `firebase emulators:exec` (defaults: firebase.json ports).
const [FS_HOST, FS_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':'));
const [ST_HOST, ST_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':'));
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect-location',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host: FS_HOST, port: FS_PORT },
});
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }

const user = (uid, extra = {}) => ({ uid, name: uid, role: 'user', accountStatus: 'active', createdAt: Timestamp.now(), ...extra });
const request = (extra = {}) => ({ requesterId: 'req', status: 'accepted', bloodGroup: 'A+', ...extra });
const commit = (donorId, extra = {}) => ({ requestId: 'r1', donorId, requesterId: 'req', status: 'agreed',
  travelStatus: 'on_the_way', ...extra });

await env.withSecurityRulesDisabled(async (c) => {
  const f = c.firestore();
  for (const u of ['req', 'don', 'eve', 'acc', 'arr', 'idle', 'wd']) await setDoc(doc(f, `users/${u}`), user(u));
  await setDoc(doc(f, 'users/admin'), user('admin', { role: 'admin' }));
  await setDoc(doc(f, 'users/sus'), user('sus', { accountStatus: 'suspended' }));
  await setDoc(doc(f, 'blood_requests/r1'), request());
  await setDoc(doc(f, 'blood_requests/r1/commitments/don'), commit('don'));
  await setDoc(doc(f, 'blood_requests/r1/commitments/sus'), commit('sus'));
  await setDoc(doc(f, 'blood_requests/r1/commitments/acc'), commit('acc', { status: 'accepted' }));
  await setDoc(doc(f, 'blood_requests/r1/commitments/arr'), commit('arr', { travelStatus: 'arrived' }));
  await setDoc(doc(f, 'blood_requests/r1/commitments/idle'), commit('idle', { travelStatus: 'none' }));
  await setDoc(doc(f, 'blood_requests/r1/commitments/wd'), commit('wd', { status: 'withdrawn' }));
  await setDoc(doc(f, 'blood_requests/r2'), request({ status: 'fulfilled' }));
  await setDoc(doc(f, 'blood_requests/r2/commitments/don'), { ...commit('don'), requestId: 'r2', status: 'awaiting_confirmation' });
  await setDoc(doc(f, 'blood_requests/r3'), request({ status: 'pending' }));
  await setDoc(doc(f, 'blood_requests/r3/commitments/don'), { ...commit('don'), requestId: 'r3', status: 'awaiting_confirmation' });
  // existing doc for read / update tests
  await setDoc(doc(f, 'live_locations/r1_wd'), { requestId: 'r1', donorId: 'wd', requesterId: 'req', lat: 31.5,
    lng: 74.3, updatedAt: Timestamp.now(), active: true });
});

const ctx = (uid) => env.authenticatedContext(uid).firestore();
const [req, don, eve, adm, sus, acc, arr, idle, wd] = ['req', 'don', 'eve', 'admin', 'sus', 'acc', 'arr', 'idle', 'wd'].map(ctx);
const anon = env.unauthenticatedContext().firestore();
const pos = (donorId, extra = {}) => ({ requestId: 'r1', donorId, requesterId: 'req', lat: 31.52, lng: 74.35,
  accuracy: 12.5, heading: 90, speed: 8.2, updatedAt: serverTimestamp(), active: true, ...extra });

// ---- create / update position
await t('donor on the way creates own live doc', assertSucceeds(setDoc(doc(don, 'live_locations/r1_don'), pos('don'))));
await t('donor updates position', assertSucceeds(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { lat: 31.53 }))));
await t('optional accuracy/heading/speed may be null', assertSucceeds(setDoc(doc(don, 'live_locations/r1_don'),
  pos('don', { accuracy: null, heading: null, speed: null }))));
await t('awaiting_confirmation donor may share', assertSucceeds(setDoc(doc(don, 'live_locations/r3_don'),
  pos('don', { requestId: 'r3' }))));
await t('write to another donor id denied', assertFails(setDoc(doc(eve, 'live_locations/r1_don'), pos('don'))));
await t('doc id must match request + caller', assertFails(setDoc(doc(don, 'live_locations/r1_other'), pos('don'))));
await t('donorId must be caller', assertFails(setDoc(doc(eve, 'live_locations/r1_eve'), pos('don'))));
await t('stranger without commitment denied', assertFails(setDoc(doc(eve, 'live_locations/r1_eve'), pos('eve'))));
await t('accepted (not agreed) donor denied', assertFails(setDoc(doc(acc, 'live_locations/r1_acc'), pos('acc'))));
await t('arrived donor denied', assertFails(setDoc(doc(arr, 'live_locations/r1_arr'), pos('arr'))));
await t('travelStatus none denied', assertFails(setDoc(doc(idle, 'live_locations/r1_idle'), pos('idle'))));
await t('withdrawn donor position update denied', assertFails(setDoc(doc(wd, 'live_locations/r1_wd'), pos('wd'))));
await t('closed request denied', assertFails(setDoc(doc(don, 'live_locations/r2_don'), pos('don', { requestId: 'r2' }))));
await t('wrong requesterId denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { requesterId: 'eve' }))));
await t('suspended donor denied', assertFails(setDoc(doc(sus, 'live_locations/r1_sus'), pos('sus'))));
await t('extra field denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { phone: '+923001234567' }))));
await t('bad latitude denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { lat: 120 }))));
await t('string lng denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { lng: '74.3' }))));
await t('client timestamp denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { updatedAt: Timestamp.now() }))));
await t('writing active=false with a position denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), pos('don', { active: false }))));
await t('missing lat denied', assertFails(setDoc(doc(don, 'live_locations/r1_don'), (({ lat, ...x }) => x)(pos('don')))));
await t('anon write denied', assertFails(setDoc(doc(anon, 'live_locations/r1_don'), pos('don'))));

// ---- stop sharing
await t('withdrawn donor may still stop sharing', assertSucceeds(updateDoc(doc(wd, 'live_locations/r1_wd'),
  { active: false, updatedAt: serverTimestamp() })));
await t('donor stops sharing', assertSucceeds(updateDoc(doc(don, 'live_locations/r1_don'), { active: false, updatedAt: serverTimestamp() })));
await t('donor resumes sharing', assertSucceeds(setDoc(doc(don, 'live_locations/r1_don'), pos('don'))));
await t('requester cannot stop / edit', assertFails(updateDoc(doc(req, 'live_locations/r1_don'), { active: false, updatedAt: serverTimestamp() })));
await t('stop with other fields denied', assertFails(updateDoc(doc(don, 'live_locations/r1_don'),
  { active: false, lat: 1, updatedAt: serverTimestamp() })));
await t('delete denied', assertFails(deleteDoc(doc(don, 'live_locations/r1_don'))));

// ---- reads
await t('requester reads', assertSucceeds(getDoc(doc(req, 'live_locations/r1_don'))));
await t('donor reads own', assertSucceeds(getDoc(doc(don, 'live_locations/r1_don'))));
await t('admin reads', assertSucceeds(getDoc(doc(adm, 'live_locations/r1_don'))));
await t('stranger read denied', assertFails(getDoc(doc(eve, 'live_locations/r1_don'))));
await t('other committed donor read denied', assertFails(getDoc(doc(acc, 'live_locations/r1_don'))));
await t('anon read denied', assertFails(getDoc(doc(anon, 'live_locations/r1_don'))));
await t('missing doc read is allowed (empty)', assertSucceeds(getDoc(doc(req, 'live_locations/r1_nobody'))));

console.log(`\n${pass} passed, ${fail} failed`);
await env.cleanup();
process.exit(fail ? 1 : 0);
