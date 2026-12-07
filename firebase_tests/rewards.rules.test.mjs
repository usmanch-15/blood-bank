// Certificates / disputes / rewards rules (DATA_CONTRACT "v4 — Certificates, disputes, rewards"). From the repo root:
// firebase emulators:exec --only firestore,storage --project demo-bloodconnect "node firebase_tests/rewards.rules.test.mjs"
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, collection, query, where, orderBy, limit, Timestamp, serverTimestamp } from 'firebase/firestore';
import fs from 'fs';

const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
// Emulator hosts from `firebase emulators:exec` (defaults: firebase.json ports).
const [FS_HOST, FS_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':'));
const [ST_HOST, ST_PORT] = ((h) => [h[0], Number(h[1])])((process.env.FIREBASE_STORAGE_EMULATOR_HOST ?? '127.0.0.1:9199').split(':'));
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect-rewards',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host: FS_HOST, port: FS_PORT },
});
await env.clearFirestore();
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }

const now = Timestamp.now();
await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  await setDoc(doc(db, 'users/adm'), { uid: 'adm', role: 'admin', accountStatus: 'active', name: 'Admin' });
  await setDoc(doc(db, 'users/don'), { uid: 'don', role: 'user', accountStatus: 'active', name: 'Donor', rewardPoints: 700, lifetimePoints: 1200, totalDonations: 3 });
  await setDoc(doc(db, 'users/oth'), { uid: 'oth', role: 'user', accountStatus: 'active', name: 'Other' });
  await setDoc(doc(db, 'reward_items/i1'), { title: 'Mug', costPoints: 500, stock: 2, active: true, createdAt: now });
  await setDoc(doc(db, 'redemptions/x1'), { userId: 'don', itemId: 'i1', title: 'Mug', costPoints: 500, status: 'pending', createdAt: now });
  await setDoc(doc(db, 'redemptions/x2'), { userId: 'oth', itemId: 'i1', title: 'Mug', costPoints: 500, status: 'pending', createdAt: now });
  await setDoc(doc(db, 'donations/d1'), { donorId: 'don', requesterId: 'oth', status: 'completed', donationDate: now, pointsEarned: 50 });
});

const adm = env.authenticatedContext('adm').firestore();
const don = env.authenticatedContext('don').firestore();
const oth = env.authenticatedContext('oth').firestore();
const anon = env.unauthenticatedContext().firestore();

// reward_items: signed-in read, no client writes (manageRewardItem only)
await t('catalog read donor ok', assertSucceeds(getDoc(doc(don, 'reward_items/i1'))));
await t('catalog active query ok', assertSucceeds(getDocs(query(collection(don, 'reward_items'), where('active', '==', true), orderBy('costPoints')))));
await t('catalog read anon denied', assertFails(getDoc(doc(anon, 'reward_items/i1'))));
await t('catalog create donor denied', assertFails(setDoc(doc(don, 'reward_items/i2'), { title: 'x', costPoints: 1, active: true })));
await t('catalog create admin denied (callable only)', assertFails(setDoc(doc(adm, 'reward_items/i2'), { title: 'x', costPoints: 1, active: true })));
await t('catalog stock bump denied', assertFails(updateDoc(doc(don, 'reward_items/i1'), { stock: 99 })));
await t('catalog delete admin denied', assertFails(deleteDoc(doc(adm, 'reward_items/i1'))));

// redemptions: owner + admin read, no client writes
await t('redemption read own ok', assertSucceeds(getDoc(doc(don, 'redemptions/x1'))));
await t('redemption query own ok', assertSucceeds(getDocs(query(collection(don, 'redemptions'), where('userId', '==', 'don'), orderBy('createdAt', 'desc'), limit(20)))));
await t('redemption read other denied', assertFails(getDoc(doc(don, 'redemptions/x2'))));
await t('redemption list all donor denied', assertFails(getDocs(collection(don, 'redemptions'))));
await t('redemption list admin ok', assertSucceeds(getDocs(query(collection(adm, 'redemptions'), where('status', '==', 'pending'), orderBy('createdAt', 'desc')))));
await t('redemption create own denied', assertFails(setDoc(doc(don, 'redemptions/x3'), { userId: 'don', itemId: 'i1', costPoints: 0, status: 'pending' })));
await t('redemption self-fulfil denied', assertFails(updateDoc(doc(don, 'redemptions/x1'), { status: 'fulfilled' })));
await t('redemption update admin denied', assertFails(updateDoc(doc(adm, 'redemptions/x1'), { status: 'fulfilled' })));

// users: points / tier fields are server-only
await t('lifetimePoints self-set denied', assertFails(updateDoc(doc(don, 'users/don'), { lifetimePoints: 99999 })));
await t('rewardPoints self-set denied', assertFails(updateDoc(doc(don, 'users/don'), { rewardPoints: 99999 })));
await t('lifetimePoints self-add denied', assertFails(updateDoc(doc(oth, 'users/oth'), { lifetimePoints: 5000 })));
await t('name self-update still ok', assertSucceeds(updateDoc(doc(don, 'users/don'), { name: 'Donor B' })));

// donations: acknowledge/dispute only via callables
await t('donation read donor ok', assertSucceeds(getDoc(doc(don, 'donations/d1'))));
await t('donation read requester ok', assertSucceeds(getDoc(doc(oth, 'donations/d1'))));
await t('donation self-acknowledge denied', assertFails(updateDoc(doc(don, 'donations/d1'), { acknowledgedAt: now })));
await t('donation self-dispute denied', assertFails(updateDoc(doc(oth, 'donations/d1'), { status: 'disputed' })));

// misuse_reports: clients cannot create donation_dispute reports directly (disputeDonation does)
await t('client donation_dispute report denied', assertFails(setDoc(doc(oth, 'misuse_reports/m9'), {
  reporterId: 'oth', reportType: 'donation_dispute', title: 'x', description: 'y', status: 'pending', createdAt: serverTimestamp(),
})));

await env.cleanup();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
