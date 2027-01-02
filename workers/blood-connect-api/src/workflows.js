import agoraToken from 'agora-token';
import { sharedEdgeCache } from './cache.js';
import { sendPush } from './fcm.js';
import { FieldValue, FirestoreRestClient, FirestoreTimestamp } from './firestore_rest.js';
import {
  agoraUidFor,
  callDurationSec,
  callTransition,
  CALL_MAX_AGE_MS,
  CALL_RING_MS,
  CALL_TOKEN_TTL_SECONDS,
  channelFor,
  isBusyCall,
  isRingExpired,
  isStaleCall,
  LIVE_CALL_STATUSES,
} from './call_policy.js';
import {
  appointmentAction,
  closeAppointmentOutcome,
  isActiveAppointment,
  scheduleTimeError,
  selfCheckError,
} from './appointment_policy.js';
import { chatMessageBlocked, chatMessagePreview } from './chat_policy.js';
import { certificateResult, parseCertificateCode } from './certificate_policy.js';
import {
  lifetimeOf,
  redeemBlocker,
  spendableOf,
  validateRewardItem,
} from './reward_policy.js';
import { canTravel, travelTransition } from './travel_policy.js';
import {
  validateBloodDrive,
  validateHospital,
  validateSuggestion,
} from './hospital_policy.js';

const OPEN_STATUSES = ['pending', 'accepted', 'partially_fulfilled'];
const ASSIGNMENT_STATUSES = ['accepted', 'agreed', 'awaiting_confirmation'];
const { RtcRole, RtcTokenBuilder } = agoraToken;
export const SOS_RADIUS_STEPS_KM = [5, 10, 25, 50];
const ELIGIBILITY_MS = 90 * 86_400_000;
const DAY_MS = 86_400_000;
const DONATION_POINTS = 50;
const GROUPS = {
  'A+': ['A+', 'A-', 'O+', 'O-'],
  'A-': ['A-', 'O-'],
  'B+': ['B+', 'B-', 'O+', 'O-'],
  'B-': ['B-', 'O-'],
  'AB+': ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'],
  'AB-': ['A-', 'B-', 'AB-', 'O-'],
  'O+': ['O+', 'O-'],
  'O-': ['O-'],
};

class CallableError extends Error {
  constructor(code, message) {
    super(message);
    this.name = 'CallableError';
    this.code = code;
    this.publicStatus = true;
    this.status = ({
      'invalid-argument': 400,
      unauthenticated: 401,
      'permission-denied': 403,
      'not-found': 404,
      'already-exists': 409,
      'failed-precondition': 412,
      'resource-exhausted': 429,
    })[code] || 500;
  }
}

const fail = (code, message) => { throw new CallableError(code, message); };
const now = () => FirestoreTimestamp.now();
const millis = (value) => value?.toMillis ? value.toMillis() : typeof value === 'number' ? value : 0;
const isActive = (user) => user?.status === 'approved';
export const isEligible = (donor, time = Date.now()) =>
  !donor?.lastDonationDate || time - millis(donor.lastDonationDate) >= ELIGIBILITY_MS;
const normalizeBloodGroup = (value) =>
  typeof value === 'string' ? value.trim().toUpperCase().replace(/\s+/g, '') : '';
export const isCompatible = (donorGroup, recipientGroup) =>
  (GROUPS[normalizeBloodGroup(recipientGroup)] || []).includes(normalizeBloodGroup(donorGroup));
const inPakistan = (lat, lng) => Number.isFinite(lat) && Number.isFinite(lng)
  && lat >= 23.5 && lat <= 37.1 && lng >= 60.8 && lng <= 77.9;

export function distanceKm(lat1, lng1, lat2, lng2) {
  const radians = (degrees) => degrees * Math.PI / 180;
  const a = Math.sin(radians(lat2 - lat1) / 2) ** 2
    + Math.cos(radians(lat1)) * Math.cos(radians(lat2)) * Math.sin(radians(lng2 - lng1) / 2) ** 2;
  return 6371 * 2 * Math.asin(Math.sqrt(Math.min(1, a)));
}

function validateId(value, label = 'identifier') {
  if (typeof value !== 'string' || !value.length || value.length > 128 || value.includes('/')) {
    fail('invalid-argument', `Invalid ${label}.`);
  }
  return value;
}

function actorId(identity) {
  if (!identity?.uid) fail('unauthenticated', 'Sign in first.');
  return identity.uid;
}

async function actor(db, identity) {
  const uid = actorId(identity);
  const user = (await db.doc(`users/${uid}`).get()).data();
  if (!isActive(user)) fail('permission-denied', 'Active account required.');
  return { ...user, uid };
}

async function adminActor(db, identity) {
  const user = await actor(db, identity);
  if (user.role !== 'admin') fail('permission-denied', 'Only administrators can do this.');
  return user;
}

function assertPayloadFields(data, allowed) {
  if (!data || typeof data !== 'object' || Array.isArray(data)) {
    fail('invalid-argument', 'Invalid request payload.');
  }
  const extra = Object.keys(data).find((key) => !allowed.includes(key));
  if (extra) fail('invalid-argument', `Unexpected field: ${extra}.`);
}

function validateInput(validation, value, ...args) {
  try {
    return validation(value, ...args);
  } catch (error) {
    if (error?.code !== 'invalid-argument') throw error;
    fail('invalid-argument', error.message);
  }
}

function auditInTransaction(db, tx, actorId, event) {
  tx.create(db.collection('audit_logs').doc(), {
    ...event,
    actorId,
    createdAt: FieldValue.serverTimestamp(),
  });
}

export async function manageHospital(db, identity, data) {
  const admin = await adminActor(db, identity);
  assertPayloadFields(data, ['action', 'hospitalId', 'hospital', 'verified', 'suggestionId']);
  const actions = ['create', 'update', 'delete', 'set_verified', 'dismiss_suggestion'];
  if (!actions.includes(data.action)) fail('invalid-argument', 'Invalid hospital action.');
  const hospitalId = data.hospitalId == null || data.hospitalId === ''
    ? null
    : validateId(data.hospitalId, 'hospital ID');
  const suggestionId = data.suggestionId == null || data.suggestionId === ''
    ? null
    : validateId(data.suggestionId, 'suggestion ID');
  if (data.action === 'dismiss_suggestion') {
    if (!suggestionId) fail('invalid-argument', 'A suggestion ID is required.');
    await db.runTransaction(async (tx) => {
      const suggestionRef = db.doc(`hospital_suggestions/${suggestionId}`);
      const suggestionSnapshot = await tx.get(suggestionRef);
      const suggestion = suggestionSnapshot.data();
      if (!suggestion) fail('not-found', 'Suggestion not found.');
      if (suggestion.status !== 'pending') {
        fail('failed-precondition', 'This suggestion has already been reviewed.');
      }
      const timestamp = FieldValue.serverTimestamp();
      tx.update(suggestionRef, {
        status: 'dismissed',
        reviewedBy: admin.uid,
        reviewedAt: timestamp,
      });
      auditInTransaction(db, tx, admin.uid, {
        action: 'dismiss_hospital_suggestion',
        targetType: 'hospital_suggestion',
        targetId: suggestionId,
        title: suggestion.name || null,
      });
    });
    return {};
  }
  if (data.action !== 'create' && !hospitalId) {
    fail('invalid-argument', 'A hospital ID is required.');
  }
  const hospital = data.action === 'create' || data.action === 'update'
    ? validateInput(validateHospital, data.hospital)
    : null;
  if (data.action === 'set_verified' && typeof data.verified !== 'boolean') {
    fail('invalid-argument', 'verified must be true or false.');
  }
  const hospitalRef = data.action === 'create'
    ? db.collection('hospitals').doc()
    : db.doc(`hospitals/${hospitalId}`);
  const resultId = hospitalRef.id;
  await db.runTransaction(async (tx) => {
    const snapshot = data.action === 'create' ? null : await tx.get(hospitalRef);
    const suggestionRef = data.action === 'create' && suggestionId
      ? db.doc(`hospital_suggestions/${suggestionId}`)
      : null;
    const suggestionSnapshot = suggestionRef ? await tx.get(suggestionRef) : null;
    const current = snapshot?.data();
    if (data.action !== 'create' && !current) fail('not-found', 'Hospital not found.');
    if (suggestionSnapshot && suggestionSnapshot.data()?.status !== 'pending') {
      fail('failed-precondition', 'This suggestion has already been reviewed.');
    }

    const timestamp = FieldValue.serverTimestamp();
    if (data.action === 'create') {
      tx.create(hospitalRef, {
        ...hospital,
        createdAt: timestamp,
        createdBy: admin.uid,
        updatedAt: timestamp,
        updatedBy: admin.uid,
      });
      if (suggestionRef) {
        tx.update(suggestionRef, {
          status: 'accepted',
          hospitalId: resultId,
          reviewedBy: admin.uid,
          reviewedAt: timestamp,
        });
      }
    } else if (data.action === 'update') {
      tx.update(hospitalRef, {
        ...hospital,
        updatedAt: timestamp,
        updatedBy: admin.uid,
      });
    } else if (data.action === 'set_verified') {
      tx.update(hospitalRef, {
        verified: data.verified,
        updatedAt: timestamp,
        updatedBy: admin.uid,
      });
    } else {
      tx.delete(hospitalRef);
    }
    auditInTransaction(db, tx, admin.uid, {
      action: `${data.action}_hospital`,
      targetType: 'hospital',
      targetId: resultId,
      title: hospital?.name ?? current?.name ?? null,
      ...(data.action === 'set_verified' ? { verified: data.verified } : {}),
      ...(suggestionId ? { suggestionId } : {}),
    });
  });
  return { hospitalId: resultId };
}

export async function suggestHospital(db, identity, data) {
  const user = await actor(db, identity);
  assertPayloadFields(data, ['name', 'address', 'city', 'lat', 'lng']);
  const suggestion = validateInput(validateSuggestion, data);
  const suggestionRef = db.collection('hospital_suggestions').doc();
  const rateLimitRef = db.doc(`rate_limits/hospital_suggestion_${user.uid}`);
  const currentTime = Date.now();
  await db.runTransaction(async (tx) => {
    const rateLimitSnapshot = await tx.get(rateLimitRef);
    const timestamps = (rateLimitSnapshot.data()?.timestamps || [])
      .filter((timestamp) => timestamp > currentTime - DAY_MS);
    if (timestamps.length >= 10) {
      fail('resource-exhausted', 'You have sent many suggestions today. Try again tomorrow.');
    }
    tx.set(rateLimitRef, {
      uid: user.uid,
      action: 'hospital_suggestion',
      timestamps: [...timestamps, currentTime],
      updatedAt: FieldValue.serverTimestamp(),
    });
    tx.create(suggestionRef, {
      ...suggestion,
      suggestedBy: user.uid,
      status: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    });
  });
  return { suggestionId: suggestionRef.id };
}

export async function manageBloodDrive(db, identity, data) {
  const admin = await adminActor(db, identity);
  assertPayloadFields(data, ['action', 'driveId', 'drive']);
  if (!['create', 'update', 'delete'].includes(data.action)) {
    fail('invalid-argument', 'Invalid blood drive action.');
  }
  const driveId = data.driveId == null || data.driveId === ''
    ? null
    : validateId(data.driveId, 'blood drive ID');
  if (data.action !== 'create' && !driveId) {
    fail('invalid-argument', 'A blood drive ID is required.');
  }
  const fields = data.action === 'delete'
    ? null
    : validateInput(validateBloodDrive, data.drive, Date.now());
  const driveRef = data.action === 'create'
    ? db.collection('blood_drives').doc()
    : db.doc(`blood_drives/${driveId}`);
  const resultId = driveRef.id;
  await db.runTransaction(async (tx) => {
    const snapshot = data.action === 'create' ? null : await tx.get(driveRef);
    const current = snapshot?.data();
    const hospitalRef = fields?.hospitalId
      ? db.doc(`hospitals/${fields.hospitalId}`)
      : null;
    const hospitalSnapshot = hospitalRef ? await tx.get(hospitalRef) : null;
    if (data.action !== 'create' && !current) fail('not-found', 'Blood drive not found.');
    if (hospitalSnapshot && !hospitalSnapshot.data()) fail('not-found', 'Hospital not found.');

    const timestamp = FieldValue.serverTimestamp();
    if (data.action === 'create') {
      tx.create(driveRef, {
        ...fields,
        createdAt: timestamp,
        createdBy: admin.uid,
        updatedAt: timestamp,
        updatedBy: admin.uid,
      });
    } else if (data.action === 'update') {
      tx.update(driveRef, {
        ...fields,
        updatedAt: timestamp,
        updatedBy: admin.uid,
      });
    } else {
      tx.delete(driveRef);
    }
    auditInTransaction(db, tx, admin.uid, {
      action: `${data.action}_blood_drive`,
      targetType: 'blood_drive',
      targetId: resultId,
      title: fields?.title ?? current?.title ?? null,
    });
  });
  return { driveId: resultId };
}

export async function createAppointment(db, identity, data) {
  const user = await actor(db, identity);
  if (user.isDonor !== true) {
    fail('failed-precondition', 'Only donors can schedule a donation.');
  }
  await rateLimit(db, `appointment_create_${user.uid}`, 10);
  const hospitalId = data?.hospitalId == null || data.hospitalId === ''
    ? null
    : validateId(data.hospitalId, 'hospital ID');
  const requestId = data?.requestId == null || data.requestId === ''
    ? null
    : validateId(data.requestId, 'request ID');
  const scheduledAtMs = typeof data?.scheduledAt === 'string'
    ? Date.parse(data.scheduledAt)
    : NaN;
  if (!Number.isFinite(scheduledAtMs)) fail('invalid-argument', 'Choose a date and time.');
  const checkError = selfCheckError(data?.age, data?.weightKg);
  if (checkError) fail('invalid-argument', checkError);

  const customHospital = hospitalId
    ? null
    : {
      name: text(data?.hospitalName, 120, true),
      latitude: data?.lat,
      longitude: data?.lng,
    };
  if (customHospital && (
    customHospital.name.trim().length < 2
    || !Number.isFinite(customHospital.latitude)
    || customHospital.latitude < 23.5
    || customHospital.latitude > 37.1
    || !Number.isFinite(customHospital.longitude)
    || customHospital.longitude < 60.8
    || customHospital.longitude > 77.9
  )) {
    fail('invalid-argument', 'Choose a hospital inside Pakistan.');
  }

  const appointmentRef = db.collection('donation_appointments').doc();
  await db.runTransaction(async (tx) => {
    const userSnapshot = await tx.get(db.doc(`users/${user.uid}`));
    const currentUser = userSnapshot.data();
    if (currentUser?.status !== 'approved' || currentUser.isDonor !== true) {
      fail('failed-precondition', 'An active donor account is required.');
    }
    let hospital = customHospital;
    if (hospitalId) {
      const hospitalSnapshot = await tx.get(db.doc(`hospitals/${hospitalId}`));
      const hospitalData = hospitalSnapshot.data();
      if (!hospitalData) fail('not-found', 'Hospital not found.');
      hospital = {
        name: typeof hospitalData.name === 'string' ? hospitalData.name : '',
        latitude: hospitalData.latitude ?? hospitalData.lat,
        longitude: hospitalData.longitude ?? hospitalData.lng,
      };
    }
    if (hospital.name.trim().length < 2
        || !Number.isFinite(hospital.latitude) || hospital.latitude < 23.5
        || hospital.latitude > 37.1 || !Number.isFinite(hospital.longitude)
        || hospital.longitude < 60.8 || hospital.longitude > 77.9) {
      fail('invalid-argument', 'Choose a hospital inside Pakistan.');
    }
    if (requestId) {
      const requestSnapshot = await tx.get(db.doc(`blood_requests/${requestId}`));
      const request = requestSnapshot.data();
      if (!request) fail('not-found', 'Request not found.');
      assertOpen(request);
    }
    const currentTime = Date.now();
    const timeError = scheduleTimeError(
      scheduledAtMs,
      currentUser.lastDonationDate,
      currentTime,
    );
    if (timeError) fail('failed-precondition', timeError);

    const existing = await tx.get(
      db.collection('donation_appointments').where('donorId', '==', user.uid),
    );
    if (existing.docs.some((doc) =>
      isActiveAppointment(doc.data().status, doc.data().scheduledAt, currentTime))) {
      fail(
        'failed-precondition',
        'You already have an upcoming appointment. Cancel it to book another.',
      );
    }

    const timestamp = now();
    tx.update(userSnapshot.ref, { activeAppointmentId: appointmentRef.id });
    tx.create(appointmentRef, {
      donorId: user.uid,
      hospitalId,
      hospitalName: hospital.name.trim(),
      lat: hospital.latitude,
      lng: hospital.longitude,
      scheduledAt: FirestoreTimestamp.fromMillis(scheduledAtMs),
      requestId,
      status: 'scheduled',
      selfCheck: {
        age: data.age,
        weightKg: Math.round(data.weightKg * 10) / 10,
        declared: true,
      },
      reminder24SentAt: null,
      reminder2SentAt: null,
      createdAt: timestamp,
      updatedAt: timestamp,
    });
  });
  return { appointmentId: appointmentRef.id };
}

export async function cancelAppointment(db, identity, data) {
  const user = await actor(db, identity);
  const appointmentId = validateId(data?.appointmentId, 'appointment ID');
  const appointmentRef = db.doc(`donation_appointments/${appointmentId}`);
  await db.runTransaction(async (tx) => {
    const snapshot = await tx.get(appointmentRef);
    const appointment = snapshot.data();
    if (!appointment) fail('not-found', 'Appointment not found.');
    if (appointment.donorId !== user.uid && user.role !== 'admin') {
      fail('permission-denied', 'You can only cancel your own appointments.');
    }
    if (appointment.status !== 'scheduled') {
      fail('failed-precondition', 'Only scheduled appointments can be cancelled.');
    }
    const donorRef = db.doc(`users/${appointment.donorId}`);
    const donorSnapshot = await tx.get(donorRef);
    if (donorSnapshot.data()?.status !== 'approved') {
      fail('permission-denied', 'Active account required.');
    }
    const timestamp = now();
    tx.update(appointmentRef, {
      status: 'cancelled',
      cancelledAt: timestamp,
      cancelledBy: user.uid,
      updatedAt: timestamp,
    });
    if (donorSnapshot.data()?.activeAppointmentId === appointmentId) {
      tx.update(donorRef, { activeAppointmentId: FieldValue.delete() });
    }
  });
  return {};
}

function assignments(request) {
  const result = { ...(request?.commitments || {}) };
  const ids = [
    ...(Array.isArray(request?.acceptedDonorIds) ? request.acceptedDonorIds : []),
    request?.acceptedDonorId,
  ];
  for (const uid of ids) {
    if (typeof uid === 'string' && uid && !Object.hasOwn(result, uid)) {
      result[uid] = { status: 'accepted', name: 'Assigned donor' };
    }
  }
  return result;
}

function participants(request) {
  const current = assignments(request);
  const activeIds = Object.keys(current).filter((uid) => ASSIGNMENT_STATUSES.includes(current[uid]?.status)
    || current[uid]?.status === 'completed');
  const existing = (request?.participantIds || []).filter((uid) =>
    uid === request.requesterId || !current[uid] || activeIds.includes(uid));
  return [...new Set([...existing, request.requesterId, ...activeIds])];
}

function isExpired(request) {
  const deadline = millis(request?.requiredBy);
  return deadline > 0 && deadline <= Date.now();
}

function actionable(request) {
  return !!request && request.reviewStatus !== 'rejected'
    && OPEN_STATUSES.includes(request.status) && !isExpired(request);
}

function assertOpen(request) {
  if (!actionable(request)) fail('failed-precondition', 'This request is closed or expired.');
}

function text(value, max, required = false) {
  if (value == null && !required) return '';
  if (typeof value !== 'string') {
    fail('invalid-argument', 'Check the required text fields.');
  }
  const cleaned = value
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, '')
    .replace(/[<>]/g, '')
    .trim();
  if (cleaned.length > max || (required && !cleaned)) {
    fail('invalid-argument', 'Check the required text fields.');
  }
  return cleaned;
}

function validateCoordinates(data) {
  if (!inPakistan(data.latitude, data.longitude)) {
    fail('invalid-argument', 'Select a location inside Pakistan.');
  }
}

function radiusKm(value) {
  if (value == null) return 5;
  if (typeof value !== 'number' || !Number.isFinite(value)) {
    fail('invalid-argument', 'Select a valid search radius.');
  }
  return Math.min(1000, Math.max(5, value));
}

function serialize(value) {
  if (value?.toMillis) return value.toMillis();
  if (Array.isArray(value)) return value.map(serialize);
  if (value && typeof value === 'object') {
    return Object.fromEntries(Object.entries(value).map(([key, nested]) => [key, serialize(nested)]));
  }
  return value;
}

function requestSummary(request, requestId, viewer) {
  const result = {
    id: requestId,
    bloodGroup: request.bloodGroup,
    hospitalName: request.hospitalName,
    quantity: request.quantity,
    donatedUnits: request.donatedUnits || 0,
    remainingUnits: request.remainingUnits ?? request.quantity,
    urgency: request.urgency,
    status: isExpired(request) && OPEN_STATUSES.includes(request.status) ? 'expired' : request.status,
    reviewStatus: request.reviewStatus || null,
    requiredBy: request.requiredBy,
    createdAt: request.createdAt,
  };
  if (viewer && Number.isFinite(viewer.latitude) && Number.isFinite(viewer.longitude)
      && Number.isFinite(request.latitude) && Number.isFinite(request.longitude)) {
    result.distanceKm = distanceKm(viewer.latitude, viewer.longitude, request.latitude, request.longitude);
    result.latitude = Math.round(request.latitude * 100) / 100;
    result.longitude = Math.round(request.longitude * 100) / 100;
  }
  return serialize(result);
}

function addEvent(tx, requestRef, actor, action, detail = '') {
  tx.create(requestRef.collection('events').doc(), {
    actorId: actor,
    action,
    detail,
    createdAt: now(),
  });
}

function addNotification(tx, key, userId, requestId, title, body) {
  tx.set(tx.client.doc(`notifications/${key}`), {
    userId,
    relatedId: requestId,
    type: 'request_update',
    title,
    body,
    isRead: false,
    createdAt: now(),
  });
}

function upsertInTx(tx, ref, exists, payload) {
  if (typeof tx.set === 'function') {
    tx.set(ref, payload);
  } else if (exists) {
    tx.update(ref, payload);
  } else {
    tx.create(ref, payload);
  }
}

async function rateLimit(db, key, maximum, windowMs = 3_600_000) {
  await db.runTransaction(async (tx) => {
    const ref = db.doc(`rate_limits/${key}`);
    const snap = await tx.get(ref);
    const data = snap.data();
    const nowMs = Date.now();
    const timestamps = (data?.timestamps || []).filter((value) => value > nowMs - windowMs);
    if (timestamps.length >= maximum) fail('resource-exhausted', 'Too many attempts. Please try again later.');
    upsertInTx(tx, ref, snap.exists, { timestamps: [...timestamps, nowMs] });
  });
}

const IDEMPOTENT_WORKFLOWS = new Set([
  'createBloodRequest',
  'createSosAlert',
  'confirmDonation',
  'createVoiceCallSession',
  'redeemReward',
  'submitReport',
  'notifyRequest',
]);
const IDEMPOTENCY_TTL_MS = 86_400_000;
const IDEMPOTENCY_LOCK_TTL_MS = 60_000;

export async function withIdempotency(db, identity, workflow, rawKey, execute) {
  if (!rawKey || !identity?.uid || !IDEMPOTENT_WORKFLOWS.has(workflow)) {
    return execute();
  }
  if (typeof rawKey !== 'string' || !/^[A-Za-z0-9_:-]{8,128}$/.test(rawKey)) {
    fail('invalid-argument', 'Invalid idempotency key format.');
  }
  const cacheRef = db.doc(`idempotency_keys/${identity.uid}_${workflow}_${rawKey}`);
  const claim = await db.runTransaction(async (tx) => {
    const snap = await tx.get(cacheRef);
    const nowMs = Date.now();
    if (snap.exists) {
      const saved = snap.data() || {};
      if (saved.status === 'completed'
          && nowMs - Number(saved.createdAtMs || 0) < IDEMPOTENCY_TTL_MS
          && saved.result) {
        return { replay: true, result: { ...saved.result, idempotentReplay: true } };
      }
      if (saved.status === 'in_progress'
          && nowMs - Number(saved.lockedAtMs || 0) < IDEMPOTENCY_LOCK_TTL_MS) {
        fail('already-exists', 'This request is already being processed. Please wait and retry.');
      }
    }
    upsertInTx(tx, cacheRef, snap.exists, {
      status: 'in_progress',
      workflow,
      uid: identity.uid,
      lockedAtMs: nowMs,
    });
    return { replay: false };
  });
  if (claim.replay) return claim.result;

  let result;
  try {
    result = await execute();
  } catch (error) {
    try {
      await cacheRef.delete();
    } catch (_) {
      // Lock also expires automatically after IDEMPOTENCY_LOCK_TTL_MS.
    }
    throw error;
  }

  try {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(cacheRef);
      upsertInTx(tx, cacheRef, snap.exists, {
        status: 'completed',
        workflow,
        uid: identity.uid,
        createdAtMs: Date.now(),
        result: serialize(result),
      });
    });
  } catch (error) {
    console.warn('Idempotency completion write failed:', error?.message || error);
  }
  return result;
}

function scheduleBackground(options, task) {
  const promise = Promise.resolve()
    .then(task)
    .catch((error) => {
      console.error('Blood Connect background task failed:', error?.message || error);
    });
  if (typeof options?.waitUntil === 'function') {
    options.waitUntil(promise);
  }
}

function liveChat(conversation, request, senderId) {
  const ids = conversation?.participantIds;
  const donorId = ids?.find((id) => id !== request?.requesterId);
  const assignment = assignments(request)[donorId];
  return actionable(request)
    && Array.isArray(ids)
    && ids.length === 2
    && new Set(ids).size === 2
    && ids.includes(senderId)
    && ids.includes(request.requesterId)
    && !(conversation.blockedUserIds || []).includes(senderId)
    && ASSIGNMENT_STATUSES.includes(assignment?.status);
}

async function chatContext(db, identity, data) {
  const user = await actor(db, identity);
  const conversationId = validateId(data?.conversationId, 'conversation');
  const ref = db.doc(`conversations/${conversationId}`);
  const conversation = (await ref.get()).data();
  if (!conversation || !Array.isArray(conversation.participantIds)
      || !conversation.participantIds.includes(user.uid)) {
    fail('permission-denied', 'Conversation unavailable.');
  }
  const otherId = conversation.participantIds.find((uid) => uid !== user.uid);
  if (!otherId) fail('failed-precondition', 'Conversation has no other participant.');
  const request = conversation.requestId
    ? (await db.doc(`blood_requests/${conversation.requestId}`).get()).data()
    : null;
  return { user, conversationId, conversation, ref, otherId, request };
}

function notificationId(value) {
  if (typeof value !== 'string' || !value.length || value.length > 500 || value.includes('/')) {
    fail('invalid-argument', 'Invalid notification ID.');
  }
  return value;
}

function notificationRecord(userId, payload) {
  return {
    userId,
    relatedId: payload.relatedId || null,
    type: payload.type || 'general',
    title: payload.title || 'Smart Blood Bank',
    body: payload.body || '',
    isRead: false,
    createdAt: now(),
    pushSentDirectly: true,
    pushStatus: 'pending',
  };
}

async function endCallsInTransaction(db, tx, requestId, donorId, endReason) {
  let query = db.collection('callSessions')
    .where('requestId', '==', requestId)
    .where('status', 'in', LIVE_CALL_STATUSES)
    .limit(100);
  if (donorId) query = query.where('donorId', '==', donorId);
  const liveCalls = await tx.get(query);
  const nowMs = Date.now();
  for (const snapshot of liveCalls.docs) {
    const call = snapshot.data();
    if (!LIVE_CALL_STATUSES.includes(call.status)) continue;
    tx.update(snapshot.ref, {
      status: 'ended',
      endReason,
      endedAt: FirestoreTimestamp.fromMillis(nowMs),
      endedBy: null,
      durationSec: callDurationSec(call, nowMs),
    });
  }
}

export async function notify(db, env, userId, payload, options = {}) {
  const id = notificationId(options.id || payload.notificationId || crypto.randomUUID());
  const ref = db.doc(`notifications/${id}`);
  if (options.transaction) {
    options.transaction.create(ref, notificationRecord(userId, payload));
    return { notificationId: id, deliveryPending: true };
  }
  if (options.record !== false) {
    const existing = await ref.get();
    if (!existing.exists) {
      try {
        await ref.create(notificationRecord(userId, payload));
      } catch (error) {
        if (error.status !== 409 && error.code !== 'ALREADY_EXISTS') throw error;
      }
    }
  }
  const claimed = await db.runTransaction(async (tx) => {
    const current = await tx.get(ref);
    if (!current.exists || current.data().pushStatus === 'sending') return null;
    if (current.data().pushStatus === 'sent') return 'already-sent';
    tx.update(ref, { pushStatus: 'sending' });
    return 'claimed';
  });
  if (claimed === 'already-sent') return { notificationId: id, sent: true, reason: 'already-sent' };
  if (claimed !== 'claimed') return { notificationId: id, sent: false, reason: 'already-processing' };

  try {
    const userRef = db.doc(`users/${userId}`);
    const user = (await userRef.get()).data();
    if (!user) {
      await ref.update({ pushStatus: 'user-not-found' });
      return { notificationId: id, sent: false, reason: 'user-not-found' };
    }
    if (!notificationAllowed(user, payload.type)) {
      await ref.update({ pushStatus: 'opted_out' });
      return { notificationId: id, sent: false, reason: 'user-opted-out' };
    }
    const devices = await userRef.collection('devices').get();
    const legacy = await userRef.collection('private').doc('device').get();
    const refs = [...devices.docs, ...(legacy.exists ? [legacy] : [])];
    const tokens = new Set();
    let attempted = false;
    let sent = false;
    for (const device of refs) {
      const token = device.data()?.fcmToken;
      if (typeof token !== 'string' || !token || tokens.has(token)) continue;
      tokens.add(token);
      attempted = true;
      for (let attempt = 0; attempt < 3; attempt++) {
        let result;
        let sendError;
        try {
          result = await sendPush(env, token, {
            title: payload.title || 'Smart Blood Bank',
            body: payload.body || '',
            data: { type: payload.type || 'general', relatedId: payload.relatedId || '', ...(payload.data || {}) },
          });
          sendError = null;
        } catch (error) {
          sendError = error;
        }
        if (result?.delivered) {
          sent = true;
          break;
        }
        if (result?.circuitOpen) {
          console.warn('FCM circuit open; skipping remaining retry attempts for token.');
          break;
        }
        if (result?.invalidToken) {
          const current = (await device.ref.get()).data();
          if (current?.fcmToken === token) await device.ref.delete();
          break;
        }
        if (attempt < 2) await new Promise((resolve) => setTimeout(resolve, 500 * (2 ** attempt)));
        else if (sendError) console.warn('FCM delivery failed after retries:', sendError.message);
        else if (!result?.delivered) console.warn('FCM delivery failed after retries with HTTP status:', result?.status);
      }
    }
    const reason = sent ? 'sent' : attempted ? 'max-retries-exceeded' : 'no-token';
    await ref.update({ pushStatus: sent ? 'sent' : attempted ? 'failed' : 'no_token' });
    return { notificationId: id, sent, reason };
  } catch (error) {
    await ref.update({ pushStatus: 'failed' });
    throw error;
  }
}

async function notifyChatMessage(db, env, identity, data) {
  const senderId = actorId(identity);
  await rateLimit(db, `chat_notify_${senderId}`, 60, 5 * 60_000);
  const conversationId = validateId(data?.conversationId, 'conversation');
  const messageId = validateId(data?.messageId, 'message');
  const conversationRef = db.doc(`conversations/${conversationId}`);
  const messageRef = conversationRef.collection('messages').doc(messageId);
  const notificationRef = db.doc(`notifications/chat_${conversationId}_${messageId}`);
  const notificationKey = `chat_${conversationId}_${messageId}`;
  const recipientId = await db.runTransaction(async (tx) => {
    const [conversationSnapshot, messageSnapshot] = await Promise.all([
      tx.get(conversationRef),
      tx.get(messageRef),
    ]);
    const conversation = conversationSnapshot.data();
    const message = messageSnapshot.data();
    const ids = conversation?.participantIds;
    if (!conversation || !message || !Array.isArray(ids) || ids.length !== 2
        || new Set(ids).size !== 2 || !ids.includes(senderId)) {
      fail('permission-denied', 'Conversation or message unavailable.');
    }
    if (message.senderId !== senderId) fail('permission-denied', 'Only the message sender can notify this conversation.');
    if (chatMessageBlocked(conversation, senderId)) return null;
    const recipient = ids.find((id) => id !== senderId);
    const [senderSnapshot, recipientSnapshot, requestSnapshot, existing] = await Promise.all([
      tx.get(db.doc(`users/${senderId}`)),
      tx.get(db.doc(`users/${recipient}`)),
      tx.get(db.doc(`blood_requests/${conversation.requestId}`)),
      tx.get(notificationRef),
    ]);
    if (!isActive(senderSnapshot.data()) || !isActive(recipientSnapshot.data())
        || !liveChat(conversation, requestSnapshot.data(), senderId)) return null;
    if (existing.exists) return null;
    tx.update(conversationRef, {
      [`unread.${recipient}`]: FieldValue.increment(1),
      lastMessage: chatMessagePreview(message),
      lastMessageAt: now(),
      lastMessageSenderId: senderId,
      updatedAt: now(),
    });
    await notify(db, env, recipient, {
      type: 'chat_message',
      relatedId: conversationId,
      title: 'New message',
      body: 'Open the app to view your message.',
    }, { id: notificationKey, transaction: tx });
    return recipient;
  });
  if (!recipientId) return { notified: false };
  const delivery = await notify(db, env, recipientId, {
    type: 'chat_message',
    relatedId: conversationId,
    title: 'New message',
    body: 'Open the app to view your message.',
  }, { id: notificationKey, record: false });
  return { notified: true, sent: delivery.sent };
}

async function blockUser(db, identity, data) {
  const { user, ref, otherId, conversation, request } = await chatContext(db, identity, data);
  await rateLimit(db, `block_${user.uid}`, 30);
  await db.runTransaction(async (tx) => {
    const currentSnapshot = await tx.get(ref);
    const current = currentSnapshot.data();
    if (!currentSnapshot.exists) fail('not-found', 'Conversation unavailable.');
    if (request?.requesterId) {
      const donorId = request.requesterId === user.uid ? otherId : user.uid;
      await endCallsInTransaction(db, tx, request.id || conversation.requestId, donorId, 'blocked');
    }
    tx.update(ref, {
      [`blocks.${user.uid}`]: { blockedUserId: otherId, blockedAt: now() },
      blockedUserIds: [...new Set([...(current.blockedUserIds || []), otherId])],
    });
  });
  return { blocked: true };
}

async function unblockUser(db, identity, data) {
  const { user, ref, otherId } = await chatContext(db, identity, data);
  const conversation = (await ref.get()).data() || {};
  const blocks = { ...(conversation.blocks || {}) };
  delete blocks[user.uid];
  await ref.update({
    blocks,
    blockedUserIds: (conversation.blockedUserIds || []).filter((uid) => uid !== otherId),
  });
  return { blocked: false };
}

async function markConversationRead(db, identity, data) {
  const { user, ref } = await chatContext(db, identity, data);
  await ref.update({ [`unread.${user.uid}`]: 0 });
  return { read: true };
}

async function reportConversation(db, identity, data) {
  const { user, conversationId, otherId } = await chatContext(db, identity, data);
  const reason = typeof data?.reason === 'string' ? data.reason.trim() : '';
  if (!reason || reason.length > 1000) fail('invalid-argument', 'Reason must be 1-1000 characters.');
  await rateLimit(db, `chat_reports_${user.uid}`, 5);
  const key = `chat_report_${user.uid}_${conversationId}_${data.messageId || otherId}`;
  const reportId = key.replace(/[^A-Za-z0-9_-]/g, '_').slice(0, 150);
  const ref = db.doc(`misuse_reports/${reportId}`);
  if ((await ref.get()).exists) return { alreadyReported: true };
  await ref.create({
    reporterId: user.uid,
    reportedUserId: otherId,
    targetConversationId: conversationId,
    targetMessageId: typeof data.messageId === 'string' ? data.messageId : null,
    title: 'Chat report',
    description: reason.slice(0, 1000),
    category: typeof data.category === 'string' ? data.category.slice(0, 50) : null,
    status: 'pending',
    reportedAt: now(),
  });
  return { reported: true };
}

async function sharePhoneNumber(db, env, identity, data) {
  if (data?.confirm !== true) fail('failed-precondition', 'Explicit confirmation is required.');
  const { user, conversationId, ref, otherId } = await chatContext(db, identity, data);
  await rateLimit(db, `share_phone_${user.uid}`, 20);
  const messageId = crypto.randomUUID();
  const messageRef = ref.collection('messages').doc(messageId);
  const notificationKey = `chat_${conversationId}_${messageId}`;
  await db.runTransaction(async (tx) => {
    const conversationSnapshot = await tx.get(ref);
    const currentConversation = conversationSnapshot.data();
    const currentOtherId = currentConversation?.participantIds?.find((uid) => uid !== user.uid);
    if (!currentOtherId || currentOtherId !== otherId) {
      fail('permission-denied', 'Conversation unavailable.');
    }
    const [requestSnapshot, senderSnapshot, receiverSnapshot, contactSnapshot, existing] = await Promise.all([
      tx.get(db.doc(`blood_requests/${currentConversation.requestId}`)),
      tx.get(db.doc(`users/${user.uid}`)),
      tx.get(db.doc(`users/${currentOtherId}`)),
      tx.get(db.doc(`users/${user.uid}/private/contact`)),
      tx.get(db.doc(`notifications/${notificationKey}`)),
    ]);
    if (senderSnapshot.data()?.status !== 'approved' || receiverSnapshot.data()?.status !== 'approved'
        || !liveChat(currentConversation, requestSnapshot.data(), user.uid)) {
      fail('permission-denied', 'Conversation is read-only.');
    }
    const contact = contactSnapshot.data();
    if (!contact?.phoneNumber) fail('failed-precondition', 'No verified phone number is available.');
    if (existing.exists) return;
    tx.create(messageRef, {
      senderId: user.uid,
      type: 'phone_share',
      sharedWith: currentOtherId,
      phoneNumber: contact.phoneNumber,
      body: 'Phone number shared by participant.',
      createdAt: FieldValue.serverTimestamp(),
    });
    tx.update(ref, { [`unread.${currentOtherId}`]: FieldValue.increment(1) });
    await notify(db, env, currentOtherId, {
      type: 'chat_message',
      relatedId: conversationId,
      title: 'New message',
      body: 'Open the app to view your message.',
    }, { id: notificationKey, transaction: tx });
  });
  await notify(db, env, otherId, {
    type: 'chat_message',
    relatedId: conversationId,
    title: 'New message',
    body: 'Open the app to view your message.',
  }, { id: notificationKey, record: false });
  return { shared: true };
}

function stopLiveLocation(tx, snapshot, reason) {
  if (!snapshot?.exists || snapshot.data()?.active !== true) return;
  tx.update(snapshot.ref, {
    active: false,
    stoppedReason: reason,
    stoppedAt: now(),
  });
}

export async function updateTravelStatus(db, identity, data) {
  const user = await actor(db, identity);
  if (!user.isDonor) fail('permission-denied', 'Donor account required.');
  assertPayloadFields(data, ['requestId', 'status']);
  const requestId = validateId(data.requestId, 'request ID');
  const status = data.status;
  if (!['on_the_way', 'arrived'].includes(status)) {
    fail('invalid-argument', 'Invalid travel status.');
  }
  const requestRef = db.doc(`blood_requests/${requestId}`);
  const liveRef = db.doc(`live_locations/${requestId}_${user.uid}`);
  return db.runTransaction(async (tx) => {
    const [requestSnapshot, liveSnapshot] = await Promise.all([
      tx.get(requestRef),
      tx.get(liveRef),
    ]);
    const request = requestSnapshot.data();
    if (!request) fail('not-found', 'This request no longer exists.');
    assertOpen(request);
    const commitments = assignments(request);
    const commitment = commitments[user.uid];
    if (!commitment) fail('permission-denied', 'You have not committed to this request.');
    if (!canTravel(commitment.status)) {
      fail('failed-precondition', 'Agree to donate before starting your trip.');
    }
    const transition = travelTransition(commitment.travelStatus, status);
    if (transition === 'noop') return { travelStatus: status, changed: false };
    if (transition === 'invalid') {
      fail('failed-precondition', 'You have already arrived at the hospital.');
    }

    const stamp = now();
    commitments[user.uid] = {
      ...commitment,
      travelStatus: status,
      ...(status === 'on_the_way' ? { onTheWayAt: stamp } : { arrivedAt: stamp }),
      updatedAt: stamp,
    };
    tx.update(requestRef, { commitments, updatedAt: stamp });
    addEvent(tx, requestRef, user.uid, status);
    const donorName = commitment.name || user.name || 'Your donor';
    const hospitalName = request.hospitalName || 'the hospital';
    addNotification(
      tx,
      `travel_${status}_${requestId}_${user.uid}`,
      request.requesterId,
      requestId,
      status === 'on_the_way' ? 'Donor is on the way' : 'Donor has arrived',
      status === 'on_the_way'
        ? `${donorName} is on the way to ${hospitalName}.`
        : `${donorName} has arrived at ${hospitalName}.`,
    );
    if (status === 'arrived') stopLiveLocation(tx, liveSnapshot, 'arrived');
    return { travelStatus: status, changed: true };
  });
}

async function closeInternal(db, identity, requestId, system = false) {
  const ref = db.doc(`blood_requests/${validateId(requestId, 'request ID')}`);
  return db.runTransaction(async (tx) => {
    const requestSnapshot = await tx.get(ref);
    const request = requestSnapshot.data();
    const userSnapshot = system ? null : await tx.get(db.doc(`users/${identity.uid}`));
    const user = userSnapshot?.data();
    if (!request || (!system && (!isActive(user)
        || (request.requesterId !== identity.uid && user.role !== 'admin')))) {
      fail('permission-denied', 'Only the requester or administrator can close this request.');
    }
    if (system && !isExpired(request)) return { closed: false };
    if (!OPEN_STATUSES.includes(request.status)) return { closed: true };

    const accepted = Object.keys(assignments(request))
      .filter((uid) => ASSIGNMENT_STATUSES.includes(assignments(request)[uid].status));
    const donors = await Promise.all(accepted.map((uid) => tx.get(db.doc(`users/${uid}`))));
    const locations = await Promise.all(accepted.map((uid) =>
      tx.get(db.doc(`live_locations/${ref.id}_${uid}`))));
    await endCallsInTransaction(db, tx, ref.id, null, 'request_closed');
    const status = isExpired(request) ? 'expired' : 'cancelled';
    const commitments = assignments(request);
    for (const [index, donor] of donors.entries()) {
      commitments[donor.id] = { ...commitments[donor.id], status: 'released' };
      stopLiveLocation(tx, locations[index], 'request_closed');
      if (donor.exists && donor.data().activeRequestId === ref.id) {
        tx.update(donor.ref, { activeRequestId: FieldValue.delete() });
      }
      addNotification(
        tx,
        `closed_${ref.id}_${donor.id}`,
        donor.id,
        ref.id,
        'Request closed',
        `The request was ${status}. Your assignment has been released.`,
      );
    }
    tx.update(ref, { status, commitments, acceptedDonorIds: [], closedAt: now() });
    if (request.sosId) {
      tx.update(db.doc(`sosRequests/${request.sosId}`), {
        status,
        isResolved: true,
        resolvedAt: now(),
      });
    }
    addEvent(tx, ref, system ? 'system' : identity.uid, status);
    return { closed: true };
  });
}

export async function matchingDonors(
  db, latitude, longitude, bloodGroup, radius, resultLimit = 1000, cursorValue = null,
) {
  if (!inPakistan(latitude, longitude)) return { matches: [], cursor: null, scannedPages: 0 };
  const delta = radius / 110.574;
  const minLat = Math.max(-90, latitude - delta);
  const maxLat = Math.min(90, latitude + delta);
  const query = db.collection('users')
    .where('isDonor', '==', true)
    .where('isAvailable', '==', true)
    .where('status', '==', 'approved')
    .where('locationSharingEnabled', '==', true)
    .where('latitude', '>=', minLat)
    .where('latitude', '<=', maxLat)
    .orderBy('latitude')
    .orderBy('__name__')
    .limit(200);
  let cursor = null;
  let hasMore = false;
  let scannedPages = 0;
  const matches = [];
  const limit = Math.min(1000, Math.max(1, resultLimit));
  if (cursorValue != null) {
    const parts = typeof cursorValue === 'string' ? cursorValue.split('|') : [];
    const cursorLatitude = Number(parts[0]);
    const uid = parts[1];
    if (parts.length !== 2 || !parts[0].trim() || !uid || ['.', '..'].includes(uid)
        || uid.includes('/') || uid.length > 128 || !Number.isFinite(cursorLatitude)
        || cursorLatitude < minLat || cursorLatitude > maxLat) {
      fail('invalid-argument', 'Invalid search cursor.');
    }
    cursor = { latitude: cursorLatitude, id: uid };
  }
  while (scannedPages < 5) {
    const page = await (cursor ? query.startAfter(cursor.latitude, cursor.id) : query).get();
    scannedPages++;
    hasMore = page.size === 200;
    for (const [index, doc] of page.docs.entries()) {
      cursor = { latitude: doc.data().latitude, id: doc.id };
      const donor = doc.data();
      let stale = false;
      if (donor.activeRequestId) {
        const activeRequest = (await db.doc(`blood_requests/${donor.activeRequestId}`).get()).data();
        stale = !activeRequest || !OPEN_STATUSES.includes(activeRequest.status) || isExpired(activeRequest);
        if (stale) await doc.ref.update({ activeRequestId: FieldValue.delete() });
      }
      const complete = typeof donor.name === 'string' && donor.name.trim().length >= 2
        && typeof donor.bloodGroup === 'string'
        && Number.isFinite(donor.latitude) && Number.isFinite(donor.longitude);
      if (inPakistan(donor.latitude, donor.longitude) && complete
          && (!bloodGroup || isCompatible(donor.bloodGroup, bloodGroup))
          && isEligible(donor) && (donor.lastDonationDate != null || donor.isEligible !== false)
          && (!donor.activeRequestId || stale)
          && distanceKm(latitude, longitude, donor.latitude, donor.longitude) <= radius) {
        matches.push({
          uid: doc.id,
          data: donor,
          distanceKm: distanceKm(latitude, longitude, donor.latitude, donor.longitude),
        });
        if (matches.length >= limit) {
          hasMore = index < page.size - 1 || page.size === 200;
          break;
        }
      }
    }
    if (matches.length >= limit || page.size < 200) break;
  }
  return { matches, cursor: cursor && hasMore ? `${cursor.latitude}|${cursor.id}` : null, scannedPages };
}

function notificationAllowed(user, category) {
  if (!isActive(user) || user.notificationsEnabled === false) return false;
  if (!category) return true;
  const preference = category === 'donation_confirmed' || category === 'eligibilityReminders'
    ? 'rewardUpdates'
    : category === 'sos' ? 'sosAlerts' : category;
  return user.notificationPrefs?.[preference] !== false;
}

async function notifyUser(db, env, uid, { title, body, data }) {
  if (!(await db.doc(`users/${uid}`).get()).exists) {
    return { sent: false, reason: 'user-not-found' };
  }
  const result = await notify(db, env, uid, {
    title,
    body,
    type: data.type,
    relatedId: data.relatedId,
    data: {
      ...data,
      hospitalName: data.hospitalName || '',
      hospitalLocation: data.hospitalLocation || '',
      bloodGroup: data.bloodGroup || '',
      urgency: data.urgency || '',
    },
  }, { id: `request_${data.requestId}_${uid}` });
  if (result.reason === 'max-retries-exceeded') {
    return { sent: false, reason: 'delivery-failed' };
  }
  return { sent: result.sent, reason: result.reason };
}

async function notifyRequest(db, env, identity, data) {
  const uid = actorId(identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const ref = db.doc(`blood_requests/${requestId}`);
  const [requestSnapshot, userSnapshot] = await Promise.all([
    ref.get(),
    db.doc(`users/${uid}`).get(),
  ]);
  const request = requestSnapshot.data();
  if (!request || request.requesterId !== uid || !isActive(userSnapshot.data()) || !actionable(request)) {
    fail('permission-denied', 'An active request belonging to you is required.');
  }
  const radius = radiusKm(data.radiusKm);
  const requested = data.userIds;
  if (requested != null && (!Array.isArray(requested) || requested.length > 1000
      || requested.some((id) => typeof id !== 'string'))) {
    fail('invalid-argument', 'Select at most 1000 donors per notification request.');
  }
  await rateLimit(db, `notify_${uid}`, 20);
  const donorIds = (await matchingDonors(db, request.latitude, request.longitude, request.bloodGroup, radius))
    .matches.map((donor) => donor.uid);
  const pending = donorIds.filter((donorId) => donorId !== uid
    && !(request.notifiedDonors || []).includes(donorId)
    && (!Array.isArray(requested) || requested.includes(donorId)));
  const recipients = pending.slice(0, 200);
  const completed = [];
  for (const donorId of recipients) {
    const delivery = await notifyUser(db, env, donorId, {
      title: 'Blood donation request',
      body: 'A matching request is available. Open the app for details.',
      data: {
        type: 'blood_request',
        relatedId: requestId,
        requestId,
        hospitalName: request.hospitalName,
        hospitalLocation: request.hospitalAddress || request.location || '',
        bloodGroup: request.bloodGroup,
        urgency: request.urgency,
      },
    });
    if (delivery.reason !== 'delivery-failed' && delivery.reason !== 'already-processing'
        && delivery.reason !== 'user-not-found') {
      completed.push(donorId);
    }
  }
  if (completed.length) {
    await ref.update({ notifiedDonors: FieldValue.arrayUnion(...completed) });
  }
  return {
    count: completed.length,
    remaining: Math.max(0, pending.length - completed.length),
  };
}

export function validateRequest(data, user) {
  validateCoordinates(data);
  if (!['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'].includes(data.bloodGroup)) {
    fail('invalid-argument', 'Select a blood group.');
  }
  if (!Number.isInteger(data.quantity) || data.quantity < 1 || data.quantity > 50) {
    fail('invalid-argument', 'Request 1–50 units.');
  }
  const deadline = Number(data.requiredBy);
  if (!Number.isFinite(deadline) || deadline <= Date.now() || deadline > Date.now() + 31 * 86_400_000) {
    fail('invalid-argument', 'Select a future deadline within 31 days.');
  }
  const urgency = text(data.urgency || 'normal', 30).toLowerCase();
  if (!['normal', 'low', 'urgent', 'critical', 'life_threatening'].includes(urgency)) {
    fail('invalid-argument', 'Invalid urgency.');
  }
  const contact = text(data.contactNumber, 20, true);
  if (!/^\+?[0-9]{10,15}$/.test(contact)) fail('invalid-argument', 'Enter a valid contact number.');
  if (data.patientAge != null && (!Number.isInteger(data.patientAge) || data.patientAge < 1 || data.patientAge > 120)) {
    fail('invalid-argument', 'Invalid patient age.');
  }
  return {
    requesterId: user.uid,
    requesterName: user.name || '',
    bloodGroup: data.bloodGroup,
    quantity: data.quantity,
    unitsRequired: data.quantity,
    donatedUnits: 0,
    remainingUnits: data.quantity,
    hospitalId: text(data.hospitalId, 128),
    hospitalName: text(data.hospitalName, 100, true),
    hospitalAddress: text(data.hospitalAddress, 300, true),
    location: text(data.hospitalAddress, 300, true),
    latitude: data.latitude,
    longitude: data.longitude,
    patientName: text(data.patientName, 100),
    patientAge: data.patientAge ?? null,
    patientGender: text(data.patientGender, 20),
    reason: text(data.reason, 1000),
    contactNumber: contact,
    requesterPhone: contact,
    urgency,
    requiredBy: FirestoreTimestamp.fromMillis(deadline),
    createdAt: now(),
    updatedAt: now(),
    status: 'pending',
    participantIds: [user.uid],
    acceptedDonorIds: [],
    commitments: {},
    notifiedDonors: [],
    schemaVersion: 2,
    source: 'cloudflare',
    ...( ['urgent', 'critical', 'life_threatening'].includes(urgency) ? { reviewStatus: 'pending_review' } : {}),
  };
}

async function createBloodRequest(db, env, identity, input) {
  const user = await actor(db, identity);
  if (!user.isReceiver) fail('permission-denied', 'Receiver account required.');
  const data = { ...(input || {}) };
  if (!data.contactNumber) {
    data.contactNumber = (await db.doc(`users/${user.uid}/private/contact`).get()).data()?.phoneNumber;
  }
  if (data.hospitalId) {
    const hospital = (await db.doc(`hospitals/${validateId(data.hospitalId)}`).get()).data();
    if (!hospital || typeof hospital.name !== 'string' || !hospital.name.trim()
        || typeof hospital.address !== 'string' || !hospital.address.trim()
        || !Number.isFinite(hospital.latitude) || hospital.latitude < -90 || hospital.latitude > 90
        || !Number.isFinite(hospital.longitude) || hospital.longitude < -180 || hospital.longitude > 180) {
      fail('failed-precondition', 'The selected hospital is not configured with a valid location.');
    }
    if (data.hospitalName?.trim() !== hospital.name.trim()
        || data.hospitalAddress?.trim() !== hospital.address.trim()
        || data.latitude !== hospital.latitude || data.longitude !== hospital.longitude) {
      fail('invalid-argument', 'Hospital details do not match the selected hospital.');
    }
  }
  const requestData = validateRequest(data, user);
  const requestId = validateId(input?.requestId, 'request ID');
  const ref = db.doc(`blood_requests/${requestId}`);
  await rateLimit(db, `requests_${user.uid}`, 20);
  const existing = await ref.get();
  if (existing.exists) {
    if (existing.data().requesterId !== user.uid) fail('permission-denied', 'Request belongs to another account.');
    const notificationStatus = await matchAndNotifySafely(db, env, identity, requestId, existing.data());
    return { id: requestId, notificationStatus };
  }
  const cutoff = FirestoreTimestamp.fromMillis(Date.now() - 30 * 60_000);
  await db.runTransaction(async (tx) => {
    const guard = db.doc(`request_submission_guards/${user.uid}`);
    await tx.get(guard);
    const requestSnapshot = await tx.get(ref);
    if (requestSnapshot.exists) {
      if (requestSnapshot.data().requesterId !== user.uid) fail('permission-denied', 'Request belongs to another account.');
      return;
    }
    const recent = await tx.get(db.collection('blood_requests')
      .where('requesterId', '==', user.uid)
      .where('createdAt', '>=', cutoff)
      .limit(25));
    const duplicate = recent.docs.some((doc) => {
      const recentRequest = doc.data();
      return recentRequest.bloodGroup === requestData.bloodGroup
        && String(recentRequest.hospitalId || '') === String(requestData.hospitalId || '')
        && recentRequest.hospitalName === requestData.hospitalName
        && OPEN_STATUSES.includes(recentRequest.status);
    });
    if (duplicate) {
      fail('already-exists', 'A similar blood request was created recently. Please review it before creating another.');
    }
    tx.set(guard, { updatedAt: now() });
    tx.create(ref, requestData);
    addEvent(tx, ref, user.uid, 'created');
  });

  const notificationStatus = await matchAndNotifySafely(db, env, identity, requestId, requestData);
  return { id: requestId, notificationStatus };
}

async function matchAndNotifySafely(db, env, identity, requestId, requestData) {
  try {
    const result = await matchAndNotify(db, env, identity, requestId, requestData);
    return result.remaining > 0 ? 'pending' : 'complete';
  } catch (error) {
    console.error('Blood request was saved; donor notification dispatch is pending.', {
      code: typeof error?.code === 'string' ? error.code : 'internal',
    });
    return 'pending';
  }
}

async function matchAndNotify(db, env, identity, requestId, requestData) {
  let selectedRadius = 5;
  let recipients = [];
  for (const radius of [5, 10, 25, 50]) {
    selectedRadius = radius;
    recipients = (await matchingDonors(
      db, requestData.latitude, requestData.longitude, requestData.bloodGroup, radius,
    ))
      .matches.map((donor) => donor.uid).filter((donorId) => donorId !== identity.uid);
    if (recipients.length) break;
  }
  if (recipients.length) {
    return notifyRequest(db, env, identity, { requestId, radiusKm: selectedRadius, userIds: recipients });
  }
  return { count: 0, remaining: 0 };
}

async function acceptDonation(db, identity, data) {
  const caller = actorId(identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const ref = db.doc(`blood_requests/${requestId}`);
  return db.runTransaction(async (tx) => {
    const [requestSnapshot, donorSnapshot] = await Promise.all([
      tx.get(ref),
      tx.get(db.doc(`users/${caller}`)),
    ]);
    const request = requestSnapshot.data();
    const donor = donorSnapshot.data();
    if (!isActive(donor) || !donor.isDonor || !donor.isAvailable || !request || request.requesterId === caller) {
      fail('permission-denied', 'Active available donor required.');
    }
    const owner = (await tx.get(db.doc(`users/${request.requesterId}`))).data();
    if (!isActive(owner)) fail('permission-denied', 'Requester is inactive.');
    assertOpen(request);
    const commitments = assignments(request);
    const mine = commitments[caller];
    if (['accepted', 'agreed', 'awaiting_confirmation'].includes(mine?.status)) return { accepted: true };
    if (mine?.status === 'completed') fail('failed-precondition', 'You already contributed to this request.');
    if (donor.activeRequestId && donor.activeRequestId !== requestId) {
      const previous = (await tx.get(db.doc(`blood_requests/${donor.activeRequestId}`))).data();
      if (previous && OPEN_STATUSES.includes(previous.status) && !isExpired(previous)) {
        fail('failed-precondition', 'Withdraw from your active donation first.');
      }
    }
    if (!isEligible(donor) || !isCompatible(donor.bloodGroup, request.bloodGroup)) {
      fail('failed-precondition', 'Donation interval or blood group does not match.');
    }
    const accepted = Object.keys(commitments).filter((uid) => ASSIGNMENT_STATUSES.includes(commitments[uid].status));
    if ((request.donatedUnits || 0) + accepted.length >= request.quantity) {
      fail('failed-precondition', 'All remaining units have donor commitments.');
    }
    commitments[caller] = { status: 'accepted', name: donor.name || 'Donor', acceptedAt: now(), units: 1 };
    tx.update(ref, {
      commitments,
      acceptedDonorIds: [...accepted, caller],
      participantIds: [...new Set([...participants(request), caller])],
      status: request.donatedUnits ? 'partially_fulfilled' : 'accepted',
      updatedAt: now(),
    });
    tx.set(db.doc(`conversations/${requestId}_${caller}`), {
      requestId,
      participantIds: [request.requesterId, caller],
      participantNames: {
        [request.requesterId]: request.requesterName || 'Requester',
        [caller]: donor.name || 'Donor',
      },
      bloodGroup: request.bloodGroup || '',
      hospitalName: request.hospitalName || '',
      updatedAt: now(),
    }, { merge: true });
    tx.update(donorSnapshot.ref, { activeRequestId: requestId });
    tx.set(db.doc(`blood_requests/${requestId}/invites/${caller}`), { status: 'confirmed', updatedAt: now() }, { merge: true });
    addNotification(tx, `accepted_${requestId}_${caller}`, request.requesterId, requestId,
      'Donor accepted', `${donor.name || 'A donor'} committed one unit. Open request tracking.`);
    addEvent(tx, ref, caller, 'accepted');
    return { accepted: true };
  });
}

async function declineRequest(db, identity, data) {
  const user = await actor(db, identity);
  const requestId = validateId(data?.requestId, 'request ID');
  if (!user.isDonor) fail('permission-denied', 'Donor account required.');
  const ref = db.doc(`blood_requests/${requestId}`);
  return db.runTransaction(async (tx) => {
    const request = (await tx.get(ref)).data();
    if (!actionable(request)) fail('failed-precondition', 'This request is closed or expired.');
    if (request.requesterId === user.uid || !isCompatible(user.bloodGroup, request.bloodGroup)
        || !isEligible(user) || !user.isAvailable) {
      fail('permission-denied', 'This request is not available to you.');
    }
    const existing = assignments(request)[user.uid];
    if (existing && [...ASSIGNMENT_STATUSES, 'completed'].includes(existing.status)) {
      fail('failed-precondition', 'You already accepted this request.');
    }
    const declined = [...(user.declinedRequestIds || [])];
    if (declined.includes(requestId)) return { declined: true, alreadyDeclined: true };
    declined.push(requestId);
    tx.update(db.doc(`users/${user.uid}`), { declinedRequestIds: declined });
    tx.set(db.doc(`blood_requests/${requestId}/invites/${user.uid}`), { status: 'declined', updatedAt: now() }, { merge: true });
    return { declined: true };
  });
}

async function updateAssignment(db, identity, data) {
  const caller = actorId(identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const donorId = validateId(data?.donorId || caller, 'donor ID');
  const action = data?.action;
  if (!['withdraw', 'release', 'ready', 'agree', 'decline'].includes(action)) {
    fail('invalid-argument', 'Invalid assignment action.');
  }
  const ref = db.doc(`blood_requests/${requestId}`);
  const liveRef = db.doc(`live_locations/${requestId}_${donorId}`);
  return db.runTransaction(async (tx) => {
    const [requestSnapshot, userSnapshot, donorSnapshot, liveSnapshot] = await Promise.all([
      tx.get(ref),
      tx.get(db.doc(`users/${caller}`)),
      tx.get(db.doc(`users/${donorId}`)),
      tx.get(liveRef),
    ]);
    const request = requestSnapshot.data();
    const user = userSnapshot.data();
    if (!isActive(user) || !request) fail('permission-denied', 'Request unavailable.');
    const owner = caller === request.requesterId || user.role === 'admin';
    if ((action === 'release' && !owner) || (action !== 'release' && caller !== donorId)) {
      fail('permission-denied', 'Action not permitted.');
    }
    const commitments = assignments(request);
    const entry = commitments[donorId];
    if (!entry || !ASSIGNMENT_STATUSES.includes(entry.status)) fail('failed-precondition', 'No active assignment.');
    if (['agree', 'decline'].includes(action) && entry.status !== 'accepted') {
      if (entry.status === (action === 'agree' ? 'agreed' : 'declined')) return { updated: true, alreadyResponded: true };
      fail('failed-precondition', 'The agreement has already been answered.');
    }
    if (['agree', 'decline'].includes(action) || action === 'ready') assertOpen(request);
    if (action === 'ready' && entry.status !== 'agreed') {
      fail('failed-precondition', 'The donor must agree before requesting donation confirmation.');
    }
    const nextStatus = action === 'ready' ? 'awaiting_confirmation'
      : action === 'agree' ? 'agreed'
        : action === 'decline' ? 'declined'
          : action === 'release' ? 'released' : 'withdrawn';
    commitments[donorId] = {
      ...entry,
      status: nextStatus,
      ...(action === 'ready' ? { donorConfirmedAt: now() } : {}),
      ...(action === 'agree' ? { agreedAt: now() } : {}),
      ...(action === 'decline' ? { declinedAt: now() } : {}),
      updatedAt: now(),
    };
    const accepted = Object.keys(commitments).filter((uid) => ASSIGNMENT_STATUSES.includes(commitments[uid].status));
    const updates = { commitments, acceptedDonorIds: accepted, updatedAt: now() };
    if (['withdraw', 'release', 'decline'].includes(action)) {
      stopLiveLocation(
        tx,
        liveSnapshot,
        action === 'release' ? 'commitment_released' : 'commitment_withdrawn',
      );
      updates.participantIds = participants(request).filter((uid) => uid !== donorId);
      updates.acceptedDonorId = FieldValue.delete();
      if (OPEN_STATUSES.includes(request.status)) {
        updates.status = isExpired(request) ? 'expired' : request.donatedUnits
          ? 'partially_fulfilled' : accepted.length ? 'accepted' : 'pending';
      }
      if (donorSnapshot.exists && donorSnapshot.data().activeRequestId === requestId) {
        tx.update(donorSnapshot.ref, { activeRequestId: FieldValue.delete() });
      }
    }
    tx.update(ref, updates);
    const recipient = ['release', 'withdraw', 'decline'].includes(action)
      ? (owner ? donorId : request.requesterId) : request.requesterId;
    const title = action === 'agree' ? 'Donor agreed to donate'
      : action === 'decline' ? 'Donor did not agree'
        : action === 'ready' ? 'Donation awaiting confirmation' : 'Assignment updated';
    const body = action === 'agree'
      ? 'The donor agreed to coordinate this donation. Confirm only after blood is actually received.'
      : action === 'decline'
        ? 'The donor did not confirm the agreement. You can find another donor.'
        : action === 'ready'
          ? 'Please confirm the donation after it has taken place.'
          : 'A donor assignment was released. Remaining units can be reassigned.';
    addNotification(tx, `${action}_${requestId}_${donorId}`, recipient, requestId, title, body);
    addEvent(tx, ref, caller, action, donorId);
    return { updated: true };
  });
}

async function getRequest(db, identity, data) {
  const user = await actor(db, identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const request = (await db.doc(`blood_requests/${requestId}`).get()).data();
  if (!request) fail('not-found', 'Request no longer exists.');
  const privateOwner = user.role === 'admin' || user.uid === request.requesterId;
  const permitted = privateOwner || participants(request).includes(user.uid);
  if (!permitted && (!user.isDonor || !actionable(request))) fail('permission-denied', 'Request is not available.');
  const donorParticipant = !privateOwner && participants(request).includes(user.uid);
  const own = assignments(request)[user.uid];
  const donorView = donorParticipant ? {
    id: requestId,
    bloodGroup: request.bloodGroup,
    hospitalName: request.hospitalName,
    hospitalAddress: request.hospitalAddress,
    location: request.location,
    latitude: request.latitude,
    longitude: request.longitude,
    quantity: request.quantity,
    donatedUnits: request.donatedUnits || 0,
    remainingUnits: request.remainingUnits ?? request.quantity,
    urgency: request.urgency,
    status: isExpired(request) && OPEN_STATUSES.includes(request.status) ? 'expired' : request.status,
    requesterId: request.requesterId,
    requiredBy: request.requiredBy,
    createdAt: request.createdAt,
    commitments: own ? {
      [user.uid]: {
        status: own.status,
        units: own.units || 1,
        acceptedAt: own.acceptedAt || null,
        agreedAt: own.agreedAt || null,
        donorConfirmedAt: own.donorConfirmedAt || null,
        travelStatus: own.travelStatus || 'none',
      },
    } : {},
  } : null;
  return {
    ...(privateOwner ? serialize(request) : serialize(donorView) || requestSummary(request, requestId)),
    id: requestId,
    canViewPrivate: privateOwner,
  };
}

async function discoverRequests(db, identity, data) {
  const user = await actor(db, identity);
  if (!user.isDonor) fail('permission-denied', 'Donor account required.');
  const radius = radiusKm(data?.radiusKm);
  if (!inPakistan(user.latitude, user.longitude)) {
    fail('failed-precondition', 'Save a location inside Pakistan to discover requests.');
  }
  if (!isEligible(user) || !user.isAvailable) return { items: [], cursor: null };
  const base = db.collection('blood_requests')
    .where('status', 'in', OPEN_STATUSES)
    .orderBy('__name__')
    .limit(100);
  let cursor = data?.cursor ? validateId(data.cursor, 'cursor') : null;
  const items = [];
  for (let batch = 0; batch < 4; batch++) {
    const page = await (cursor ? base.startAfter(cursor) : base).get();
    for (const doc of page.docs) {
      const request = doc.data();
      if (request.requesterId !== user.uid
          && !(request.acceptedDonorIds || []).includes(user.uid)
          && request.acceptedDonorId !== user.uid
          && actionable(request)
          && inPakistan(request.latitude, request.longitude)
          && isCompatible(user.bloodGroup, request.bloodGroup)
          && !(user.declinedRequestIds || []).includes(doc.id)
          && distanceKm(user.latitude, user.longitude, request.latitude, request.longitude) <= radius) {
        items.push(requestSummary(request, doc.id, user));
      }
    }
    cursor = page.size === 100 ? page.docs.at(-1).id : null;
    if (!cursor || items.length >= 40) break;
  }
  const weight = { critical: 4, life_threatening: 4, urgent: 3, normal: 2, low: 1 };
  items.sort((left, right) => (weight[right.urgency] || 1) - (weight[left.urgency] || 1)
    || left.distanceKm - right.distanceKm);
  return { items, cursor };
}

async function findDonors(db, identity, data) {
  const user = await actor(db, identity);
  await rateLimit(db, `find_donors_${user.uid}`, 60, 5 * 60_000);
  validateCoordinates(data || {});
  const radius = radiusKm(data?.radiusKm);
  const resultLimit = Math.min(100, Number(data?.limit) || 100);
  const bloodGroup = typeof data?.bloodGroup === 'string' && data.bloodGroup.trim()
    ? data.bloodGroup.trim()
    : null;
  const page = await matchingDonors(
    db, data.latitude, data.longitude, bloodGroup, radius, resultLimit, data.cursor,
  );
  const donors = page.matches
    .filter((entry) => entry.uid !== user.uid)
    .map(({ uid, data: donor }) => {
      const distance = distanceKm(data.latitude, data.longitude, donor.latitude, donor.longitude);
      const verified = donor.verificationStatus === 'approved'
        && (!donor.verificationExpiresAt || millis(donor.verificationExpiresAt) > Date.now());
      const weight = { critical: 4, life_threatening: 4, urgent: 3, normal: 2, low: 1 };
      return {
        uid,
        name: donor.name,
        bloodGroup: donor.bloodGroup,
        profileImageUrl: donor.profileImageUrl || null,
        profileVerified: verified,
        isEligible: isEligible(donor),
        isAvailable: donor.isAvailable === true,
        status: donor.status,
        latitude: Math.round(donor.latitude * 100) / 100,
        longitude: Math.round(donor.longitude * 100) / 100,
        distanceKm: distance,
        matchScore: (weight[data.urgency] || 2) * 100 - distance,
      };
    })
    .sort((left, right) => right.matchScore - left.matchScore);
  return {
    donors,
    cursor: page.cursor,
    scannedPages: page.scannedPages,
    ranking: 'score = urgencyWeight(request) × 100 − distanceKm; urgency weights critical/life_threatening=4, urgent=3, normal=2, low=1',
  };
}

export function donationTimelineLabel(donation) {
  if (donation.disputed === true || donation.status === 'disputed') return 'disputed';
  if (['cancelled', 'withdrawn', 'released'].includes(donation.status)) return 'cancelled';
  if (donation.completedAt || donation.status === 'completed') return 'completed';
  if (donation.acceptedAt || donation.status === 'accepted') return 'accepted';
  return 'proposed';
}

async function notifyAfterCommit(db, env, userId, payload, id) {
  return notify(db, env, userId, payload, { id, record: false });
}

async function createSosAlert(db, env, identity, data) {
  const user = await actor(db, identity);
  if (!user.isReceiver) fail('permission-denied', 'Receiver account required.');
  validateCoordinates(data || {});
  if (!['urgent', 'critical', 'life_threatening'].includes(data.urgency)) {
    fail('invalid-argument', 'Choose an emergency level.');
  }
  const privateContact = (await db.doc(`users/${user.uid}/private/contact`).get()).data();
  const hospitalName = text(data.hospitalName || 'Emergency meeting point', 100, true);
  const requestData = validateRequest({
    ...data,
    quantity: 1,
    requiredBy: Date.now() + 6 * 3_600_000,
    hospitalName,
    hospitalAddress: text(data.hospitalAddress, 300) || hospitalName,
    contactNumber: data.contactNumber || privateContact?.phoneNumber,
  }, user);
  await rateLimit(db, `sos_${user.uid}`, 3);
  const sosId = data.submissionId ? validateId(data.submissionId, 'SOS ID') : crypto.randomUUID();
  const sosRef = db.doc(`sosRequests/${sosId}`);
  const requestRef = db.collection('blood_requests').doc();
  const result = await db.runTransaction(async (tx) => {
    const existing = await tx.get(sosRef);
    if (existing.exists) {
      const sos = existing.data();
      if (sos.receiverId !== user.uid) fail('permission-denied', 'SOS belongs to another account.');
      return { id: sosId, requestId: sos.requestId, created: false };
    }
    tx.create(requestRef, {
      ...requestData,
      sosId,
      reviewStatus: 'pending_review',
      source: 'cloudflare',
    });
    tx.create(sosRef, {
      receiverId: user.uid,
      requestId: requestRef.id,
      bloodGroup: requestData.bloodGroup,
      latitude: requestData.latitude,
      longitude: requestData.longitude,
      urgency: requestData.urgency,
      triggerTime: now(),
      requiredBy: requestData.requiredBy,
      isResolved: false,
      status: 'queued',
      reviewStatus: 'pending_review',
      notifiedDonors: [],
      source: 'cloudflare',
    });
    return { id: sosId, requestId: requestRef.id, created: true };
  });
  if (result.created) await notifyNearbyDonorsOnSOS(db, env, sosId);
  return { id: result.id, requestId: result.requestId };
}

async function notifyNearbyDonorsOnSOS(db, env, sosId) {
  const sosRef = db.doc(`sosRequests/${sosId}`);
  const sos = (await sosRef.get()).data();
  if (!sos || !sos.bloodGroup || !sos.receiverId || sos.isResolved
      || sos.reviewStatus === 'rejected') return { notified: 0 };
  if (sos.requestId && !actionable((await db.doc(`blood_requests/${sos.requestId}`).get()).data())) {
    return { notified: 0 };
  }
  const owner = (await db.doc(`users/${sos.receiverId}`).get()).data();
  if (!isActive(owner)) return { notified: 0 };

  let donorIds = [];
  let radiusKm = 50;
  for (const radius of SOS_RADIUS_STEPS_KM) {
    donorIds = (await matchingDonors(
      db,
      sos.latitude,
      sos.longitude,
      sos.bloodGroup,
      radius,
    )).matches.map(({ uid }) => uid);
    if (donorIds.length) {
      radiusKm = radius;
      break;
    }
  }
  const canNotify = await db.runTransaction(async (tx) => {
    const current = (await tx.get(sosRef)).data();
    const root = current?.requestId
      ? (await tx.get(db.doc(`blood_requests/${current.requestId}`))).data()
      : null;
    if (!current || current.isResolved || current.reviewStatus === 'rejected'
        || (current.requestId && !actionable(root))) return false;
    tx.update(sosRef, { notifiedDonors: donorIds, radiusKm, status: 'processed' });
    return true;
  });
  if (!canNotify) return { notified: 0 };

  const results = await Promise.all(donorIds.map((donorId) => notify(db, env, donorId, {
    title: '🚨 SOS Blood Request',
    body: `Urgent: ${sos.bloodGroup} blood needed nearby. Tap to view.`,
    type: 'sosAlerts',
    relatedId: sosId,
    data: { type: 'sosAlerts', relatedId: sosId },
  }, { id: `sos_${sosId}_${donorId}` })));
  return {
    notified: donorIds.length,
    radiusKm,
    sent: results.filter((result) => result.sent).length,
  };
}

async function getSos(db, identity, data) {
  const user = await actor(db, identity);
  const sosId = validateId(data?.sosId, 'SOS ID');
  const snapshot = await db.doc(`sosRequests/${sosId}`).get();
  const sos = snapshot.data();
  if (!sos) fail('not-found', 'SOS no longer exists.');
  const linked = sos.requestId
    ? (await db.doc(`blood_requests/${sos.requestId}`).get()).data()
    : null;
  const participant = linked && participants(linked).includes(user.uid);
  if (sos.receiverId !== user.uid && user.role !== 'admin' && !participant) {
    fail('permission-denied', 'SOS unavailable.');
  }
  return {
    id: sosId,
    requestId: sos.requestId,
    bloodGroup: sos.bloodGroup,
    urgency: sos.urgency,
    status: sos.status,
    isResolved: sos.isResolved,
  };
}

async function resolveSos(db, identity, data) {
  const user = await actor(db, identity);
  const sosId = validateId(data?.sosId, 'SOS ID');
  const ref = db.doc(`sosRequests/${sosId}`);
  const sos = (await ref.get()).data();
  if (!sos || (sos.receiverId !== user.uid && user.role !== 'admin')) {
    fail('permission-denied', 'Only the owner can resolve this SOS.');
  }
  if (sos.requestId) await closeRequest(db, identity, { requestId: sos.requestId });
  await ref.update({
    isResolved: true,
    status: data?.cancel ? 'cancelled' : 'resolved',
    resolvedAt: now(),
  });
  return { resolved: true };
}

async function confirmDonation(db, env, identity, data) {
  const caller = actorId(identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const donorId = validateId(data?.donorId, 'donor ID');
  const requestRef = db.doc(`blood_requests/${requestId}`);
  const donorRef = db.doc(`users/${donorId}`);
  const donationRef = db.doc(`donations/${requestId}_${donorId}`);
  const liveRef = db.doc(`live_locations/${requestId}_${donorId}`);
  const result = await db.runTransaction(async (tx) => {
    const [requestSnapshot, donorSnapshot, userSnapshot, existing, legacy, liveSnapshot] = await Promise.all([
      tx.get(requestRef),
      tx.get(donorRef),
      tx.get(db.doc(`users/${caller}`)),
      tx.get(donationRef),
      tx.get(db.doc(`donations/${requestId}`)),
      tx.get(liveRef),
    ]);
    const request = requestSnapshot.data();
    const donor = donorSnapshot.data();
    const user = userSnapshot.data();
    if (!isActive(user) || !isActive(donor) || !request
        || (caller !== request.requesterId && user.role !== 'admin')) {
      fail('permission-denied', 'The requester or administrator must confirm completion.');
    }
    if (existing.exists) return { donationId: existing.id, alreadyConfirmed: true };
    if (legacy.exists && legacy.data().donorId === donorId) {
      return { donationId: legacy.id, alreadyConfirmed: true };
    }
    assertOpen(request);
    const commitments = assignments(request);
    const entry = commitments[donorId];
    if (!entry || entry.status !== 'awaiting_confirmation' || !entry.donorConfirmedAt) {
      fail('failed-precondition', 'The donor must confirm the donation first.');
    }
    if (!donor.isDonor || !isEligible(donor) || !isCompatible(donor.bloodGroup, request.bloodGroup)) {
      fail('failed-precondition', 'Donor interval or group does not match.');
    }
    const donatedUnits = (request.donatedUnits || 0) + 1;
    if (donatedUnits > request.quantity) fail('failed-precondition', 'Request is already filled.');
    const stamp = now();
    const nextEligibleDate = FirestoreTimestamp.fromMillis(stamp.toMillis() + ELIGIBILITY_MS);
    commitments[donorId] = {
      ...entry,
      status: 'completed',
      receiverConfirmedAt: stamp,
      completedAt: stamp,
      units: 1,
    };
    stopLiveLocation(tx, liveSnapshot, 'commitment_completed');
    const acceptedDonorIds = Object.keys(commitments)
      .filter((uid) => ASSIGNMENT_STATUSES.includes(commitments[uid].status));
    tx.create(donationRef, {
      donorId,
      requesterId: request.requesterId,
      donorName: donor.name || '',
      bloodGroup: donor.bloodGroup,
      donationDate: stamp,
      location: request.hospitalName,
      requestId,
      units: 1,
      status: 'completed',
      completedAt: stamp,
      pointsEarned: DONATION_POINTS,
      confirmedBy: caller,
    });
    tx.update(donorRef, {
      lastDonationDate: stamp,
      nextEligibleDate,
      isEligible: false,
      rewardPoints: FieldValue.increment(DONATION_POINTS),
      lifetimePoints: lifetimeOf(donor) + DONATION_POINTS,
      activeRequestId: FieldValue.delete(),
    });
    tx.update(requestRef, {
      commitments,
      acceptedDonorIds,
      participantIds: participants(request),
      donatedUnits,
      remainingUnits: request.quantity - donatedUnits,
      status: donatedUnits === request.quantity ? 'fulfilled' : 'partially_fulfilled',
      ...(donatedUnits === request.quantity ? { fulfilledAt: stamp } : {}),
      updatedAt: stamp,
    });
    if (request.sosId && donatedUnits === request.quantity) {
      tx.update(db.doc(`sosRequests/${request.sosId}`), {
        isResolved: true,
        status: 'resolved',
        resolvedAt: stamp,
      });
    }
    await notify(db, env, donorId, {
      type: 'donation_confirmed',
      relatedId: requestId,
      title: 'Donation confirmed',
      body: `One unit confirmed. You earned ${DONATION_POINTS} points.`,
    }, { id: `donation_${requestId}_${donorId}`, transaction: tx });
    await notify(db, env, request.requesterId, {
      type: 'donation_confirmed',
      relatedId: requestId,
      title: donatedUnits === request.quantity ? 'Request fulfilled' : 'Donation recorded',
      body: `${donatedUnits} of ${request.quantity} units confirmed.`,
    }, { id: `progress_${requestId}_${donorId}`, transaction: tx });
    addEvent(tx, requestRef, caller, 'donation_confirmed', donorId);
    return {
      donationId: donationRef.id,
      donatedUnits,
      remainingUnits: request.quantity - donatedUnits,
      notifications: [
        { userId: donorId, id: `donation_${requestId}_${donorId}` },
        { userId: request.requesterId, id: `progress_${requestId}_${donorId}` },
      ],
    };
  });
  if (result.notifications) {
    await Promise.all(result.notifications.map(({ userId, id }) => notifyAfterCommit(
      db,
      env,
      userId,
      { type: 'donation_confirmed', relatedId: requestId },
      id,
    )));
    delete result.notifications;
  }
  return result;
}

async function donationHistory(db, identity, data) {
  const user = await actor(db, identity);
  const pageSize = Math.min(Math.max(Number(data?.limit) || 30, 1), 50);
  const field = user.role === 'receiver' ? 'requesterId' : 'donorId';
  const snapshot = await db.collection('donations')
    .where(field, '==', user.uid)
    .orderBy('donationDate', 'desc')
    .limit(pageSize)
    .get();
  return {
    items: snapshot.docs.map((document) => {
      const donation = document.data();
      const { phoneNumber: _phoneNumber, privateContact: _privateContact, ...safe } = donation;
      return { id: document.id, ...serialize(safe), statusLabel: donationTimelineLabel(donation) };
    }),
    hasMore: snapshot.size === pageSize,
  };
}

export async function verifyCertificate(db, identity, data) {
  await actor(db, identity);
  assertPayloadFields(data, ['donationId']);
  const donationId = parseCertificateCode(data?.donationId);
  if (!donationId) fail('invalid-argument', 'Invalid certificate code.');

  const donation = (
    await db.doc(`donations/${donationId}`).get()
  ).data();
  const donationDate = donation?.donationDate;
  const donationDateMillis = millis(donationDate);
  const donationDateIso = donationDateMillis > 0
    ? new Date(donationDateMillis).toISOString()
    : null;
  return certificateResult(donation, donationDateIso);
}

export async function manageRewardItem(db, identity, data) {
  const admin = await adminActor(db, identity);
  assertPayloadFields(data, ['action', 'itemId', 'item']);
  const action = data?.action;
  if (!['create', 'update', 'delete'].includes(action)) {
    fail('invalid-argument', 'Action must be create, update, or delete.');
  }
  const itemId = action === 'create'
    ? null
    : validateId(data?.itemId, 'reward item ID');
  let item = null;
  if (action !== 'delete') {
    item = validateRewardItem(data?.item);
    if (typeof item === 'string') fail('invalid-argument', item);
  }
  const ref = itemId
    ? db.doc(`reward_items/${itemId}`)
    : db.collection('reward_items').doc();
  return db.runTransaction(async (tx) => {
    const existing = await tx.get(ref);
    if (action !== 'create' && !existing.exists) {
      fail('not-found', 'Reward not found.');
    }
    const stamp = now();
    if (action === 'create') {
      tx.create(ref, {
        ...item,
        createdAt: stamp,
        createdBy: admin.uid,
        updatedAt: stamp,
        updatedBy: admin.uid,
      });
    } else if (action === 'update') {
      tx.update(ref, { ...item, updatedAt: stamp, updatedBy: admin.uid });
    } else {
      tx.delete(ref);
    }
    auditInTransaction(db, tx, admin.uid, {
      action: `${action}_reward_item`,
      targetType: 'reward_item',
      targetId: ref.id,
      title: item?.title ?? existing.data()?.title ?? null,
    });
    return { itemId: ref.id };
  });
}

export async function redeemReward(db, identity, data) {
  const user = await actor(db, identity);
  assertPayloadFields(data, ['itemId']);
  const itemId = validateId(data?.itemId, 'reward item ID');
  await rateLimit(db, `reward_redeem_${user.uid}`, 10);
  const userRef = db.doc(`users/${user.uid}`);
  const itemRef = db.doc(`reward_items/${itemId}`);
  const redemptionRef = db.collection('redemptions').doc();
  return db.runTransaction(async (tx) => {
    const [userSnapshot, itemSnapshot] = await Promise.all([
      tx.get(userRef),
      tx.get(itemRef),
    ]);
    const currentUser = userSnapshot.data();
    const item = itemSnapshot.data();
    if (!userSnapshot.exists || !isActive(currentUser)) {
      fail('permission-denied', 'Active account required.');
    }
    const blocker = redeemBlocker(item, currentUser);
    if (blocker) fail('failed-precondition', blocker);

    const cost = item.costPoints;
    const balance = spendableOf(currentUser) - cost;
    const stamp = now();
    tx.update(userRef, {
      rewardPoints: balance,
      lifetimePoints: lifetimeOf(currentUser),
    });
    if (item.stock !== null && item.stock !== undefined) {
      tx.update(itemRef, { stock: item.stock - 1, updatedAt: stamp });
    }
    tx.create(redemptionRef, {
      userId: user.uid,
      userName: currentUser.name ?? '',
      itemId,
      title: item.title,
      costPoints: cost,
      status: 'pending',
      createdAt: stamp,
      updatedAt: stamp,
    });
    return { redemptionId: redemptionRef.id, rewardPoints: balance };
  });
}

export async function adminUpdateRedemption(db, identity, data, env = {}) {
  const admin = await adminActor(db, identity);
  assertPayloadFields(data, ['redemptionId', 'status', 'note']);
  const redemptionId = validateId(data?.redemptionId, 'redemption ID');
  const status = data?.status;
  if (!['fulfilled', 'cancelled'].includes(status)) {
    fail('invalid-argument', 'Status must be fulfilled or cancelled.');
  }
  if (data?.note != null && typeof data.note !== 'string') {
    fail('invalid-argument', 'Note must be text.');
  }
  const note = typeof data?.note === 'string' ? data.note.trim() : '';
  if (note.length > 1000) fail('invalid-argument', 'Note must be at most 1000 characters.');
  const redemptionRef = db.doc(`redemptions/${redemptionId}`);
  const result = await db.runTransaction(async (tx) => {
    const redemptionSnapshot = await tx.get(redemptionRef);
    const redemption = redemptionSnapshot.data();
    if (!redemption) fail('not-found', 'Redemption not found.');
    if (redemption.status !== 'pending') {
      fail('failed-precondition', `This redemption is already ${redemption.status}.`);
    }

    let refunded = 0;
    let userSnapshot;
    let itemSnapshot;
    if (status === 'cancelled') {
      const userRef = db.doc(`users/${redemption.userId}`);
      const itemRef = db.doc(`reward_items/${redemption.itemId}`);
      [userSnapshot, itemSnapshot] = await Promise.all([
        tx.get(userRef),
        tx.get(itemRef),
      ]);
      if (!userSnapshot.exists) {
        fail('failed-precondition', 'The donor account is unavailable for refund.');
      }
      if (redemption.refunded !== true) {
        if (!Number.isInteger(redemption.costPoints) || redemption.costPoints < 1) {
          fail('failed-precondition', 'The redemption has an invalid point cost.');
        }
        refunded = redemption.costPoints;
        const currentUser = userSnapshot.data();
        tx.update(userRef, {
          rewardPoints: spendableOf(currentUser) + refunded,
        });
        const item = itemSnapshot.data();
        if (itemSnapshot.exists && Number.isInteger(item.stock)) {
          tx.update(itemRef, { stock: item.stock + 1 });
        }
      }
    }
    const stamp = now();
    tx.update(redemptionRef, {
      status,
      adminNote: note,
      handledBy: admin.uid,
      handledAt: stamp,
      updatedAt: stamp,
      ...(refunded > 0 ? { refunded: true } : {}),
    });
    const notification = {
      title: status === 'fulfilled'
        ? 'Your reward is ready'
        : 'Reward redemption cancelled',
      body: status === 'fulfilled'
        ? `Your "${redemption.title}" redemption has been fulfilled.${note ? ` ${note}` : ''}`
        : `Your "${redemption.title}" redemption was cancelled and ${refunded} points were returned.${note ? ` ${note}` : ''}`,
      type: 'redemption_update',
      relatedId: redemptionId,
      data: { redemptionId },
    };
    await notify(db, env, redemption.userId, notification, {
      id: `redemption_${redemptionId}_${status}`,
      transaction: tx,
    });
    auditInTransaction(db, tx, admin.uid, {
      action: `redemption_${status}`,
      targetType: 'redemption',
      targetId: redemptionId,
      refunded,
      note,
    });
    return {
      status,
      refunded,
      userId: redemption.userId,
      notification,
    };
  });
  await notifyAfterCommit(
    db,
    env,
    result.userId,
    result.notification,
    `redemption_${redemptionId}_${status}`,
  );
  return { status: result.status, refunded: result.refunded };
}

function agoraConfig(env) {
  const appId = typeof env.AGORA_APP_ID === 'string' ? env.AGORA_APP_ID.trim() : '';
  const certificate = typeof env.AGORA_APP_CERTIFICATE === 'string'
    ? env.AGORA_APP_CERTIFICATE.trim()
    : '';
  if (!/^[a-f\d]{32}$/i.test(appId) || !/^[a-f\d]{32}$/i.test(certificate)) {
    fail('failed-precondition', 'Voice calling is not configured yet.');
  }
  return { appId, certificate };
}

function callToken(session, uid, env) {
  const { appId, certificate } = agoraConfig(env);
  const agoraUid = uid;
  const token = RtcTokenBuilder.buildTokenWithUid(
    appId,
    certificate,
    session.channel,
    agoraUid,
    RtcRole.PUBLISHER,
    CALL_TOKEN_TTL_SECONDS,
    CALL_TOKEN_TTL_SECONDS,
  );
  return {
    sessionId: session.id,
    appId,
    channel: session.channel,
    token,
    uid: agoraUid,
    status: session.status,
    expiresAt: new Date(Date.now() + CALL_TOKEN_TTL_SECONDS * 1000).toISOString(),
  };
}

function callMissedPayload(call, recipientId) {
  const incoming = recipientId === call.calleeId;
  const otherName = incoming ? call.callerName : call.calleeName;
  return {
    title: incoming ? 'Missed call' : 'No answer',
    body: incoming
      ? `You missed a call from ${otherName || 'a Blood Connect user'}.`
      : `${otherName || 'The recipient'} did not answer your call.`,
    type: 'missed_call',
    relatedId: call.id,
    data: { callId: call.id, requestId: call.requestId },
  };
}

async function stageCallNotice(db, env, tx, call, recipientId) {
  const payload = callMissedPayload(call, recipientId);
  const id = `call_missed_${call.id}_${recipientId}`;
  await notify(db, env, recipientId, payload, { id, transaction: tx });
  return { userId: recipientId, payload, id };
}

async function isUserBusy(tx, db, uid, nowMs) {
  const [asCaller, asCallee] = await Promise.all([
    tx.get(db.collection('callSessions')
      .where('callerId', '==', uid)
      .where('status', 'in', LIVE_CALL_STATUSES)
      .limit(10)),
    tx.get(db.collection('callSessions')
      .where('calleeId', '==', uid)
      .where('status', 'in', LIVE_CALL_STATUSES)
      .limit(10)),
  ]);
  return [...asCaller.docs, ...asCallee.docs]
    .some((snapshot) => isBusyCall(snapshot.data(), nowMs));
}

export async function createVoiceCallSession(db, env, identity, data) {
  const caller = await actor(db, identity);
  assertPayloadFields(data, ['requestId', 'calleeId']);
  const requestId = validateId(data?.requestId, 'request ID');
  const calleeId = validateId(data?.calleeId, 'callee ID');
  if (caller.uid === calleeId) fail('invalid-argument', 'You cannot call yourself.');
  await rateLimit(db, `voice_calls_${caller.uid}`, 20);
  agoraConfig(env);

  const sessionId = crypto.randomUUID();
  const sessionRef = db.doc(`callSessions/${sessionId}`);
  const requestRef = db.doc(`blood_requests/${requestId}`);
  const calleeRef = db.doc(`users/${calleeId}`);
  const created = await db.runTransaction(async (tx) => {
    const [requestSnapshot, calleeSnapshot] = await Promise.all([
      tx.get(requestRef),
      tx.get(calleeRef),
    ]);
    const request = requestSnapshot.data();
    if (!requestSnapshot.exists) fail('not-found', 'This request no longer exists.');
    assertOpen(request);
    if (request.requesterId !== caller.uid && request.requesterId !== calleeId) {
      fail('permission-denied', 'Calls must be between the requester and a donor assigned to this request.');
    }

    const donorId = request.requesterId === caller.uid ? calleeId : caller.uid;
    const conversationId = `${requestId}_${donorId}`;
    const conversationRef = db.doc(`conversations/${conversationId}`);
    const conversationSnapshot = await tx.get(conversationRef);
    const conversation = conversationSnapshot.data();
    const participantIds = conversation?.participantIds;
    const conversationOpen = Array.isArray(participantIds)
      && participantIds.length === 2
      && participantIds.includes(caller.uid)
      && participantIds.includes(calleeId)
      && conversation.closed !== true
      && (!Array.isArray(conversation.blockedUserIds) || conversation.blockedUserIds.length === 0);
    const commitmentActive = ASSIGNMENT_STATUSES.includes(assignments(request)[donorId]?.status);
    if (!commitmentActive && !(conversationOpen && conversation.preAccept === true)) {
      fail('permission-denied', 'You can call after the donor accepts this request or starts a pre-accept chat.');
    }
    if (conversationSnapshot.exists && !conversationOpen) {
      fail('permission-denied', 'Calls are unavailable for this conversation.');
    }
    if (!calleeSnapshot.exists || !isActive(calleeSnapshot.data())) {
      fail('failed-precondition', 'This user cannot take calls right now.');
    }

    const nowMs = Date.now();
    if (await isUserBusy(tx, db, caller.uid, nowMs)) {
      fail('failed-precondition', 'You are already in a call.');
    }
    if (await isUserBusy(tx, db, calleeId, nowMs)) {
      fail('failed-precondition', 'This person is on another call. Try again shortly.');
    }

    const callee = calleeSnapshot.data();
    const names = conversation?.participantNames || {};
    const created = {
      id: sessionId,
      requestId,
      callerId: caller.uid,
      calleeId,
      donorId,
      participantIds: [caller.uid, calleeId],
      callerName: names[caller.uid] || caller.name || 'Blood Connect user',
      calleeName: names[calleeId] || callee.name || 'Blood Connect user',
      requestBloodGroup: typeof request.bloodGroup === 'string' ? request.bloodGroup : '',
      channel: channelFor(sessionId),
      status: 'ringing',
      createdAt: FirestoreTimestamp.fromMillis(nowMs),
      expiresAt: FirestoreTimestamp.fromMillis(nowMs + CALL_RING_MS),
      acceptedAt: null,
      endedAt: null,
      endedBy: null,
      durationSec: 0,
    };
    tx.create(sessionRef, created);
    const payload = {
      title: 'Incoming voice call',
      body: `${created.callerName} is calling you.`,
      type: 'incoming_call',
      relatedId: sessionId,
      data: {
        callId: sessionId,
        callerId: caller.uid,
        callerName: created.callerName,
        requestId,
        requestBloodGroup: created.requestBloodGroup,
        expiresAt: String(created.expiresAt.toMillis()),
      },
    };
    const noticeId = `call_incoming_${sessionId}`;
    await notify(db, env, calleeId, payload, {
      id: noticeId,
      transaction: tx,
    });
    return { session: created, payload, noticeId };
  });

  await notifyAfterCommit(db, env, calleeId, created.payload, created.noticeId);
  return callToken(created.session, await agoraUidFor(caller.uid), env);
}

export async function getVoiceCallToken(db, env, identity, data) {
  const user = await actor(db, identity);
  assertPayloadFields(data, ['sessionId']);
  const sessionId = validateId(data?.sessionId, 'call ID');
  const session = (await db.doc(`callSessions/${sessionId}`).get()).data();
  if (!session) fail('not-found', 'This call no longer exists.');
  if (session.callerId !== user.uid && session.calleeId !== user.uid) {
    fail('permission-denied', 'You are not part of this call.');
  }
  if (!LIVE_CALL_STATUSES.includes(session.status)
      || (session.status === 'ringing' && isRingExpired(session, Date.now()))) {
    fail('failed-precondition', 'This call has ended.');
  }
  return callToken({ ...session, id: sessionId }, await agoraUidFor(user.uid), env);
}

export async function updateVoiceCallSession(db, env, identity, data) {
  const user = await actor(db, identity);
  assertPayloadFields(data, ['sessionId', 'action']);
  const sessionId = validateId(data?.sessionId, 'call ID');
  const action = data?.action;
  if (!['accept', 'reject', 'end'].includes(action)) {
    fail('invalid-argument', 'Action must be accept, reject, or end.');
  }
  const sessionRef = db.doc(`callSessions/${sessionId}`);
  const result = await db.runTransaction(async (tx) => {
    const snapshot = await tx.get(sessionRef);
    const call = snapshot.data();
    if (!snapshot.exists) fail('not-found', 'This call no longer exists.');
    const nowMs = Date.now();
    const transition = callTransition(call, user.uid, action, nowMs);
    if (transition.error) fail(...transition.error);
    if (transition.noop) return { status: transition.status, notices: [] };

    const update = { status: transition.status };
    const notices = [];
    if (transition.status === 'accepted') {
      update.acceptedAt = FirestoreTimestamp.fromMillis(nowMs);
    } else {
      update.endedAt = FirestoreTimestamp.fromMillis(nowMs);
      update.endedBy = user.uid;
      update.durationSec = callDurationSec(call, nowMs);
    }
    tx.update(sessionRef, update);
    if (transition.notifyCallee) {
      notices.push(await stageCallNotice(db, env, tx, { ...call, id: sessionId }, call.calleeId));
    }
    return { status: transition.status, notices };
  });
  for (const notice of result.notices) {
    await notifyAfterCommit(db, env, notice.userId, notice.payload, notice.id);
  }
  return { status: result.status };
}

export async function expireVoiceCalls(db, env, nowMs = Date.now()) {
  const nowStamp = FirestoreTimestamp.fromMillis(nowMs);
  const [ringing, stale] = await Promise.all([
    db.collection('callSessions')
      .where('status', '==', 'ringing')
      .where('expiresAt', '<=', nowStamp)
      .limit(100)
      .get(),
    db.collection('callSessions')
      .where('status', '==', 'accepted')
      .where('acceptedAt', '<=', FirestoreTimestamp.fromMillis(nowMs - CALL_MAX_AGE_MS))
      .limit(100)
      .get(),
  ]);
  let missed = 0;
  let ended = 0;
  for (const sessionSnapshot of [...ringing.docs, ...stale.docs]) {
    const outcome = await db.runTransaction(async (tx) => {
      const currentSnapshot = await tx.get(sessionSnapshot.ref);
      const call = currentSnapshot.data();
      if (!currentSnapshot.exists) return null;
      const expiredRinging = isRingExpired(call, nowMs);
      const staleAccepted = isStaleCall(call, nowMs);
      if (!expiredRinging && !staleAccepted) return null;
      const update = {
        status: expiredRinging ? 'missed' : 'ended',
        endedAt: nowStamp,
        endedBy: null,
        durationSec: expiredRinging ? 0 : callDurationSec(call, nowMs),
      };
      tx.update(sessionSnapshot.ref, update);
      if (expiredRinging) {
        const notices = [];
        for (const userId of [call.calleeId, call.callerId]) {
          notices.push(await stageCallNotice(
            db,
            env,
            tx,
            { ...call, id: sessionSnapshot.id },
            userId,
          ));
        }
        return { status: 'missed', notices };
      }
      return { status: 'ended', notices: [] };
    });
    if (!outcome) continue;
    if (outcome.status === 'missed') missed++;
    else ended++;
    for (const notice of outcome.notices) {
      await notifyAfterCommit(db, env, notice.userId, notice.payload, notice.id);
    }
  }
  return { missed, ended };
}

async function submitDonationDispute(db, identity, data) {
  const user = await actor(db, identity);
  const donationId = typeof data?.donationId === 'string' ? data.donationId : '';
  const reason = typeof data?.reason === 'string' ? data.reason.trim() : '';
  if (!donationId || !reason || reason.length > 1000) {
    fail('invalid-argument', 'Provide a donation and a reason up to 1000 characters.');
  }
  const donation = (await db.doc(`donations/${validateId(donationId, 'donation ID')}`).get()).data();
  if (!donation || (donation.donorId !== user.uid && donation.requesterId !== user.uid)) {
    fail('permission-denied', 'Donation unavailable.');
  }
  await rateLimit(db, `donation_dispute_${user.uid}`, 5);
  const reportId = `donation_${donationId}_${user.uid}`;
  const reportRef = db.doc(`misuse_reports/${reportId}`);
  if ((await reportRef.get()).exists) return { alreadySubmitted: true };
  await reportRef.create({
    reporterId: user.uid,
    reportedUserId: user.uid === donation.donorId ? donation.requesterId : donation.donorId,
    targetDonationId: donationId,
    title: 'Donation correction or dispute',
    description: reason,
    category: typeof data.category === 'string' ? data.category.slice(0, 50) : null,
    status: 'pending',
    reportedAt: now(),
  });
  return { submitted: true };
}

async function acknowledgeDonation(db, identity, data) {
  const user = await actor(db, identity);
  const donationId = validateId(data?.donationId, 'donation ID');
  const ref = db.doc(`donations/${donationId}`);
  const result = await db.runTransaction(async (tx) => {
    const donation = (await tx.get(ref)).data();
    if (!donation || donation.donorId !== user.uid) {
      fail('permission-denied', 'Only the donor can acknowledge this donation.');
    }
    if (!donation.completedAt) fail('failed-precondition', 'The receiver must confirm first.');
    if (donation.disputed === true) fail('failed-precondition', 'This donation is under review.');
    if (donation.donorAcknowledgedAt) return { alreadyAcknowledged: true };
    const stamp = now();
    tx.update(ref, { donorAcknowledgedBy: user.uid, donorAcknowledgedAt: stamp });
    const auditRef = db.collection('audit_logs').doc();
    tx.create(auditRef, {
      action: 'donation_acknowledged',
      actorId: user.uid,
      recordId: donationId,
      createdAt: stamp,
    });
    return { acknowledged: true };
  });
  return result;
}

async function disputeDonation(db, identity, data) {
  const user = await actor(db, identity);
  const donationId = typeof data?.donationId === 'string' ? data.donationId : '';
  const reason = typeof data?.reason === 'string' ? data.reason.trim() : '';
  if (!donationId || !reason || reason.length > 1000) {
    fail('invalid-argument', 'Provide a reason up to 1000 characters.');
  }
  const ref = db.doc(`donations/${validateId(donationId, 'donation ID')}`);
  const donation = (await ref.get()).data();
  if (!donation || donation.donorId !== user.uid) {
    fail('permission-denied', 'Only the donor can dispute this donation.');
  }
  await rateLimit(db, `donation_dispute_${user.uid}`, 5);
  const reportRef = db.doc(`misuse_reports/donation_${donationId}_${user.uid}`);
  if ((await reportRef.get()).exists) return { alreadySubmitted: true };
  const stamp = now();
  await db.runTransaction(async (tx) => {
    const current = (await tx.get(ref)).data();
    if (!current || current.donorId !== user.uid) {
      fail('permission-denied', 'Only the donor can dispute this donation.');
    }
    if ((await tx.get(reportRef)).exists) return;
    tx.update(ref, {
      disputed: true,
      status: 'disputed',
      disputedBy: user.uid,
      disputedAt: stamp,
    });
    tx.create(reportRef, {
      reporterId: user.uid,
      reportedUserId: donation.requesterId || null,
      targetDonationId: donationId,
      title: 'Donation dispute',
      description: reason,
      category: typeof data.category === 'string' ? data.category.slice(0, 50) : null,
      status: 'pending',
      reportedAt: stamp,
    });
    tx.create(db.collection('audit_logs').doc(), {
      action: 'donation_disputed',
      actorId: user.uid,
      recordId: donationId,
      createdAt: stamp,
    });
  });
  return { disputed: true };
}

async function getDonorContact(db, identity) {
  await actor(db, identity);
  fail('permission-denied', 'Automatic phone disclosure is disabled. Use in-app communication.');
}

function closeRequest(db, identity, data) {
  actorId(identity);
  if (data?.status != null && data.status !== 'cancelled') {
    fail('invalid-argument', 'Only request cancellation is supported.');
  }
  return closeInternal(db, identity, data?.requestId);
}

async function expireOpenRequests(db) {
  let cursor = null;
  do {
    let query = db.collection('blood_requests')
      .where('status', 'in', OPEN_STATUSES)
      .orderBy('__name__')
      .limit(100);
    if (cursor) query = query.startAfter(cursor);
    const page = await query.get();
    for (const doc of page.docs) {
      if (isExpired(doc.data())) await closeInternal(db, { uid: 'system' }, doc.id, true);
    }
    cursor = page.size === 100 ? page.docs.at(-1).id : null;
  } while (cursor);
}

async function submitReport(db, identity, data) {
  const user = await actor(db, identity);
  const title = text(data?.title, 100, true);
  const description = text(data?.description, 2000, true);
  await rateLimit(db, `reports_${user.uid}`, 10);
  const collection = data?.feedback === true ? 'feedback' : 'misuse_reports';
  const ref = db.collection(collection).doc();
  await ref.create({
    reporterId: user.uid,
    title,
    description,
    reportType: 'other',
    reportedUserId: typeof data?.reportedUserId === 'string' && data.reportedUserId.length <= 128 ? data.reportedUserId : null,
    targetRequestId: typeof data?.targetRequestId === 'string' && data.targetRequestId.length <= 128 ? data.targetRequestId : null,
    status: 'pending',
    reportedAt: now(),
  });
  return { id: ref.id };
}

async function exportPage(db, identity, data) {
  const user = await actor(db, identity);
  const allowed = ['users', 'blood_requests', 'donations', 'sosRequests', 'misuse_reports', 'feedback', 'notifications', 'audit_logs'];
  if (!allowed.includes(data?.collection)) fail('invalid-argument', 'Invalid export collection.');
  await rateLimit(db, `export_${user.uid}`, user.role === 'admin' ? 60 : 15);
  let query = db.collection(data.collection);
  if (data.admin === true) {
    if (user.role !== 'admin') fail('permission-denied', 'Administrator required.');
  } else {
    const fields = {
      users: 'uid',
      blood_requests: 'requesterId',
      donations: 'donorId',
      sosRequests: 'receiverId',
      misuse_reports: 'reporterId',
      feedback: 'reporterId',
      notifications: 'userId',
    };
    if (!fields[data.collection]) fail('permission-denied', 'Private export unavailable.');
    query = query.where(fields[data.collection], '==', user.uid);
  }
  query = query.orderBy('__name__').limit(100);
  if (data.cursor) {
    query = query.startAfter(validateId(data.cursor, 'cursor'));
  }
  const snap = await query.get();
  const items = snap.docs.map((doc) => {
    const item = { id: doc.id, ...serialize(doc.data()) };
    if (data.admin !== true) {
      delete item.adminNotes;
      delete item.adminReviewedBy;
    }
    return item;
  });
  if (data.admin === true && !data.cursor) {
    await db.collection('audit_logs').doc().create({
      action: 'admin_export',
      actorId: user.uid,
      collection: data.collection,
      createdAt: now(),
    });
  }
  return { items, cursor: snap.size === 100 ? snap.docs.at(-1).id : null };
}

async function adminAction(db, identity, data) {
  const admin = await adminActor(db, identity);
  const collection = data?.collection;
  const id = validateId(data?.id, 'record ID');
  const updates = data?.updates;
  const fields = {
    users: ['name', 'bloodGroup', 'status'],
    misuse_reports: ['status', 'adminNotes'],
    feedback: ['status', 'adminNotes'],
  };
  if (!fields[collection] || !updates || typeof updates !== 'object' || Array.isArray(updates)
      || Object.keys(updates).some((k) => !fields[collection].includes(k))) {
    fail('invalid-argument', 'Invalid administrative update.');
  }
  if (collection === 'users' && (id === admin.uid
      || (updates.status !== undefined && !['approved', 'rejected', 'suspended'].includes(updates.status)))) {
    fail('failed-precondition', 'Invalid account status change.');
  }
  if (updates.name !== undefined && (typeof updates.name !== 'string' || updates.name.trim().length < 2 || updates.name.length > 100)) {
    fail('invalid-argument', 'Invalid name.');
  }
  if (updates.bloodGroup !== undefined && !['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'].includes(updates.bloodGroup)) {
    fail('invalid-argument', 'Invalid blood group.');
  }
  if (collection !== 'users' && updates.status !== undefined && !['pending', 'investigating', 'resolved', 'dismissed'].includes(updates.status)) {
    fail('invalid-argument', 'Invalid report status.');
  }
  if (updates.adminNotes !== undefined && (typeof updates.adminNotes !== 'string' || updates.adminNotes.length > 2000)) {
    fail('invalid-argument', 'Notes are too long.');
  }
  await db.runTransaction(async (tx) => {
    const ref = db.doc(`${collection}/${id}`);
    const before = await tx.get(ref);
    if (!before.exists) fail('not-found', 'Record unavailable.');
    tx.update(ref, {
      ...updates,
      ...(collection !== 'users' ? { adminReviewedBy: admin.uid, reviewedAt: now() } : {}),
    });
    tx.create(db.collection('audit_logs').doc(), {
      action: 'admin_update',
      actorId: admin.uid,
      collection,
      recordId: id,
      fields: Object.keys(updates),
      createdAt: now(),
    });
    if (collection !== 'users' && updates.status && before.data()?.reporterId) {
      tx.create(db.collection('notifications').doc(), {
        userId: before.data().reporterId,
        title: 'Report status updated',
        body: `Your report is ${updates.status}.`,
        type: 'report_update',
        relatedId: id,
        isRead: false,
        createdAt: now(),
      });
    }
  });
  return { updated: true };
}

async function adminRequestAction(db, identity, data) {
  const admin = await adminActor(db, identity);
  const id = validateId(data?.id, 'record ID');
  const action = data?.action;
  if (!['close', 'archive'].includes(action)) fail('invalid-argument', 'Invalid action.');
  if (data?.sos === true) await resolveSos(db, identity, { sosId: id });
  else await closeRequest(db, identity, { requestId: id });
  const collection = data?.sos === true ? 'sosRequests' : 'blood_requests';
  if (action === 'archive') {
    await db.doc(`${collection}/${id}`).update({ archived: true });
  }
  await db.collection('audit_logs').doc().create({
    action: `admin_${action}`,
    actorId: admin.uid,
    collection,
    recordId: id,
    createdAt: now(),
  });
  return { updated: true };
}

async function inviteDonor(db, env, identity, data) {
  const user = await actor(db, identity);
  await rateLimit(db, `invite_${user.uid}`, 30);
  const requestId = validateId(data?.requestId, 'request ID');
  const donorId = validateId(data?.donorId, 'donor ID');
  const reqRef = db.doc(`blood_requests/${requestId}`);
  const request = (await reqRef.get()).data();
  if (!request || (request.requesterId !== user.uid && user.role !== 'admin')) {
    fail('permission-denied', 'Only the requester or administrator can invite donors.');
  }
  assertOpen(request);
  const donor = (await db.doc(`users/${donorId}`).get()).data();
  if (!isActive(donor) || donor.isDonor !== true || donor.isAvailable !== true) {
    fail('failed-precondition', 'Donor is not currently available.');
  }
  await reqRef.collection('invites').doc(donorId).set({
    donorId,
    requestId,
    status: 'invited',
    invitedBy: user.uid,
    updatedAt: now(),
    createdAt: now(),
  }, { merge: true });
  await notify(db, env, donorId, {
    title: 'Donation invitation',
    body: `You were invited to donate ${request.bloodGroup || ''} blood at ${request.hospitalName || 'a hospital'}.`,
    type: 'blood_request',
    relatedId: requestId,
    data: { requestId, type: 'blood_request' },
  }, { id: `invite_${requestId}_${donorId}` });
  return { invited: true };
}

export async function startPreAcceptChat(db, identity, data) {
  const user = await actor(db, identity);
  assertPayloadFields(data, ['requestId', 'donorId']);
  await rateLimit(db, `chat_start_${user.uid}`, 30);
  const requestId = validateId(data?.requestId, 'request ID');
  const reqRef = db.doc(`blood_requests/${requestId}`);
  const request = (await reqRef.get()).data();
  if (!request) fail('not-found', 'This request no longer exists.');
  assertOpen(request);

  const isRequester = request.requesterId === user.uid;
  const donorId = isRequester
    ? validateId(data?.donorId, 'donor ID')
    : user.uid;
  if (donorId === request.requesterId) {
    fail('invalid-argument', 'You cannot chat with yourself.');
  }

  const donor = isRequester
    ? (await db.doc(`users/${donorId}`).get()).data()
    : user;
  if (!isActive(donor) || donor.isDonor !== true) {
    fail('failed-precondition', 'Donor account is unavailable.');
  }
  if (isRequester && donor.isAvailable !== true) {
    fail('failed-precondition', 'Donor is not currently available.');
  }
  if (!isCompatible(donor.bloodGroup, request.bloodGroup)) {
    fail('failed-precondition', 'Donor blood group does not match this request.');
  }

  const conversationId = `${requestId}_${donorId}`;
  const convRef = db.doc(`conversations/${conversationId}`);
  const existing = (await convRef.get()).data();
  if (existing) {
    if (existing.closed === true
        || (Array.isArray(existing.blockedUserIds) && existing.blockedUserIds.includes(user.uid))
        || (existing.blocks && typeof existing.blocks === 'object' && Object.hasOwn(existing.blocks, user.uid))) {
      fail('permission-denied', 'Chat is unavailable for this conversation.');
    }
  } else {
    await convRef.set({
      requestId,
      participantIds: [request.requesterId, donorId],
      participantNames: {
        [request.requesterId]: request.requesterName || 'Requester',
        [donorId]: donor.name || 'Donor',
      },
      bloodGroup: request.bloodGroup || '',
      hospitalName: request.hospitalName || '',
      preAccept: true,
      updatedAt: now(),
    }, { merge: true });
  }
  return {
    conversationId,
    title: isRequester ? (donor.name || 'Donor') : (request.requesterName || 'Requester'),
  };
}

export async function sendPreAcceptMessage(db, env, identity, data) {
  const user = await actor(db, identity);
  assertPayloadFields(data, ['conversationId', 'body']);
  const conversationId = validateId(data?.conversationId, 'conversation ID');
  const body = text(data?.body, 2000, true);
  if (!body || body.length > 2000) {
    fail('invalid-argument', 'Message must be between 1 and 2000 characters.');
  }
  await rateLimit(db, `chat_msg_${user.uid}`, 60, 5 * 60_000);

  const conversationRef = db.doc(`conversations/${conversationId}`);
  const messageId = crypto.randomUUID();
  const messageRef = conversationRef.collection('messages').doc(messageId);
  const notificationKey = `chat_${conversationId}_${messageId}`;

  const recipientId = await db.runTransaction(async (tx) => {
    const conversationSnapshot = await tx.get(conversationRef);
    const conversation = conversationSnapshot.data();
    const ids = conversation?.participantIds;
    if (!conversationSnapshot.exists || !conversation || !Array.isArray(ids)
        || ids.length !== 2 || new Set(ids).size !== 2 || !ids.includes(user.uid)) {
      fail('permission-denied', 'Conversation unavailable.');
    }
    if (conversation.closed === true || chatMessageBlocked(conversation, user.uid)) {
      fail('permission-denied', 'You cannot send messages in this conversation.');
    }
    const recipient = ids.find((id) => id !== user.uid);
    const [recipientSnapshot, requestSnapshot] = await Promise.all([
      tx.get(db.doc(`users/${recipient}`)),
      tx.get(db.doc(`blood_requests/${validateId(conversation.requestId, 'request ID')}`)),
    ]);
    const request = requestSnapshot.data();
    if (!isActive(recipientSnapshot.data()) || !actionable(request) || !ids.includes(request.requesterId)) {
      fail('failed-precondition', 'This conversation is no longer active.');
    }
    const donorId = ids.find((id) => id !== request.requesterId);
    const commitmentActive = ASSIGNMENT_STATUSES.includes(assignments(request)[donorId]?.status);
    if (!commitmentActive && conversation.preAccept !== true) {
      fail('permission-denied', 'Pre-accept messaging is not enabled for this conversation.');
    }

    tx.create(messageRef, {
      senderId: user.uid,
      body,
      createdAt: now(),
    });
    tx.update(conversationRef, {
      [`unread.${recipient}`]: FieldValue.increment(1),
      lastMessage: chatMessagePreview({ body }),
      lastMessageAt: now(),
      lastMessageSenderId: user.uid,
      updatedAt: now(),
    });
    await notify(db, env, recipient, {
      type: 'chat_message',
      relatedId: conversationId,
      title: 'New message',
      body: 'Open the app to view your message.',
    }, { id: notificationKey, transaction: tx });
    return recipient;
  });

  try {
    await notify(db, env, recipientId, {
      type: 'chat_message',
      relatedId: conversationId,
      title: 'New message',
      body: 'Open the app to view your message.',
    }, { id: notificationKey, record: false });
  } catch (error) {
    console.warn('Pre-accept chat push notification failed:', error?.message || error);
  }
  return { messageId, conversationId };
}

async function markDonorNotReady(db, identity, data) {
  const user = await actor(db, identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const donorId = validateId(data?.donorId, 'donor ID');
  const reqRef = db.doc(`blood_requests/${requestId}`);
  const request = (await reqRef.get()).data();
  if (!request || (request.requesterId !== user.uid && user.role !== 'admin')) {
    fail('permission-denied', 'Only the requester or administrator can update this.');
  }
  await reqRef.collection('notReadyDonors').doc(donorId).set({
    donorId,
    markedBy: user.uid,
    updatedAt: now(),
  }, { merge: true });
  return { updated: true };
}

async function participantRequests(db, identity, data) {
  const user = await actor(db, identity);
  const mode = data?.mode === 'active' ? 'active' : 'responses';
  const query = db.collection('blood_requests')
    .where('participantIds', 'array-contains', user.uid)
    .orderBy('__name__')
    .limit(50);
  const cursor = data?.cursor ? validateId(data.cursor, 'cursor') : null;
  const page = await (cursor ? query.startAfter(cursor) : query).get();
  const items = [];
  for (const doc of page.docs) {
    const request = doc.data();
    const own = assignments(request)[user.uid];
    if (request.requesterId === user.uid) continue;
    const isActiveAssignment = own && ASSIGNMENT_STATUSES.includes(own.status) && actionable(request);
    if (mode === 'active' && !isActiveAssignment) continue;
    items.push({
      ...requestSummary(request, doc.id, user),
      responseStatus: own?.status || (isActiveAssignment ? 'accepted' : 'unknown'),
    });
  }
  return {
    items,
    cursor: page.size === 50 ? page.docs.at(-1).id : null,
  };
}

async function donorInvitations(db, identity, data) {
  const user = await actor(db, identity);
  if (user.isDonor !== true) fail('permission-denied', 'Donor account required.');
  const cursor = data?.cursor ? validateId(data.cursor, 'cursor') : null;
  let query = db.collection('blood_requests')
    .where('status', 'in', OPEN_STATUSES)
    .orderBy('__name__')
    .limit(40);
  if (cursor) query = query.startAfter(cursor);
  const page = await query.get();
  const items = [];
  for (const doc of page.docs) {
    const request = doc.data();
    if (request.requesterId === user.uid || !actionable(request)) continue;
    const invite = (await doc.ref.collection('invites').doc(user.uid).get()).data();
    if (invite?.status !== 'invited') continue;
    items.push(requestSummary(request, doc.id, user));
  }
  return {
    items,
    cursor: page.size === 40 ? page.docs.at(-1).id : null,
  };
}

async function donorAwarenessBanners(db, env, identity) {
  const user = await actor(db, identity);
  if (user.role !== 'donor' || user.isDonor !== true) return { items: [] };
  const currentTime = Date.now();
  let banners = await sharedEdgeCache.get('banners:active', env);
  if (!Array.isArray(banners)) {
    const snap = await db.collection('awareness_banners')
      .where('active', '==', true)
      .limit(50)
      .get();
    banners = snap.docs.map((doc) => ({ id: doc.id, ...serialize(doc.data()) }));
    await sharedEdgeCache.set('banners:active', banners, 30, env);
  }
  const items = banners
    .filter((b) => (Number(b.startAt) || 0) <= currentTime && (!b.endAt || Number(b.endAt) > currentTime))
    .sort((a, b) => (Number(b.priority) || 0) - (Number(a.priority) || 0));
  return { items };
}

async function recordBannerEvent(db, identity, data) {
  const user = await actor(db, identity);
  if (user.role !== 'donor' || user.isDonor !== true) {
    fail('permission-denied', 'Donor mode required.');
  }
  const bannerId = validateId(data?.id, 'banner ID');
  const event = data?.event;
  if (!['view', 'click'].includes(event)) fail('invalid-argument', 'Invalid event.');
  const revision = Number.isInteger(data?.revision) ? data.revision : 1;
  const eventRef = db.doc(`awareness_banners/${bannerId}/events/${user.uid}_${revision}_${event}`);
  const created = await db.runTransaction(async (tx) => {
    if ((await tx.get(eventRef)).exists) return false;
    tx.create(eventRef, {
      userId: user.uid,
      revision,
      event,
      createdAt: now(),
    });
    tx.update(db.doc(`awareness_banners/${bannerId}`), {
      [event === 'view' ? 'views' : 'clicks']: FieldValue.increment(1),
    });
    return true;
  });
  return { recorded: created };
}

async function adminAnalytics(db, env, identity, data) {
  await adminActor(db, identity);
  const d = data || {};
  const group = typeof d.bloodGroup === 'string' && d.bloodGroup.trim() ? d.bloodGroup.trim() : null;
  const start = Number(d.startMs) || Date.now() - 90 * DAY_MS;
  const end = Number(d.endMs) || Date.now();
  const cacheSeconds = Number(env?.ADMIN_ANALYTICS_CACHE_SECONDS || 300);
  const key = `${start}_${end}_${group || 'all'}`.replace(/[^A-Za-z0-9_-]/g, '_');
  const cacheRef = db.doc(`admin_cache/analytics_v2_${key}`);
  if (!d.forceRefresh) {
    const cached = await cacheRef.get();
    if (cached.exists && Date.now() - Number(cached.data()?.generatedAt || 0) < cacheSeconds * 1000) {
      return { ...serialize(cached.data()), cacheHit: true };
    }
  }
  const lo = FirestoreTimestamp.fromMillis(start);
  const hi = FirestoreTimestamp.fromMillis(end);
  const CAP = 1000;
  let approximate = false;
  const countQuery = async (q) => {
    const snap = await q.limit(CAP).get();
    if (snap.size >= CAP) approximate = true;
    return snap.size;
  };
  let reqQuery = db.collection('blood_requests').where('createdAt', '>=', lo).where('createdAt', '<=', hi);
  if (group) reqQuery = reqQuery.where('bloodGroup', '==', group);

  const [reqSnap, donorSnap, verificationCount, reportCount, disputeSnap] = await Promise.all([
    reqQuery.limit(CAP).get(),
    db.collection('users').where('isDonor', '==', true).limit(CAP).get(),
    countQuery(db.collection('verification_requests').where('status', '==', 'pending')),
    countQuery(db.collection('misuse_reports').where('status', '==', 'pending')),
    db.collection('misuse_reports').where('status', '==', 'pending').limit(CAP).get(),
  ]);
  if (reqSnap.size >= CAP || donorSnap.size >= CAP || disputeSnap.size >= CAP) approximate = true;

  const statuses = ['pending', 'accepted', 'fulfilled', 'partially_fulfilled', 'cancelled', 'expired'];
  const groups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
  const counts = Object.fromEntries(statuses.map((s) => [s, 0]));
  const byBloodGroup = Object.fromEntries(groups.map((g) => [g, 0]));
  counts.urgent = 0;
  counts.pending_review = 0;
  for (const doc of reqSnap.docs) {
    const r = doc.data();
    if (r.status in counts) counts[r.status]++;
    if (r.bloodGroup in byBloodGroup) byBloodGroup[r.bloodGroup]++;
    if (['urgent', 'critical', 'life_threatening'].includes(String(r.urgency || '').toLowerCase())) counts.urgent++;
    if (r.reviewStatus === 'pending_review') counts.pending_review++;
  }
  counts.open = counts.pending + counts.accepted + counts.partially_fulfilled;

  const activeDays = Number(env?.ACTIVE_DONOR_DAYS || 90);
  const activeCutoff = Date.now() - activeDays * DAY_MS;
  const nowMs = Date.now();
  let available = 0;
  let activeDonors = 0;
  let verifiedDonors = 0;
  for (const doc of donorSnap.docs) {
    const u = doc.data();
    if (u.isAvailable === true) {
      available++;
      if (millis(u.lastActiveAt) >= activeCutoff) activeDonors++;
    }
    if (u.profileVerified === true && millis(u.profileVerifiedUntil) > nowMs) verifiedDonors++;
  }
  const disputes = disputeSnap.docs.filter((doc) => typeof doc.data()?.targetDonationId === 'string' && doc.data().targetDonationId.length > 0).length;
  const totalRequests = reqSnap.size;
  const result = {
    startMs: start,
    endMs: end,
    generatedAt: nowMs,
    cacheSeconds,
    cacheHit: false,
    activeDonorDays: activeDays,
    counts,
    byBloodGroup,
    donors: {
      total: donorSnap.size,
      available,
      active: activeDonors,
      verified: verifiedDonors,
    },
    responseRate: { numerator: 0, denominator: totalRequests },
    fulfilmentRate: { numerator: counts.fulfilled + counts.partially_fulfilled, denominator: totalRequests },
    timings: {
      firstResponse: { sampleSize: 0, notEnoughData: true },
      fulfilment: { sampleSize: 0, notEnoughData: true },
    },
    dailyRequests: [],
    pendingVerifications: verificationCount,
    openReports: reportCount,
    openDonationDisputes: disputes,
    approximate,
  };
  await cacheRef.set(result);
  return result;
}

async function reviewEmergencyRequest(db, identity, data) {
  const admin = await adminActor(db, identity);
  const d = data || {};
  if (!['approved', 'rejected', 'flagged', 'clarification'].includes(d.decision)
      || typeof d.note !== 'string' || !d.note.trim() || d.note.length > 1000) {
    fail('invalid-argument', 'Decision and note are required.');
  }
  const targetId = validateId(d.id, 'review identifier');
  const collection = d.sos === true ? 'sosRequests' : 'blood_requests';
  const ref = db.doc(`${collection}/${targetId}`);
  const stamp = now();
  await db.runTransaction(async (tx) => {
    const targetSnap = await tx.get(ref);
    const target = targetSnap.data();
    if (!target) fail('not-found', 'Request unavailable.');
    const rootRef = d.sos === true && target.requestId
      ? db.doc(`blood_requests/${target.requestId}`)
      : d.sos === true ? null : ref;
    const root = rootRef ? (rootRef.path === ref.path ? target : (await tx.get(rootRef)).data()) : null;
    if (d.sos === true && target.requestId && (!root || root.sosId !== targetId)) {
      fail('failed-precondition', 'Linked request unavailable.');
    }
    const sosRef = d.sos !== true && root?.sosId ? db.doc(`sosRequests/${root.sosId}`) : null;
    const linked = sosRef ? (await tx.get(sosRef)).data() : null;
    if (sosRef && (!linked || linked.requestId !== ref.id)) {
      fail('failed-precondition', 'Linked SOS unavailable.');
    }
    const commitments = assignments(root || {});
    const release = d.decision === 'rejected' && root && OPEN_STATUSES.includes(root.status);
    const ids = release ? Object.keys(commitments).filter((uid) => ASSIGNMENT_STATUSES.includes(commitments[uid]?.status)) : [];
    const donors = await Promise.all(ids.map((uid) => tx.get(db.doc(`users/${uid}`))));
    const review = {
      reviewStatus: d.decision,
      reviewerId: admin.uid,
      reviewNote: d.note.trim(),
      reviewedAt: stamp,
    };
    tx.update(ref, review);
    if (rootRef && rootRef.path !== ref.path) tx.update(rootRef, review);
    if (sosRef) tx.update(sosRef, review);
    if (release) {
      for (const donor of donors) {
        commitments[donor.id] = { ...commitments[donor.id], status: 'released' };
        if (donor.data()?.activeRequestId === rootRef.id) {
          tx.update(donor.ref, { activeRequestId: FieldValue.delete() });
        }
      }
      tx.update(rootRef, {
        status: 'cancelled',
        commitments,
        acceptedDonorIds: [],
        acceptedDonorId: FieldValue.delete(),
        closedAt: stamp,
      });
    }
    const closingSos = d.sos === true ? ref : sosRef;
    if (d.decision === 'rejected' && closingSos) {
      tx.update(closingSos, { status: 'cancelled', isResolved: true, resolvedAt: stamp });
    }
    tx.create(db.collection('audit_logs').doc(), {
      action: `emergency_${d.decision}`,
      actorId: admin.uid,
      collection,
      recordId: targetId,
      createdAt: stamp,
      note: d.note.trim(),
    });
    const recipient = target.requesterId || target.receiverId;
    if (recipient) {
      tx.set(db.doc(`notifications/emergency_${targetId}_${d.decision}`), {
        userId: recipient,
        type: 'request_review',
        relatedId: targetId,
        title: 'Request review updated',
        body: 'Your emergency request review status changed. Open request tracking.',
        isRead: false,
        createdAt: stamp,
      });
    }
  });
  return { updated: true };
}

async function reviewVerification(db, env, identity, data) {
  const admin = await adminActor(db, identity);
  const d = data || {};
  const userId = validateId(d.userId, 'user ID');
  if (!['approved', 'rejected', 'more_info_needed'].includes(d.decision)
      || typeof d.note !== 'string' || !d.note.trim() || d.note.length > 2000) {
    fail('invalid-argument', 'Decision and review note are required.');
  }
  const expiryDays = Number(env?.VERIFIED_PROFILE_EXPIRY_DAYS || 365);
  const ref = db.doc(`verification_requests/${userId}`);
  const stamp = now();
  const updates = {
    status: d.decision,
    reviewerId: admin.uid,
    reviewNote: d.note.trim(),
    reviewedAt: stamp,
  };
  if (d.decision === 'approved') {
    updates.expiresAt = FirestoreTimestamp.fromMillis(Date.now() + expiryDays * DAY_MS);
  }
  await db.runTransaction(async (tx) => {
    const existing = await tx.get(ref);
    if (!existing.exists) fail('not-found', 'Verification request not found.');
    tx.update(ref, updates);
    tx.update(db.doc(`users/${userId}`), {
      profileVerificationStatus: d.decision,
      profileVerified: d.decision === 'approved',
      profileVerifiedUntil: updates.expiresAt || null,
    });
    tx.create(db.collection('audit_logs').doc(), {
      action: `verification_${d.decision}`,
      actorId: admin.uid,
      recordId: userId,
      createdAt: stamp,
      note: d.note.trim(),
    });
    tx.create(db.doc(`notifications/verification_${userId}_${stamp.toMillis()}`), {
      userId,
      type: 'verification_decision',
      relatedId: userId,
      title: 'Profile verification updated',
      body: 'Your profile verification status was updated. Open the app for details.',
      isRead: false,
      createdAt: stamp,
    });
  });
  return { updated: true };
}

function validateBannerPayload(d) {
  const validText = (v, max) => typeof v === 'string' && v.trim().length > 0 && v.trim().length <= max;
  for (const locale of ['en', 'ur']) {
    if (!validText(d[locale]?.title, 80) || !validText(d[locale]?.description, 240) || !validText(d[locale]?.button, 40)) {
      fail('invalid-argument', 'Both languages need a title, description and button label.');
    }
  }
  if (!['requests', 'profile', 'history'].includes(d.action)
      || typeof d.active !== 'boolean'
      || !Number.isInteger(d.priority) || d.priority < 0 || d.priority > 100) {
    fail('invalid-argument', 'Invalid action, status or priority.');
  }
  if (!Number.isFinite(d.startAt) || !Number.isFinite(d.endAt) || d.endAt <= d.startAt) {
    fail('invalid-argument', 'End date must be after the start date.');
  }
  if (d.imageUrl && (typeof d.imageUrl !== 'string' || d.imageUrl.length > 2048 || !/^https:\/\//.test(d.imageUrl))) {
    fail('invalid-argument', 'Use an HTTPS image URL.');
  }
  return {
    en: d.en,
    ur: d.ur,
    action: d.action,
    active: d.active,
    priority: d.priority,
    startAt: d.startAt,
    endAt: d.endAt,
    imageUrl: d.imageUrl || '',
    audience: 'donor',
  };
}

async function manageAwarenessBanner(db, identity, data) {
  const admin = await adminActor(db, identity);
  const d = data || {};
  if (d.id != null && (typeof d.id !== 'string' || !/^[a-zA-Z0-9_-]{1,128}$/.test(d.id))) {
    fail('invalid-argument', 'Invalid banner.');
  }
  const banner = validateBannerPayload(d);
  const ref = d.id ? db.doc(`awareness_banners/${d.id}`) : db.collection('awareness_banners').doc();
  const stamp = now();
  await db.runTransaction(async (tx) => {
    const previous = await tx.get(ref);
    tx.set(ref, {
      ...banner,
      revision: (previous.data()?.revision || 0) + 1,
      updatedAt: stamp,
      updatedBy: admin.uid,
    }, { merge: true });
    tx.create(db.collection('audit_logs').doc(), {
      actorId: admin.uid,
      action: 'awareness_banner_saved',
      targetId: ref.id,
      createdAt: stamp,
    });
  });
  return { id: ref.id };
}

export async function callWorkflow(name, identity, data, env, options = {}) {
  const db = new FirestoreRestClient(env);
  const execute = async () => {
    switch (name) {
      case 'adminAnalytics':
        return adminAnalytics(db, env, identity, data);
      case 'reviewEmergencyRequest':
        return reviewEmergencyRequest(db, identity, data);
      case 'reviewVerification':
        return reviewVerification(db, env, identity, data);
      case 'manageAwarenessBanner': {
        const res = await manageAwarenessBanner(db, identity, data);
        scheduleBackground(options, () => sharedEdgeCache.del('banners:active', env));
        return res;
      }
      case 'participantRequests':
        return participantRequests(db, identity, data);
      case 'donorInvitations':
        return donorInvitations(db, identity, data);
      case 'donorAwarenessBanners':
        return donorAwarenessBanners(db, env, identity);
      case 'recordBannerEvent':
        return recordBannerEvent(db, identity, data);
      case 'submitReport':
        return submitReport(db, identity, data);
      case 'exportPage':
        return exportPage(db, identity, data);
      case 'adminAction':
        return adminAction(db, identity, data);
      case 'adminRequestAction':
        return adminRequestAction(db, identity, data);
      case 'inviteDonor':
        return inviteDonor(db, env, identity, data);
      case 'markDonorNotReady':
        return markDonorNotReady(db, identity, data);
      case 'manageHospital':
        return manageHospital(db, identity, data);
      case 'suggestHospital':
        return suggestHospital(db, identity, data);
      case 'manageBloodDrive':
        return manageBloodDrive(db, identity, data);
      case 'updateTravelStatus':
        return updateTravelStatus(db, identity, data);
      case 'createAppointment':
        return createAppointment(db, identity, data);
      case 'cancelAppointment':
        return cancelAppointment(db, identity, data);
      case 'notifyChatMessage':
        return notifyChatMessage(db, env, identity, data);
      case 'startPreAcceptChat':
        return startPreAcceptChat(db, identity, data);
      case 'sendPreAcceptMessage':
        return sendPreAcceptMessage(db, env, identity, data);
      case 'markConversationRead':
        return markConversationRead(db, identity, data);
      case 'blockUser':
        return blockUser(db, identity, data);
      case 'unblockUser':
        return unblockUser(db, identity, data);
      case 'reportConversation':
        return reportConversation(db, identity, data);
      case 'sharePhoneNumber':
        return sharePhoneNumber(db, env, identity, data);
      case 'createSosAlert':
        return createSosAlert(db, env, identity, data);
      case 'getSos':
        return getSos(db, identity, data);
      case 'resolveSos':
        return resolveSos(db, identity, data);
      case 'confirmDonation':
        return confirmDonation(db, env, identity, data);
      case 'donationHistory':
        return donationHistory(db, identity, data);
      case 'verifyCertificate':
        return verifyCertificate(db, identity, data);
      case 'manageRewardItem':
        return manageRewardItem(db, identity, data);
      case 'redeemReward':
        return redeemReward(db, identity, data);
      case 'adminUpdateRedemption':
        return adminUpdateRedemption(db, identity, data, env);
      case 'createVoiceCallSession':
        return createVoiceCallSession(db, env, identity, data);
      case 'getVoiceCallToken':
        return getVoiceCallToken(db, env, identity, data);
      case 'updateVoiceCallSession':
        return updateVoiceCallSession(db, env, identity, data);
      case 'acknowledgeDonation':
        return acknowledgeDonation(db, identity, data);
      case 'disputeDonation':
        return disputeDonation(db, identity, data);
      case 'submitDonationDispute':
        return submitDonationDispute(db, identity, data);
      case 'getDonorContact':
        return getDonorContact(db, identity);
      case 'createBloodRequest':
        return createBloodRequest(db, env, identity, data);
      case 'acceptDonation':
        return acceptDonation(db, identity, data);
      case 'declineRequest':
        return declineRequest(db, identity, data);
      case 'updateAssignment':
        return updateAssignment(db, identity, data);
      case 'closeRequest':
        return closeRequest(db, identity, data);
      case 'getRequest':
        return getRequest(db, identity, data);
      case 'discoverRequests':
        return discoverRequests(db, identity, data);
      case 'findDonors':
        return findDonors(db, identity, data);
      case 'notifyRequest':
        return notifyRequest(db, env, identity, data);
      default:
        fail('not-found', `Unsupported workflow: ${name}`);
    }
  };
  const result = await withIdempotency(
    db,
    identity,
    name,
    options?.idempotencyKey,
    execute,
  );
  if (env?.BACKGROUND_QUEUE && typeof env.BACKGROUND_QUEUE.send === 'function'
      && ['createBloodRequest', 'createSosAlert', 'confirmDonation'].includes(name)) {
    scheduleBackground(options, () => env.BACKGROUND_QUEUE.send({
      workflow: name,
      uid: identity.uid,
      timestampMs: Date.now(),
    }));
  }
  return result;
}

export async function expireOpenRequestsForWorker(env) {
  await expireOpenRequests(new FirestoreRestClient(env));
}

export async function runAppointmentReminders(db, env, currentTime = Date.now()) {
  const snapshot = await db.collection('donation_appointments')
    .where('status', '==', 'scheduled')
    .where(
      'scheduledAt',
      '<=',
      FirestoreTimestamp.fromMillis(currentTime + 24 * 60 * 60_000),
    )
    .orderBy('scheduledAt')
    .limit(500)
    .get();
  let reminded = 0;
  let closed = 0;
  for (const document of snapshot.docs) {
    const appointment = document.data();
    const action = appointmentAction(appointment, currentTime);
    if (!action) continue;
    if (action === 'close') {
      const donor = (await db.doc(`users/${appointment.donorId}`).get()).data();
      const outcome = closeAppointmentOutcome(
        millis(appointment.scheduledAt),
        donor?.lastDonationDate,
      );
      await document.ref.update({
        status: outcome,
        closedAt: now(),
        updatedAt: now(),
      });
      closed++;
      continue;
    }

    const is24Hour = action === 'remind24';
    const reminderField = is24Hour ? 'reminder24SentAt' : 'reminder2SentAt';
    await document.ref.update({ [reminderField]: now() });
    const formattedTime = new Intl.DateTimeFormat('en-GB', {
      timeZone: 'Asia/Karachi',
      weekday: 'short',
      day: 'numeric',
      month: 'short',
      hour: 'numeric',
      minute: '2-digit',
      hour12: true,
    }).format(new Date(millis(appointment.scheduledAt)));
    await notify(db, env, appointment.donorId, {
      title: is24Hour ? 'Donation appointment tomorrow' : 'Donation appointment soon',
      body: `Your donation at ${appointment.hospitalName || 'the hospital'} is on ${formattedTime}. Eat well, drink water and bring your CNIC.`,
      type: 'appointment_reminder',
      data: { appointmentId: document.id },
    }, { id: `appointment_${document.id}_${action}` });
    reminded++;
  }
  return { reminded, closed };
}
