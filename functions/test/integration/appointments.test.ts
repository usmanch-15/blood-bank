/**
 * Appointments, hospitals, suggestions and blood drives (appointments.ts,
 * hospitals.ts, triggers/appointments.ts) against the Auth + Firestore +
 * Functions emulators. Run from functions/: `npm run test:integration`.
 */
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, getApps } from 'firebase-admin/app';
import { getFirestore, Timestamp, Firestore } from 'firebase-admin/firestore';

const PROJECT = 'demo-bloodconnect';
const FN_HOST = process.env.FUNCTIONS_EMULATOR_HOST_TEST ?? '127.0.0.1:5001';
const AUTH_HOST = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? '127.0.0.1:9099';
const REGION = 'asia-south1';
const DAY = 86_400_000;
const HOUR = 3_600_000;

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
    name: label,
    bloodGroup: 'O+',
    role: 'user',
    isDonor: true,
    isReceiver: true,
    isAvailable: true,
    lastDonationDate: null,
    accountStatus: 'active',
    notificationPrefs: {},
    createdAt: Timestamp.now(),
    ...extra,
  });
  return u;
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

async function rejects(p: Promise<unknown>, code: string, msg?: RegExp) {
  await assert.rejects(p, (e: unknown) => {
    assert.ok(e instanceof CallError, String(e));
    assert.equal(e.code, code, e.message);
    if (msg) assert.match(e.message, msg);
    return true;
  });
}

const get = async (path: string) => (await db.doc(path).get()).data() ?? {};
const auditCount = async (actorId: string, action: string) =>
  (await db.collection('audit_logs').where('actorId', '==', actorId).where('action', '==', action).get()).size;
const iso = (ms: number) => new Date(ms).toISOString();
const appt = (extra: Record<string, unknown> = {}) => ({
  hospitalName: 'Mayo Hospital',
  lat: 31.57,
  lng: 74.31,
  scheduledAt: iso(Date.now() + 3 * DAY),
  age: 30,
  weightKg: 70,
  ...extra,
});

// --------------------------------------------------------------------------

test('createAppointment validates self-check, time and eligibility; one active at a time; cancel', async () => {
  const d = await makeUser('ap-d');
  const other = await makeUser('ap-o');
  await rejects(call('createAppointment', appt()), 'unauthenticated');
  await rejects(call('createAppointment', appt({ age: 17 }), d), 'invalid-argument', /18–65/);
  await rejects(call('createAppointment', appt({ weightKg: 45 }), d), 'invalid-argument', /50 kg/);
  await rejects(call('createAppointment', appt({ scheduledAt: iso(Date.now() - HOUR) }), d), 'failed-precondition', /30 minutes/);
  await rejects(call('createAppointment', appt({ scheduledAt: iso(Date.now() + 61 * DAY) }), d), 'failed-precondition', /60 days/);
  await rejects(call('createAppointment', appt({ extra: 1 }), d), 'invalid-argument');

  const r = await call<{ appointmentId: string }>('createAppointment', appt(), d);
  const a = await get(`donation_appointments/${r.appointmentId}`);
  assert.equal(a.donorId, d.uid);
  assert.equal(a.status, 'scheduled');
  assert.deepEqual(a.selfCheck, { age: 30, weightKg: 70, declared: true });
  assert.equal(a.hospitalId, null);
  await rejects(call('createAppointment', appt(), d), 'failed-precondition', /upcoming appointment/);

  await rejects(call('cancelAppointment', { appointmentId: r.appointmentId }, other), 'permission-denied');
  await call('cancelAppointment', { appointmentId: r.appointmentId }, d);
  assert.equal((await get(`donation_appointments/${r.appointmentId}`)).status, 'cancelled');
  await rejects(call('cancelAppointment', { appointmentId: r.appointmentId }, d), 'failed-precondition');
  // After cancelling, a new booking is allowed.
  await call('createAppointment', appt(), d);
});

test('createAppointment enforces the 90-day rule and donor role', async () => {
  const last = Date.now() - 80 * DAY;
  const d = await makeUser('ap-recent', { lastDonationDate: Timestamp.fromMillis(last) });
  await rejects(call('createAppointment', appt(), d), 'failed-precondition', /90-day rule/);
  await call('createAppointment', appt({ scheduledAt: iso(Date.now() + 12 * DAY) }), d);
  const recv = await makeUser('ap-recv', { isDonor: false });
  await rejects(call('createAppointment', appt(), recv), 'failed-precondition', /Only donors/);
});

test('hospitals: admin-only manageHospital with audit; suggestions; appointment uses listed hospital', async () => {
  const admin = await makeUser('h-adm', { role: 'admin' });
  const user = await makeUser('h-usr');
  const hospital = { name: `Test Hospital ${run}`, city: 'Lahore', address: 'Road 1', lat: 31.5, lng: 74.3 };
  await rejects(call('manageHospital', { action: 'create', hospital }, user), 'permission-denied');

  const s = await call<{ suggestionId: string }>('suggestHospital', { name: 'New Clinic', address: 'X', lat: 31.4, lng: 74.2 }, user);
  assert.equal((await get(`hospital_suggestions/${s.suggestionId}`)).status, 'pending');

  const h = await call<{ hospitalId: string }>('manageHospital', { action: 'create', hospital, suggestionId: s.suggestionId }, admin);
  const doc = await get(`hospitals/${h.hospitalId}`);
  assert.equal(doc.nameLower, hospital.name.toLowerCase());
  assert.equal(doc.verified, false);
  assert.equal((await get(`hospital_suggestions/${s.suggestionId}`)).status, 'accepted');
  await call('manageHospital', { action: 'set_verified', hospitalId: h.hospitalId, verified: true }, admin);
  assert.equal((await get(`hospitals/${h.hospitalId}`)).verified, true);
  await rejects(call('manageHospital', { action: 'set_verified', hospitalId: h.hospitalId, verified: true }, user), 'permission-denied');
  assert.equal(await auditCount(admin.uid, 'create_hospital'), 1);
  assert.equal(await auditCount(admin.uid, 'set_verified_hospital'), 1);

  const d = await makeUser('h-don');
  const r = await call<{ appointmentId: string }>('createAppointment', appt({ hospitalId: h.hospitalId, hospitalName: undefined }), d);
  const a = await get(`donation_appointments/${r.appointmentId}`);
  assert.equal(a.hospitalId, h.hospitalId);
  assert.equal(a.hospitalName, hospital.name);
  assert.equal(a.lat, 31.5);

  await call('manageHospital', { action: 'delete', hospitalId: h.hospitalId }, admin);
  assert.equal((await db.doc(`hospitals/${h.hospitalId}`).get()).exists, false);
  assert.equal(await auditCount(admin.uid, 'delete_hospital'), 1);
});

test('manageBloodDrive: admin CRUD writes the shape the donor screen reads', async () => {
  const admin = await makeUser('bd-adm', { role: 'admin' });
  const user = await makeUser('bd-usr');
  const start = Date.now() + 2 * DAY;
  const drive = {
    title: 'Campus drive',
    location: 'UET Lahore',
    latitude: 31.57,
    longitude: 74.35,
    startDate: iso(start),
    endDate: iso(start + 6 * HOUR),
    bloodGroupsNeeded: ['O+', 'O-'],
    targetDonations: 50,
  };
  await rejects(call('manageBloodDrive', { action: 'create', drive }, user), 'permission-denied');
  const r = await call<{ driveId: string }>('manageBloodDrive', { action: 'create', drive }, admin);
  const doc = await get(`blood_drives/${r.driveId}`);
  assert.equal(doc.title, 'Campus drive');
  assert.ok(doc.startDate instanceof Timestamp);
  assert.equal((doc.startDate as Timestamp).toMillis(), Date.parse(iso(start)));
  assert.equal(doc.currentDonations, 0);
  await call('manageBloodDrive', { action: 'update', driveId: r.driveId, drive: { ...drive, currentDonations: 12 } }, admin);
  assert.equal((await get(`blood_drives/${r.driveId}`)).currentDonations, 12);
  await rejects(call('manageBloodDrive', { action: 'create', drive: { ...drive, endDate: drive.startDate } }, admin), 'invalid-argument');
  await call('manageBloodDrive', { action: 'delete', driveId: r.driveId }, admin);
  assert.equal((await db.doc(`blood_drives/${r.driveId}`).get()).exists, false);
  assert.equal(await auditCount(admin.uid, 'create_blood_drive'), 1);
});

test('runAppointmentReminders: 24 h reminder once, then missed / completed after 12 h', async () => {
  const { runAppointmentReminders } = await import('../../src/triggers/appointments');
  const d = await makeUser('rm-d');
  const done = await makeUser('rm-done', { lastDonationDate: Timestamp.fromMillis(Date.now() - 2 * HOUR) });
  const now = Date.now();
  const base = { hospitalName: 'Mayo', lat: 31, lng: 74, requestId: null, hospitalId: null, selfCheck: { age: 30, weightKg: 70 }, reminder24SentAt: null, reminder2SentAt: null };
  const soon = db.collection('donation_appointments').doc();
  await soon.set({ ...base, donorId: d.uid, status: 'scheduled', scheduledAt: Timestamp.fromMillis(now + 20 * HOUR), createdAt: Timestamp.fromMillis(now - 3 * DAY) });
  const old = db.collection('donation_appointments').doc();
  await old.set({ ...base, donorId: d.uid, status: 'scheduled', scheduledAt: Timestamp.fromMillis(now - 13 * HOUR), createdAt: Timestamp.fromMillis(now - 3 * DAY) });
  const kept = db.collection('donation_appointments').doc();
  await kept.set({ ...base, donorId: done.uid, status: 'scheduled', scheduledAt: Timestamp.fromMillis(now - 13 * HOUR), createdAt: Timestamp.fromMillis(now - 3 * DAY) });

  await runAppointmentReminders(new Date(now));
  await runAppointmentReminders(new Date(now)); // idempotent
  const notes = await db.collection('notifications').where('userId', '==', d.uid).where('type', '==', 'appointment_reminder').get();
  assert.equal(notes.size, 1);
  assert.equal(notes.docs[0].get('data').appointmentId, soon.id);
  assert.ok((await soon.get()).get('reminder24SentAt'));
  assert.equal((await old.get()).get('status'), 'missed');
  assert.equal((await kept.get()).get('status'), 'completed');
});
