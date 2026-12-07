/**
 * Donation appointments (docs/DATA_CONTRACT.md "v5 — Appointments, hospitals,
 * blood drives"; spec 6.2 "Schedule Donation").
 *
 * `donation_appointments/{id}` is server-written only. The donor picks a
 * hospital (listed `hospitals/{id}` or a place on the map), a time after their
 * next eligible day and within 60 days, and declares age + weight. The
 * self-check is stored as declared values; it is not medical clearance.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { col, db, REGION } from '../lib/admin';
import { requireActiveCaller, payload, optId, reqId, optString, reqNumber, bad } from '../lib/guard';
import { toDate } from '../domain/eligibility';
import { OPEN_REQUEST_STATUSES } from '../domain/workflow';
import { isActiveAppointment, scheduleTimeError, selfCheckError, MISSED_AFTER_MS } from '../domain/appointments';

const opts = { region: REGION };
export const appointments = () => db.collection('donation_appointments');

// -------------------------------------------------------- createAppointment
export const createAppointment = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['hospitalId', 'hospitalName', 'lat', 'lng', 'scheduledAt', 'requestId', 'age', 'weightKg']);
  if (caller.user.isDonor !== true) {
    throw new HttpsError('failed-precondition', 'Only donors can schedule a donation.');
  }
  const hospitalId = optId(p, 'hospitalId');
  const requestId = optId(p, 'requestId');
  const scheduledAtMs = typeof p.scheduledAt === 'string' ? Date.parse(p.scheduledAt) : NaN;
  if (!Number.isFinite(scheduledAtMs)) throw bad('Choose a date and time.');
  const check = selfCheckError(p.age, p.weightKg);
  if (check) throw bad(check);
  const age = p.age as number;
  const weightKg = Math.round((p.weightKg as number) * 10) / 10;

  // Hospital: a listed one wins over free-form name/coordinates.
  let hospitalName: string;
  let lat: number;
  let lng: number;
  if (hospitalId) {
    const h = await db.collection('hospitals').doc(hospitalId).get();
    if (!h.exists) throw new HttpsError('not-found', 'Hospital not found.');
    hospitalName = String(h.get('name') ?? '');
    lat = Number(h.get('lat'));
    lng = Number(h.get('lng'));
  } else {
    hospitalName = optString(p, 'hospitalName', 120);
    if (hospitalName.length < 2) throw bad('Choose a hospital.');
    lat = reqNumber(p, 'lat', -90, 90);
    lng = reqNumber(p, 'lng', -180, 180);
  }

  if (requestId) {
    const r = await col.request(requestId).get();
    if (!r.exists) throw new HttpsError('not-found', 'Request not found.');
    if (!(OPEN_REQUEST_STATUSES as readonly unknown[]).includes(r.get('status'))) {
      throw new HttpsError('failed-precondition', 'This request is no longer open.');
    }
  }

  const ref = appointments().doc();
  await db.runTransaction(async (tx) => {
    const nowMs = Date.now();
    const userSnap = await tx.get(col.users().doc(caller.uid));
    const why = scheduleTimeError(scheduledAtMs, toDate(userSnap.get('lastDonationDate')), nowMs);
    if (why) throw new HttpsError('failed-precondition', why);
    const mine = await tx.get(
      appointments()
        .where('donorId', '==', caller.uid)
        .where('scheduledAt', '>=', Timestamp.fromMillis(nowMs - MISSED_AFTER_MS))
        .orderBy('scheduledAt', 'desc')
        .limit(10),
    );
    if (mine.docs.some((d) => isActiveAppointment(d.get('status'), d.get('scheduledAt').toMillis(), nowMs))) {
      throw new HttpsError('failed-precondition', 'You already have an upcoming appointment. Cancel it to book another.');
    }
    tx.create(ref, {
      donorId: caller.uid,
      hospitalId: hospitalId ?? null,
      hospitalName,
      lat,
      lng,
      scheduledAt: Timestamp.fromMillis(scheduledAtMs),
      requestId: requestId ?? null,
      status: 'scheduled',
      selfCheck: { age, weightKg, declared: true },
      reminder24SentAt: null,
      reminder2SentAt: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  return { appointmentId: ref.id };
});

// -------------------------------------------------------- cancelAppointment
export const cancelAppointment = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['appointmentId']);
  const ref = appointments().doc(reqId(p, 'appointmentId'));
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'Appointment not found.');
    if (snap.get('donorId') !== caller.uid && !caller.isAdmin) {
      throw new HttpsError('permission-denied', 'You can only cancel your own appointments.');
    }
    if (snap.get('status') !== 'scheduled') {
      throw new HttpsError('failed-precondition', 'Only scheduled appointments can be cancelled.');
    }
    tx.update(ref, {
      status: 'cancelled',
      cancelledAt: FieldValue.serverTimestamp(),
      cancelledBy: caller.uid,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
  return {};
});
