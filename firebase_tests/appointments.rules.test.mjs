// Appointments / hospitals / suggestions / blood drives rules (DATA_CONTRACT "v5"). From the repo root:
// firebase emulators:exec --only firestore,storage --project demo-bloodconnect "node firebase_tests/appointments.rules.test.mjs"
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, collection, query, where, orderBy, limit, Timestamp } from 'firebase/firestore';
import fs from 'fs';

const root = process.argv[2] ?? new URL('..', import.meta.url).pathname;
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST ?? '127.0.0.1:8080').split(':');
const env = await initializeTestEnvironment({
  projectId: 'demo-bloodconnect-appointments',
  firestore: { rules: fs.readFileSync(root + '/firestore.rules', 'utf8'), host, port: Number(port) },
});
await env.clearFirestore();
let pass = 0, fail = 0;
async function t(name, p) { try { await p; pass++; console.log('ok  ', name); } catch (e) { fail++; console.log('FAIL', name, e.message.split('\n')[0]); } }

const now = Timestamp.now();
const appt = (donorId) => ({
  donorId, hospitalId: null, hospitalName: 'Mayo', lat: 31.5, lng: 74.3, scheduledAt: now, requestId: null,
  status: 'scheduled', selfCheck: { age: 30, weightKg: 70, declared: true }, createdAt: now,
});
await env.withSecurityRulesDisabled(async (c) => {
  const db = c.firestore();
  await setDoc(doc(db, 'users/adm'), { uid: 'adm', role: 'admin', accountStatus: 'active', name: 'Admin' });
  await setDoc(doc(db, 'users/don'), { uid: 'don', role: 'user', accountStatus: 'active', name: 'Donor' });
  await setDoc(doc(db, 'users/oth'), { uid: 'oth', role: 'user', accountStatus: 'active', name: 'Other' });
  await setDoc(doc(db, 'donation_appointments/a1'), appt('don'));
  await setDoc(doc(db, 'donation_appointments/a2'), appt('oth'));
  await setDoc(doc(db, 'hospitals/h1'), { name: 'Mayo Hospital', nameLower: 'mayo hospital', city: 'Lahore', address: '', lat: 31.5, lng: 74.3, verified: true, createdAt: now });
  await setDoc(doc(db, 'hospital_suggestions/s1'), { name: 'Clinic', lat: 31, lng: 74, suggestedBy: 'don', status: 'pending', createdAt: now });
  await setDoc(doc(db, 'blood_drives/b1'), { title: 'Drive', location: 'UET', startDate: now, endDate: now });
});

const adm = env.authenticatedContext('adm').firestore();
const don = env.authenticatedContext('don').firestore();
const oth = env.authenticatedContext('oth').firestore();
const anon = env.unauthenticatedContext().firestore();

// donation_appointments: owner + admin read; server-only writes
await t('appointment read own ok', assertSucceeds(getDoc(doc(don, 'donation_appointments/a1'))));
await t('appointment query own ok', assertSucceeds(getDocs(query(collection(don, 'donation_appointments'), where('donorId', '==', 'don'), orderBy('scheduledAt', 'desc'), limit(20)))));
await t('appointment read other denied', assertFails(getDoc(doc(don, 'donation_appointments/a2'))));
await t('appointment list all donor denied', assertFails(getDocs(collection(don, 'donation_appointments'))));
await t('appointment query other donorId denied', assertFails(getDocs(query(collection(oth, 'donation_appointments'), where('donorId', '==', 'don')))));
await t('appointment read anon denied', assertFails(getDoc(doc(anon, 'donation_appointments/a1'))));
await t('appointment read admin ok', assertSucceeds(getDoc(doc(adm, 'donation_appointments/a2'))));
await t('appointment list admin ok', assertSucceeds(getDocs(collection(adm, 'donation_appointments'))));
await t('appointment create own denied', assertFails(setDoc(doc(don, 'donation_appointments/a3'), appt('don'))));
await t('appointment self-cancel denied (callable only)', assertFails(updateDoc(doc(don, 'donation_appointments/a1'), { status: 'cancelled' })));
await t('appointment self-complete denied', assertFails(updateDoc(doc(don, 'donation_appointments/a1'), { status: 'completed' })));
await t('appointment delete own denied', assertFails(deleteDoc(doc(don, 'donation_appointments/a1'))));
await t('appointment write admin denied', assertFails(updateDoc(doc(adm, 'donation_appointments/a1'), { status: 'missed' })));

// hospitals: signed-in read; no client writes
await t('hospital read signed-in ok', assertSucceeds(getDoc(doc(don, 'hospitals/h1'))));
await t('hospital prefix search ok', assertSucceeds(getDocs(query(collection(don, 'hospitals'), where('nameLower', '>=', 'may'), where('nameLower', '<', 'may'), orderBy('nameLower'), limit(10)))));
await t('hospital read anon denied', assertFails(getDoc(doc(anon, 'hospitals/h1'))));
await t('hospital create user denied', assertFails(setDoc(doc(don, 'hospitals/h2'), { name: 'Fake', verified: true })));
await t('hospital self-verify denied', assertFails(updateDoc(doc(don, 'hospitals/h1'), { verified: false })));
await t('hospital create admin denied (callable only)', assertFails(setDoc(doc(adm, 'hospitals/h2'), { name: 'X' })));
await t('hospital delete admin denied (callable only)', assertFails(deleteDoc(doc(adm, 'hospitals/h1'))));

// hospital_suggestions: admin read only
await t('suggestion read admin ok', assertSucceeds(getDocs(query(collection(adm, 'hospital_suggestions'), where('status', '==', 'pending'), orderBy('createdAt', 'desc')))));
await t('suggestion read suggester denied', assertFails(getDoc(doc(don, 'hospital_suggestions/s1'))));
await t('suggestion create user denied (callable only)', assertFails(setDoc(doc(don, 'hospital_suggestions/s2'), { name: 'X', suggestedBy: 'don', status: 'pending' })));

// blood_drives: signed-in read, no client writes (manageBloodDrive only)
await t('drive read ok', assertSucceeds(getDocs(query(collection(don, 'blood_drives'), orderBy('startDate')))));
await t('drive read anon denied', assertFails(getDoc(doc(anon, 'blood_drives/b1'))));
await t('drive create admin denied (callable only)', assertFails(setDoc(doc(adm, 'blood_drives/b2'), { title: 'x' })));
await t('drive update user denied', assertFails(updateDoc(doc(don, 'blood_drives/b1'), { currentDonations: 999 })));

await env.cleanup();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
