// Admin panel rules (DATA_CONTRACT "v3 — Admin"). Run from the repo root:
// firebase emulators:exec --only firestore,storage --project demo-bloodconnect "node firebase_tests/admin.rules.test.mjs"
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, collection, query, where, orderBy, limit, Timestamp } from 'firebase/firestore';
import { ref, uploadBytes, getBytes } from 'firebase/storage';
import fs from 'fs';

const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
// Emulator hosts from `firebase emulators:exec` (defaults: firebase.json ports).
const [FS_HOST, FS_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':'));
const [ST_HOST, ST_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':'));
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host: FS_HOST, port: FS_PORT },
  storage: { rules: fs.readFileSync(root + '/storage.rules', 'utf8'), host: ST_HOST, port: ST_PORT },
});
await env.clearFirestore();
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }

const now = Timestamp.now();
await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  await setDoc(doc(db, 'users/adm'), { uid: 'adm', role: 'admin', accountStatus: 'active', name: 'Admin' });
  await setDoc(doc(db, 'users/don'), { uid: 'don', role: 'user', accountStatus: 'active', name: 'Donor' });
  await setDoc(doc(db, 'users/oth'), { uid: 'oth', role: 'user', accountStatus: 'active', name: 'Other' });
  await setDoc(doc(db, 'awareness_banners/b1'), { titleEn: 'T', bodyEn: 'B', active: true, priority: 50, startAt: now, viewCount: 0 });
  await setDoc(doc(db, 'awareness_banners/b1/events/don_20261204_view'), { userId: 'don' });
  await setDoc(doc(db, 'broadcasts/c1'), { title: 'T', body: 'B', audience: 'all', createdAt: now });
  await setDoc(doc(db, 'verification_requests/v1'), { userId: 'don', status: 'pending', filePaths: ['verification/don/a.jpg'], createdAt: now });
  await setDoc(doc(db, 'verification_requests/v2'), { userId: 'oth', status: 'pending', createdAt: now });
  await setDoc(doc(db, 'admin_cache/a1'), { data: {} });
  await setDoc(doc(db, 'misuse_reports/m1'), { reporterId: 'oth', status: 'pending', createdAt: now });
  await setDoc(doc(db, 'donations/d1'), { donorId: 'oth', requesterId: 'x', donationDate: now });
  await setDoc(doc(db, 'audit_logs/l1'), { action: 'x', createdAt: now });
  await setDoc(doc(db, 'blood_requests/r1'), { requesterId: 'oth', reviewStatus: 'pending_review', status: 'pending', createdAt: now });
});

const adm = env.authenticatedContext('adm').firestore();
const don = env.authenticatedContext('don').firestore();
const anon = env.unauthenticatedContext().firestore();

// awareness_banners: signed-in read, server-only writes
await t('banner read donor ok', assertSucceeds(getDoc(doc(don, 'awareness_banners/b1'))));
await t('banner list active donor ok', assertSucceeds(getDocs(query(collection(don, 'awareness_banners'), where('active', '==', true)))));
await t('banner read anon denied', assertFails(getDoc(doc(anon, 'awareness_banners/b1'))));
await t('banner create donor denied', assertFails(setDoc(doc(don, 'awareness_banners/b2'), { titleEn: 'x' })));
await t('banner create admin denied (callable only)', assertFails(setDoc(doc(adm, 'awareness_banners/b2'), { titleEn: 'x' })));
await t('banner viewCount bump denied', assertFails(updateDoc(doc(don, 'awareness_banners/b1'), { viewCount: 99 })));
await t('banner delete admin denied', assertFails(deleteDoc(doc(adm, 'awareness_banners/b1'))));
await t('banner events read denied', assertFails(getDoc(doc(don, 'awareness_banners/b1/events/don_20261204_view'))));
await t('banner events write denied', assertFails(setDoc(doc(don, 'awareness_banners/b1/events/x'), { userId: 'don' })));

// broadcasts: admin read only
await t('broadcast read admin ok', assertSucceeds(getDoc(doc(adm, 'broadcasts/c1'))));
await t('broadcast list admin ok', assertSucceeds(getDocs(query(collection(adm, 'broadcasts'), orderBy('createdAt', 'desc'), limit(20)))));
await t('broadcast read donor denied', assertFails(getDoc(doc(don, 'broadcasts/c1'))));
await t('broadcast write admin denied', assertFails(setDoc(doc(adm, 'broadcasts/c2'), { title: 'x' })));

// verification_requests: owner reads own, admin reads all, no client writes
await t('verification read own ok', assertSucceeds(getDoc(doc(don, 'verification_requests/v1'))));
await t('verification query own ok', assertSucceeds(getDocs(query(collection(don, 'verification_requests'), where('userId', '==', 'don')))));
await t('verification read other denied', assertFails(getDoc(doc(don, 'verification_requests/v2'))));
await t('verification list all donor denied', assertFails(getDocs(collection(don, 'verification_requests'))));
await t('verification list admin ok', assertSucceeds(getDocs(query(collection(adm, 'verification_requests'), where('status', '==', 'pending')))));
await t('verification create own denied', assertFails(setDoc(doc(don, 'verification_requests/v3'), { userId: 'don', status: 'pending' })));
await t('verification approve own denied', assertFails(updateDoc(doc(don, 'verification_requests/v1'), { status: 'approved' })));
await t('verification update admin denied', assertFails(updateDoc(doc(adm, 'verification_requests/v1'), { status: 'approved' })));
await t('verificationStatus self-set denied', assertFails(updateDoc(doc(don, 'users/don'), { verificationStatus: 'verified' })));

// admin_cache: server only
await t('admin_cache read admin denied', assertFails(getDoc(doc(adm, 'admin_cache/a1'))));
await t('admin_cache write admin denied', assertFails(setDoc(doc(adm, 'admin_cache/a2'), { data: {} })));

// Admin panel list queries
await t('admin list misuse_reports ok', assertSucceeds(getDocs(query(collection(adm, 'misuse_reports'), orderBy('createdAt', 'desc'), limit(25)))));
await t('donor list all misuse_reports denied', assertFails(getDocs(query(collection(don, 'misuse_reports'), limit(25)))));
await t('admin list donations ok', assertSucceeds(getDocs(query(collection(adm, 'donations'), orderBy('donationDate', 'desc'), limit(25)))));
await t('donor list all donations denied', assertFails(getDocs(query(collection(don, 'donations'), limit(25)))));
await t('admin list audit_logs ok', assertSucceeds(getDocs(query(collection(adm, 'audit_logs'), orderBy('createdAt', 'desc'), limit(25)))));
await t('donor list audit_logs denied', assertFails(getDocs(query(collection(don, 'audit_logs'), limit(25)))));
await t('admin review queue ok', assertSucceeds(getDocs(query(collection(adm, 'blood_requests'), where('reviewStatus', '==', 'pending_review')))));
// v5 (S6): admin contact reads go through adminGetUserContact (audit-logged).
await t('admin direct read private contact denied', assertFails(getDoc(doc(adm, 'users/don/private/contact'))));
await t('owner read own private contact ok', assertSucceeds(getDoc(doc(don, 'users/don/private/contact'))));
await t('donor read other private contact denied', assertFails(getDoc(doc(don, 'users/oth/private/contact'))));
await t('admin cannot write user role', assertFails(updateDoc(doc(adm, 'users/don'), { accountStatus: 'suspended' })));

// Storage: verification evidence
const stDon = env.authenticatedContext('don').storage();
const stOth = env.authenticatedContext('oth').storage();
const stAdm = env.authenticatedContext('adm').storage();
await t('evidence own image ok', assertSucceeds(uploadBytes(ref(stDon, 'verification/don/cnic.jpg'), new Uint8Array([1, 2, 3]), { contentType: 'image/jpeg' })));
await t('evidence own pdf ok', assertSucceeds(uploadBytes(ref(stDon, 'verification/don/card.pdf'), new Uint8Array([1, 2]), { contentType: 'application/pdf' })));
await t('evidence other folder denied', assertFails(uploadBytes(ref(stOth, 'verification/don/x.jpg'), new Uint8Array([1]), { contentType: 'image/jpeg' })));
await t('evidence text file denied', assertFails(uploadBytes(ref(stDon, 'verification/don/a.txt'), new Uint8Array([1]), { contentType: 'text/plain' })));
await t('evidence >5MB denied', assertFails(uploadBytes(ref(stDon, 'verification/don/big.jpg'), new Uint8Array(5 * 1024 * 1024 + 1), { contentType: 'image/jpeg' })));
await t('evidence overwrite denied', assertFails(uploadBytes(ref(stDon, 'verification/don/cnic.jpg'), new Uint8Array([9]), { contentType: 'image/jpeg' })));
await t('evidence admin read ok', assertSucceeds(getBytes(ref(stAdm, 'verification/don/cnic.jpg'))));
await t('evidence owner read ok', assertSucceeds(getBytes(ref(stDon, 'verification/don/cnic.jpg'))));
await t('evidence other user read denied', assertFails(getBytes(ref(stOth, 'verification/don/cnic.jpg'))));
await t('evidence anon read denied', assertFails(getBytes(ref(env.unauthenticatedContext().storage(), 'verification/don/cnic.jpg'))));

console.log(`\n${pass} passed, ${fail} failed`);
await env.clearFirestore(); // don't leak docs into rules.test.mjs when run in one emulator session
await env.cleanup();
process.exit(fail ? 1 : 0);
