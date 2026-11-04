import { sendPush } from './fcm.js';
import { FieldValue, FirestoreRestClient, FirestoreTimestamp } from './firestore_rest.js';
import { sendSosSms, startSosVoiceCall } from './twilio.js';
import { buildAgoraRtcToken } from './agora_token.js';

const OPEN_STATUSES = ['pending', 'accepted', 'partially_fulfilled'];
const ASSIGNMENT_STATUSES = ['accepted', 'agreed', 'awaiting_confirmation'];
export const SOS_RADIUS_STEPS_KM = [5, 10, 25, 50];
export const SOS_VOICE_CALL_COOLDOWN_MS = 24 * 60 * 60 * 1000;
export const SOS_VOICE_CALL_LIMIT = 20;
const ELIGIBILITY_MS = 90 * 86_400_000;
const DONATION_POINTS = 50;
const VOICE_CALL_TTL_MS = 60 * 60 * 1000;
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
const CITY_COMPONENTS_IGNORED = new Set([
  'pakistan', 'punjab', 'sindh', 'balochistan', 'khyber pakhtunkhwa',
  'azad kashmir', 'gilgit baltistan',
]);
const CITY_ONLY_DONOR_SCAN_LIMIT = 1000;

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
export const isCompatible = (donorGroup, recipientGroup) =>
  (GROUPS[recipientGroup] || []).includes(donorGroup);
const inPakistan = (lat, lng) => Number.isFinite(lat) && Number.isFinite(lng)
  && lat >= 23.5 && lat <= 37.1 && lng >= 60.8 && lng <= 77.9;

function sosCallCooldownMs(env) {
  const raw = env.SOS_CALL_COOLDOWN_HOURS;
  const hours = raw == null ? 24 : Number(raw);
  if (!Number.isFinite(hours) || hours < 0) {
    throw new Error('Invalid SOS_CALL_COOLDOWN_HOURS configuration.');
  }
  return hours * 60 * 60 * 1000;
}

function sosMaxCallsPerAlert(env) {
  const raw = env.SOS_MAX_CALLS_PER_ALERT;
  const limit = raw == null ? 20 : Number(raw);
  if (!Number.isInteger(limit) || limit < 0) {
    throw new Error('Invalid SOS_MAX_CALLS_PER_ALERT configuration.');
  }
  return limit;
}

function boundedConfig(env, key, fallback, maximum) {
  const raw = env[key];
  const value = raw == null ? fallback : Number(raw);
  if (!Number.isInteger(value) || value < 0 || value > maximum) {
    throw new Error(`Invalid ${key} configuration.`);
  }
  return value;
}

function requestNotifyScope(env) {
  const scope = env.REQUEST_NOTIFY_SCOPE || 'radius';
  if (!['radius', 'city', 'nationwide'].includes(scope)) {
    throw new Error('Invalid REQUEST_NOTIFY_SCOPE configuration.');
  }
  return scope;
}

function requestNotifyBatchSize(env) {
  return Math.max(1, boundedConfig(env, 'REQUEST_NOTIFY_BATCH_SIZE', 10, 25));
}

function maxDonorsPerRequest(env) {
  return Math.max(1, boundedConfig(env, 'MAX_DONORS_NOTIFIED_PER_REQUEST', 50, 100));
}

function maxRequestsPerDonorPerDay(env) {
  return boundedConfig(env, 'MAX_REQUESTS_PER_DONOR_PER_DAY', 5, 100);
}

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
  if (typeof value !== 'string' || value.trim().length > max || (required && !value.trim())) {
    fail('invalid-argument', 'Check the required text fields.');
  }
  return value.trim();
}

function validateCoordinates(data) {
  if (!inPakistan(data.latitude, data.longitude)) {
    fail('invalid-argument', 'Select a location inside Pakistan.');
  }
}

function areaComponents(value) {
  if (typeof value !== 'string') return [];
  return [...new Set(value.split(/[,،]/)
    .map((part) => part.trim().toLocaleLowerCase().replace(/\s+/g, ' '))
    .filter((part) => part.length >= 3 && !CITY_COMPONENTS_IGNORED.has(part)))];
}

function cityArea(value) {
  const components = areaComponents(value);
  return components.length ? components[components.length - 1].slice(0, 80) : '';
}

function publicCityArea(value) {
  if (typeof value !== 'string') return '';
  const candidate = value.split(/[,،]/).map((part) => part.trim()).filter(Boolean).at(-1) || '';
  if (candidate.length > 40 || /\d/.test(candidate)
      || /\b(?:house|street|road|lane|plot|flat|apartment|sector|block|floor|near|opposite)\b/i.test(candidate)) {
    return '';
  }
  return candidate.replace(/\s+/g, ' ');
}

export function isSameCityArea(donorLocation, requestAddress) {
  const donorAreas = areaComponents(donorLocation);
  const requestAreas = new Set(areaComponents(requestAddress));
  return donorAreas.some((area) => requestAreas.has(area));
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
    cityArea: publicCityArea(request.hospitalAddress || request.location),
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

async function rateLimit(db, key, maximum, windowMs = 3_600_000) {
  await db.runTransaction(async (tx) => {
    const ref = db.doc(`rate_limits/${key}`);
    const data = (await tx.get(ref)).data();
    const timestamps = (data?.timestamps || []).filter((value) => value > Date.now() - windowMs);
    if (timestamps.length >= maximum) fail('resource-exhausted', 'Too many attempts. Please try again later.');
    tx.set(ref, { timestamps: [...timestamps, Date.now()] });
  });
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
    && !conversation.blocks?.[senderId]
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

async function getChatDetails(db, identity, data) {
  const { user, conversation, otherId, request } = await chatContext(
    db,
    identity,
    data,
  );
  const donorId = conversation.participantIds.find((id) => id !== request?.requesterId);
  const assignment = assignments(request)[donorId];
  if (!request || !actionable(request) && !['accepted', 'agreed', 'awaiting_confirmation', 'completed']
      .includes(assignment?.status)
      || (user.uid !== request.requesterId && user.uid !== donorId)
      || !['accepted', 'agreed', 'awaiting_confirmation', 'completed'].includes(assignment?.status)) {
    fail('permission-denied', 'Only accepted request participants can view chat details.');
  }
  const donor = (await db.doc(`users/${donorId}`).get()).data() || {};
  return {
    donorFirstName: String(donor.name || 'Donor').trim().split(/\s+/)[0],
    donorBloodGroup: donor.bloodGroup || '',
    participantFirstName: String(user.name || 'Participant').trim().split(/\s+/)[0],
    participantBloodGroup: user.bloodGroup || '',
  };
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
        console.info('[notifications] document created', {
          category: payload.type || 'general',
        });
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
    const tokenDevices = new Map();
    for (const device of refs) {
      const token = device.data()?.fcmToken;
      if (typeof token !== 'string' || !token) continue;
      const tokenRefs = tokenDevices.get(token) || [];
      tokenRefs.push(device.ref);
      tokenDevices.set(token, tokenRefs);
    }
    let attempted = false;
    let sent = false;
    for (const [token, tokenRefs] of tokenDevices) {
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
        if (result?.invalidToken) {
          for (const tokenRef of tokenRefs) {
            const current = (await tokenRef.get()).data();
            if (current?.fcmToken === token) await tokenRef.delete();
          }
          break;
        }
        if (attempt < 2) await new Promise((resolve) => setTimeout(resolve, 500 * (2 ** attempt)));
        else if (sendError) {
          console.warn('[fcm] delivery failed after retries', {
            errorType: sendError.name || 'Error',
          });
        }
        else if (!result?.delivered) console.warn('FCM delivery failed after retries with HTTP status:', result?.status);
      }
    }
    const reason = sent ? 'sent' : attempted ? 'max-retries-exceeded' : 'no-token';
    await ref.update({ pushStatus: sent ? 'sent' : attempted ? 'failed' : 'no_token' });
    console.info('[fcm] notification delivery completed', {
      category: payload.type || 'general',
      sent,
      reason,
    });
    return { notificationId: id, sent, reason };
  } catch (error) {
    await ref.update({ pushStatus: 'failed' });
    throw error;
  }
}

async function notifyChatMessage(db, env, identity, data) {
  const senderId = actorId(identity);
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
    if ((conversation.blockedUserIds || []).includes(senderId)) return null;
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
    tx.update(conversationRef, { [`unread.${recipient}`]: FieldValue.increment(1) });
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

async function sendChatMessage(db, env, identity, data) {
  const { user, conversationId, ref, otherId } = await chatContext(
    db,
    identity,
    data,
  );
  const messageId = validateId(data?.messageId, 'message ID');
  const body = typeof data?.body === 'string' ? data.body.trim() : '';
  if (!body || body.length > 2000) {
    fail('invalid-argument', 'Message must contain 1–2000 characters.');
  }
  const messageRef = ref.collection('messages').doc(messageId);
  const notificationKey = `chat_${conversationId}_${messageId}`;
  await rateLimit(db, `chat_messages_${user.uid}`, 30, 60_000);
  const created = await db.runTransaction(async (tx) => {
    const conversationSnapshot = await tx.get(ref);
    const conversation = conversationSnapshot.data();
    if (!conversation?.requestId) {
      fail('permission-denied', 'Conversation is unavailable.');
    }
    const [requestSnapshot, senderSnapshot, recipientSnapshot, existing] =
      await Promise.all([
        tx.get(db.doc(`blood_requests/${conversation.requestId}`)),
        tx.get(db.doc(`users/${user.uid}`)),
        tx.get(db.doc(`users/${otherId}`)),
        tx.get(messageRef),
      ]);
    const request = requestSnapshot.data();
    if (!isActive(senderSnapshot.data()) || !isActive(recipientSnapshot.data())
        || !liveChat(conversation, request, user.uid)) {
      fail('permission-denied', 'Conversation is read-only.');
    }
    if (existing.exists) {
      const current = existing.data();
      if (current.senderId !== user.uid || current.body !== body) {
        fail('already-exists', 'Message identifier is already in use.');
      }
      return false;
    }
    tx.create(messageRef, {
      senderId: user.uid,
      body,
      createdAt: now(),
      source: 'cloudflare',
    });
    tx.update(ref, { [`unread.${otherId}`]: FieldValue.increment(1) });
    await notify(db, env, otherId, {
      type: 'chat_message',
      relatedId: conversationId,
      title: 'New message',
      body: 'Open the app to view your message.',
    }, { id: notificationKey, transaction: tx });
    return true;
  });
  const delivery = await notify(db, env, otherId, {
    type: 'chat_message',
    relatedId: conversationId,
    title: 'New message',
    body: 'Open the app to view your message.',
  }, { id: notificationKey, record: false });
  if (delivery.sent) await messageRef.update({ deliveredAt: now() });
  return { messageId, sent: true, alreadySent: !created };
}

async function blockUser(db, identity, data) {
  const { user, ref, otherId } = await chatContext(db, identity, data);
  await ref.update({
    [`blocks.${user.uid}`]: { blockedUserId: otherId, blockedAt: now() },
    blockedUserIds: FieldValue.arrayUnion(otherId),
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
  const messages = await ref.collection('messages')
    .orderBy('createdAt', 'desc')
    .limit(100)
    .get();
  await Promise.all(messages.docs
    .filter((message) => message.data().senderId !== user.uid && !message.data().readAt)
    .map((message) => message.ref.update({ readAt: now() })));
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
  await rateLimit(db, `phone_shares_${user.uid}`, 5);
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
    if (!contact?.phoneNumber || identity.phoneNumber !== contact.phoneNumber) {
      fail('failed-precondition', 'No verified phone number is available.');
    }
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
    const status = isExpired(request) ? 'expired' : 'cancelled';
    const commitments = assignments(request);
    for (const donor of donors) {
      commitments[donor.id] = { ...commitments[donor.id], status: 'released' };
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
          && isEligible(donor) && donor.isEligible !== false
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

export async function matchingCityOnlyDonors(db, requestData) {
  const requestAreas = new Set(areaComponents(
    requestData.hospitalAddress || requestData.location,
  ));
  if (!requestAreas.size) return [];

  const query = db.collection('users')
    .where('isDonor', '==', true)
    .where('isAvailable', '==', true)
    .where('status', '==', 'approved')
    .where('locationSharingEnabled', '==', false)
    .orderBy('__name__')
    .limit(200);
  const matches = [];
  let cursor = null;
  for (let pageNumber = 0; pageNumber < CITY_ONLY_DONOR_SCAN_LIMIT / 200; pageNumber++) {
    const page = await (cursor ? query.startAfter(cursor) : query).get();
    for (const doc of page.docs) {
      cursor = doc.id;
      const donor = doc.data();
      let staleActiveRequest = false;
      if (donor.activeRequestId) {
        const activeRequest = (await db.doc(`blood_requests/${donor.activeRequestId}`).get()).data();
        staleActiveRequest = !activeRequest
          || !OPEN_STATUSES.includes(activeRequest.status)
          || isExpired(activeRequest);
        if (staleActiveRequest) {
          await doc.ref.update({ activeRequestId: FieldValue.delete() });
        }
      }
      const donorAreas = areaComponents(donor.location);
      if (donorAreas.some((area) => requestAreas.has(area))
          && isCompatible(donor.bloodGroup, requestData.bloodGroup)
          && isEligible(donor) && donor.isEligible !== false
          && (!donor.activeRequestId || staleActiveRequest)) {
        matches.push(doc.id);
      }
    }
    if (page.size < 200) break;
  }
  return matches;
}

async function requestDonorCandidates(
  db,
  requestData,
  scope,
  radius,
  notificationCategory = 'blood_request',
) {
  const query = db.collection('users')
    .where('isDonor', '==', true)
    .where('isAvailable', '==', true)
    .where('status', '==', 'approved')
    .orderBy('__name__')
    .limit(200);
  const includeUnsharedSameCity = db.env?.INCLUDE_SAME_CITY_DONORS_WITHOUT_LOCATION === 'true';
  const targetCity = cityArea(requestData.hospitalAddress || requestData.location);
  const matches = [];
  let cursor = null;
  let scanned = 0;
  for (let pageNumber = 0; pageNumber < 5; pageNumber++) {
    const page = await (cursor ? query.startAfter(cursor) : query).get();
    for (const doc of page.docs) {
      cursor = doc.id;
      scanned++;
      const donor = doc.data();
      if (doc.id === requestData.requesterId
          || donor.notificationsEnabled === false
          || donor.notificationPrefs?.[notificationCategory] === false
          || !isCompatible(donor.bloodGroup, requestData.bloodGroup)
          || !isEligible(donor)
          || donor.isEligible === false
          || donor.activeRequestId) continue;

      const locationShared = donor.locationSharingEnabled === true
        && inPakistan(donor.latitude, donor.longitude);
      const distance = locationShared && inPakistan(requestData.latitude, requestData.longitude)
        ? distanceKm(
          requestData.latitude,
          requestData.longitude,
          donor.latitude,
          donor.longitude,
        )
        : null;
      const donorCity = cityArea(donor.city || donor.location);
      const sameCity = targetCity.length > 0 && donorCity === targetCity;
      const scopeMatch = scope === 'nationwide'
        || (scope === 'city' && sameCity
          && (locationShared || includeUnsharedSameCity))
        || (scope === 'radius' && (
          (locationShared && distance <= radius)
          || (!locationShared && includeUnsharedSameCity && sameCity)
        ));
      if (!scopeMatch) continue;
      matches.push({
        uid: doc.id,
        distanceKm: distance,
        location: locationShared
          ? {
            latitude: Math.round(donor.latitude * 100) / 100,
            longitude: Math.round(donor.longitude * 100) / 100,
          }
          : null,
      });
    }
    if (page.size < 200) break;
  }
  matches.sort((left, right) => {
    if (left.distanceKm == null) return right.distanceKm == null ? 0 : 1;
    if (right.distanceKm == null) return -1;
    return left.distanceKm - right.distanceKm;
  });
  return { matches, scanned };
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
  const scope = requestNotifyScope(env);
  const requested = data.userIds;
  if (requested != null && (!Array.isArray(requested) || requested.length > 1000
      || requested.some((id) => typeof id !== 'string'))) {
    fail('invalid-argument', 'Select at most 1000 donors per notification request.');
  }
  await rateLimit(db, `notify_${uid}`, 20);
  const { matches, scanned } = await requestDonorCandidates(db, request, scope, radius);
  const priorStatuses = Array.isArray(request.notifiedDonorStatuses)
    ? request.notifiedDonorStatuses
    : [];
  const previouslyNotified = new Set([
    ...(request.notifiedDonors || []),
    ...priorStatuses
      .filter((entry) => entry.notifiedAt != null)
      .map((entry) => entry.donorId),
  ]);
  const eligibleByScope = matches
    .filter((entry) => !previouslyNotified.has(entry.uid))
    .filter((entry) => !Array.isArray(requested) || requested.includes(entry.uid));
  const batchSize = requestNotifyBatchSize(env);
  const maxDaily = maxRequestsPerDonorPerDay(env);
  const day = new Date().toISOString().slice(0, 10);
  const dailyStatusSnapshots = await db.getMany(
    eligibleByScope.map(({ uid: donorId }) =>
      `rate_limits/request_daily_${donorId}_${day}`),
  );
  const eligible = [];
  let skippedDailyLimitCount = 0;
  for (let index = 0; index < eligibleByScope.length; index++) {
    const count = Number(dailyStatusSnapshots[index].data()?.count) || 0;
    if (count >= maxDaily) {
      skippedDailyLimitCount++;
    } else {
      eligible.push(eligibleByScope[index]);
    }
  }
  const remainingSlots = Math.max(0, maxDonorsPerRequest(env) - previouslyNotified.size);
  const selected = eligible.slice(0, remainingSlots);
  const queued = [];
  const hospitalArea = cityArea(request.hospitalAddress || request.location);

  for (let offset = 0; offset < selected.length; offset += batchSize) {
    if (previouslyNotified.size + queued.length >= maxDonorsPerRequest(env)) break;
    const batch = selected.slice(offset, offset + batchSize);
    const notificationRefs = batch.map(({ uid: donorId }) =>
      db.doc(`notifications/request_${requestId}_${donorId}`));
    const dailyRefs = batch.map(({ uid: donorId }) =>
      db.doc(`rate_limits/request_daily_${donorId}_${day}`));
    const inviteRefs = batch.map(({ uid: donorId }) =>
      db.doc(`blood_requests/${requestId}/invites/${donorId}`));
    const committed = await db.runTransaction(async (tx) => {
      const snapshots = await tx.getMany([
        ref,
        ...notificationRefs,
        ...dailyRefs,
        ...inviteRefs,
      ]);
      const requestInTransaction = snapshots[0].data();
      if (!requestInTransaction || !actionable(requestInTransaction)
          || requestInTransaction.requesterId !== uid) {
        fail('failed-precondition', 'This request is no longer open.');
      }
      const notificationSnapshots = snapshots.slice(1, batch.length + 1);
      const dailySnapshots = snapshots.slice(batch.length + 1);
      const inviteSnapshots = snapshots.slice(batch.length * 2 + 1);
      const statuses = Array.isArray(requestInTransaction.notifiedDonorStatuses)
        ? [...requestInTransaction.notifiedDonorStatuses]
        : [];
      const notified = new Set([
        ...(requestInTransaction.notifiedDonors || []),
        ...statuses
          .filter((entry) => entry.notifiedAt != null)
          .map((entry) => entry.donorId),
      ]);
      for (const donorId of notified) {
        if (!statuses.some((entry) => entry.donorId === donorId)) {
          statuses.push({
            donorId,
            status: 'notified',
            notifiedAt: requestInTransaction.updatedAt
              || requestInTransaction.createdAt
              || now(),
          });
        }
      }
      const additions = [];
      let skipped = 0;
      for (let index = 0; index < batch.length; index++) {
        const candidate = batch[index];
        if (notified.size >= maxDonorsPerRequest(env)) break;
        const prior = statuses.find((entry) => entry.donorId === candidate.uid);
        if (prior || notified.has(candidate.uid)) continue;
        const statusTime = now();
        const existingInvite = inviteSnapshots[index].data() || {};
        if (['confirmed', 'declined'].includes(existingInvite.status)) {
          statuses.push({
            donorId: candidate.uid,
            status: existingInvite.status === 'confirmed' ? 'accepted' : 'declined',
            notifiedAt: existingInvite.notifiedAt || existingInvite.updatedAt || statusTime,
            ...(existingInvite.status === 'confirmed'
              ? { acceptedAt: existingInvite.acceptedAt || existingInvite.updatedAt || statusTime }
              : { declinedAt: existingInvite.declinedAt || existingInvite.updatedAt || statusTime }),
          });
          notified.add(candidate.uid);
          additions.push(candidate.uid);
          continue;
        }
        if (notificationSnapshots[index].exists) {
          tx.set(inviteRefs[index], {
            donorId: candidate.uid,
            requesterId: uid,
            status: 'invited',
            notifiedAt: statusTime,
            updatedAt: statusTime,
          }, { merge: true });
          statuses.push({
            donorId: candidate.uid,
            status: 'notified',
            notifiedAt: statusTime,
          });
          notified.add(candidate.uid);
          additions.push(candidate.uid);
          continue;
        }
        const daily = dailySnapshots[index].data() || {};
        const count = Number(daily.count) || 0;
        if (count >= maxDaily) {
          skipped++;
          continue;
        }
        tx.create(notificationRefs[index], {
          userId: candidate.uid,
          relatedId: requestId,
          type: 'blood_request',
          title: `${request.bloodGroup} blood donation request`,
          body: `${request.quantity} unit(s) needed at ${request.hospitalName}${hospitalArea ? `, ${hospitalArea}` : ''}.`,
          isRead: false,
          createdAt: statusTime,
        });
        tx.set(dailyRefs[index], {
          count: count + 1,
          day,
          updatedAt: statusTime,
        });
        tx.set(inviteRefs[index], {
          donorId: candidate.uid,
          requesterId: uid,
          status: 'invited',
          notifiedAt: statusTime,
          updatedAt: statusTime,
        }, { merge: true });
        statuses.push({
          donorId: candidate.uid,
          status: 'notified',
          notifiedAt: statusTime,
        });
        notified.add(candidate.uid);
        additions.push(candidate.uid);
      }
      if (additions.length) {
        tx.update(ref, {
          notifiedDonors: [...notified],
          notifiedDonorStatuses: statuses,
          updatedAt: now(),
        });
      }
      return { queued: additions, skipped };
    });
    queued.push(...committed.queued);
    skippedDailyLimitCount += committed.skipped;
  }
  const totalNotifiedCount = new Set([
    ...(request.notifiedDonors || []),
    ...priorStatuses
      .filter((entry) => entry.notifiedAt != null)
      .map((entry) => entry.donorId),
    ...queued,
  ]).size;
  const remaining = Math.max(
    0,
    Math.min(
      matches.filter((entry) => !previouslyNotified.has(entry.uid)).length
        - queued.length,
      maxDonorsPerRequest(env) - totalNotifiedCount,
    ),
  );
  console.info('[request-notifications] dispatch completed', {
    scope,
    scannedDonorCount: scanned,
    candidateCount: matches.length,
    queuedCount: queued.length,
    skippedDailyLimitCount,
    batchCount: Math.ceil(selected.length / batchSize),
  });
  return {
    count: queued.length,
    totalNotifiedCount,
    remaining,
    skippedDailyLimitCount,
    scope,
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
    notifiedDonorStatuses: [],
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
    return {
      id: requestId,
      notificationStatus: notificationStatus.status,
      notifiedCount: notificationStatus.notifiedCount,
      remaining: notificationStatus.remaining,
      radiusKm: notificationStatus.radiusKm,
    };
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
  console.info('[blood-request] creation completed', {
    workflow: 'createBloodRequest',
    notificationStatus,
  });
  return {
    id: requestId,
    notificationStatus: notificationStatus.status,
    notifiedCount: notificationStatus.notifiedCount,
    remaining: notificationStatus.remaining,
    radiusKm: notificationStatus.radiusKm,
  };
}

async function matchAndNotifySafely(db, env, identity, requestId, requestData) {
  try {
    const result = await matchAndNotify(db, env, identity, requestId, requestData);
    return {
      status: result.remaining > 0 ? 'pending' : 'complete',
      notifiedCount: result.totalNotifiedCount ?? result.count,
      remaining: result.remaining,
      radiusKm: result.radiusKm,
    };
  } catch (error) {
    console.error('Blood request was saved; donor notification dispatch is pending.', {
      code: typeof error?.code === 'string' ? error.code : 'internal',
    });
    return {
      status: 'pending',
      notifiedCount: 0,
      remaining: null,
      radiusKm: null,
    };
  }
}

async function matchAndNotify(db, env, identity, requestId, requestData) {
  const scope = requestNotifyScope(env);
  if (scope !== 'radius') {
    return notifyRequest(db, env, identity, {
      requestId,
      radiusKm: 50,
    });
  }
  let selectedRadius = 5;
  let recipients = [];
  for (const radius of [5, 10, 25, 50]) {
    selectedRadius = radius;
    recipients = (await matchingDonors(
      db, requestData.latitude, requestData.longitude, requestData.bloodGroup, radius,
    ))
      .matches.map((donor) => donor.uid).filter((donorId) => donorId !== identity.uid);
    if (env.INCLUDE_SAME_CITY_DONORS_WITHOUT_LOCATION === 'true') {
      recipients = [...new Set([
        ...recipients,
        ...(await matchingCityOnlyDonors(db, requestData))
          .filter((donorId) => donorId !== identity.uid),
      ])];
    }
    if (recipients.length) break;
  }
  if (recipients.length) {
    const result = await notifyRequest(db, env, identity, {
      requestId,
      radiusKm: selectedRadius,
      userIds: recipients,
    });
    return { ...result, radiusKm: selectedRadius };
  }
  return {
    count: 0,
    totalNotifiedCount: Array.isArray(requestData.notifiedDonors)
      ? requestData.notifiedDonors.length
      : 0,
    remaining: 0,
    radiusKm: selectedRadius,
  };
}

function updateDonorNotificationStatus(request, donorId, status, timestamp) {
  const statuses = Array.isArray(request.notifiedDonorStatuses)
    ? [...request.notifiedDonorStatuses]
    : [];
  const index = statuses.findIndex((entry) => entry.donorId === donorId);
  const previous = index >= 0 ? statuses[index] : { donorId };
  const updated = {
    ...previous,
    donorId,
    status,
    ...(status === 'notified'
      ? { notifiedAt: previous.notifiedAt || timestamp }
      : { [`${status}At`]: timestamp }),
  };
  if (index >= 0) statuses[index] = updated;
  else statuses.push(updated);
  return statuses;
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
    const acceptedAt = now();
    commitments[caller] = { status: 'accepted', name: donor.name || 'Donor', acceptedAt, units: 1 };
    tx.update(ref, {
      commitments,
      acceptedDonorIds: [...accepted, caller],
      participantIds: [...new Set([...participants(request), caller])],
      status: request.donatedUnits ? 'partially_fulfilled' : 'accepted',
      notifiedDonorStatuses: updateDonorNotificationStatus(
        request,
        caller,
        'accepted',
        acceptedAt,
      ),
      updatedAt: acceptedAt,
    });
    tx.set(db.doc(`conversations/${requestId}_${caller}`), {
      requestId,
      participantIds: [request.requesterId, caller],
      updatedAt: now(),
    }, { merge: true });
    tx.update(donorSnapshot.ref, { activeRequestId: requestId });
    tx.set(db.doc(`blood_requests/${requestId}/invites/${caller}`), {
      status: 'confirmed',
      acceptedAt,
      updatedAt: acceptedAt,
    }, { merge: true });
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
    const declinedAt = now();
    tx.update(db.doc(`users/${user.uid}`), { declinedRequestIds: declined });
    tx.update(ref, {
      notifiedDonorStatuses: updateDonorNotificationStatus(
        request,
        user.uid,
        'declined',
        declinedAt,
      ),
      updatedAt: declinedAt,
    });
    tx.set(db.doc(`blood_requests/${requestId}/invites/${user.uid}`), {
      status: 'declined',
      declinedAt,
      updatedAt: declinedAt,
    }, { merge: true });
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
  return db.runTransaction(async (tx) => {
    const [requestSnapshot, userSnapshot, donorSnapshot] = await Promise.all([
      tx.get(ref),
      tx.get(db.doc(`users/${caller}`)),
      tx.get(db.doc(`users/${donorId}`)),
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
      },
    } : {},
  } : null;
  return {
    ...(privateOwner
      ? serialize(request)
      : serialize(donorView) || requestSummary(request, requestId, user)),
    id: requestId,
    canViewPrivate: privateOwner,
  };
}

async function getRequestDonorStatuses(db, identity, data) {
  const user = await actor(db, identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const ref = db.doc(`blood_requests/${requestId}`);
  const snapshot = await ref.get();
  const request = snapshot.data();
  if (!request || (request.requesterId !== user.uid && user.role !== 'admin')) {
    fail('permission-denied', 'Only the request owner can view notified donor status.');
  }
  const timestamp = now();
  let statuses = Array.isArray(request.notifiedDonorStatuses)
    ? request.notifiedDonorStatuses
    : (request.notifiedDonors || []).map((donorId) => ({
      donorId,
      status: 'notified',
      notifiedAt: request.updatedAt || request.createdAt || timestamp,
    }));
  const notifiedIds = new Set(request.notifiedDonors || []);
  const statusByDonor = new Map(
    statuses
      .filter((entry) => entry.notifiedAt != null || notifiedIds.has(entry.donorId))
      .map((entry) => [entry.donorId, entry]),
  );
  for (const donorId of notifiedIds) {
    if (!statusByDonor.has(donorId)) {
      statusByDonor.set(donorId, {
        donorId,
        status: 'notified',
        notifiedAt: request.updatedAt || request.createdAt || timestamp,
      });
    }
  }
  statuses = [...statusByDonor.values()];
  const noResponseIds = statuses
    .filter((entry) => entry.status === 'notified'
      && millis(entry.notifiedAt) > 0
      && millis(entry.notifiedAt) <= Date.now() - 24 * 60 * 60 * 1000)
    .map((entry) => entry.donorId);
  if (noResponseIds.length) {
    const updated = statuses.map((entry) => noResponseIds.includes(entry.donorId)
      ? { ...entry, status: 'no-response', noResponseAt: timestamp }
      : entry);
    await ref.update({ notifiedDonorStatuses: updated, updatedAt: timestamp });
    statuses = updated;
  }
  const profileSnapshots = await db.getMany(
    statuses.map((entry) => `users/${validateId(entry.donorId, 'donor ID')}`),
  );
  const donors = statuses.map((entry, index) => {
    const donor = profileSnapshots[index].data() || {};
    const sharesLocation = donor.locationSharingEnabled === true
      && inPakistan(donor.latitude, donor.longitude);
    const distance = sharesLocation && inPakistan(request.latitude, request.longitude)
      ? distanceKm(
        request.latitude,
        request.longitude,
        donor.latitude,
        donor.longitude,
      )
      : null;
    return {
      id: entry.donorId,
      firstName: String(donor.name || 'Donor').trim().split(/\s+/)[0],
      bloodGroup: donor.bloodGroup || '',
      city: publicCityArea(donor.city || donor.location),
      status: entry.status,
      notifiedAt: millis(entry.notifiedAt) || null,
      acceptedAt: millis(entry.acceptedAt) || null,
      declinedAt: millis(entry.declinedAt) || null,
      noResponseAt: millis(entry.noResponseAt) || null,
      latitude: sharesLocation ? Math.round(donor.latitude * 100) / 100 : null,
      longitude: sharesLocation ? Math.round(donor.longitude * 100) / 100 : null,
      distanceKm: distance == null ? null : Math.round(distance * 10) / 10,
    };
  });
  return {
    requestId,
    donors,
    notifiedCount: donors.length,
    acceptedCount: donors.filter((entry) => entry.status === 'accepted').length,
    declinedCount: donors.filter((entry) => entry.status === 'declined').length,
    noResponseCount: donors.filter((entry) => entry.status === 'no-response').length,
    locationHiddenCount: donors.filter((entry) => entry.latitude == null).length,
  };
}

async function remindRequestDonor(db, env, identity, data) {
  const user = await actor(db, identity);
  const requestId = validateId(data?.requestId, 'request ID');
  const donorId = validateId(data?.donorId, 'donor ID');
  const ref = db.doc(`blood_requests/${requestId}`);
  const request = (await ref.get()).data();
  if (!request || request.requesterId !== user.uid || !actionable(request)) {
    fail('permission-denied', 'An active request belonging to you is required.');
  }
  const donorStatus = (request.notifiedDonorStatuses || [])
    .find((entry) => entry.donorId === donorId);
  if (!donorStatus || !['notified', 'no-response'].includes(donorStatus.status)) {
    fail('failed-precondition', 'Only a notified donor who has not responded can be reminded.');
  }
  const donor = (await db.doc(`users/${donorId}`).get()).data();
  if (!isActive(donor) || donor.notificationsEnabled === false
      || donor.notificationPrefs?.blood_request === false
      || donor.notificationPrefs?.request_reminder === false) {
    fail('failed-precondition', 'This donor cannot receive a reminder.');
  }
  await rateLimit(db, `request_reminder_${requestId}_${donorId}`, 1, 10 * 60_000);
  const result = await notify(db, env, donorId, {
    title: 'Blood request reminder / خون کی درخواست کی یاددہانی',
    body: `${request.bloodGroup} blood is needed at ${request.hospitalName}. Please open the app to respond.`,
    type: 'request_reminder',
    relatedId: requestId,
    data: { type: 'blood_request', relatedId: requestId, requestId },
  }, {
    id: `request_reminder_${requestId}_${donorId}_${Math.floor(Date.now() / 600_000)}`,
  });
  return { sent: result.sent === true, reason: result.reason };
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
  validateCoordinates(data || {});
  const radius = radiusKm(data?.radiusKm);
  const resultLimit = Math.min(100, Number(data?.limit) || 100);
  const page = await matchingDonors(
    db, data.latitude, data.longitude, data.bloodGroup || null, radius, resultLimit, data.cursor,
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
  console.info('[donor-search] query completed', {
    resultCount: donors.length,
    scannedPages: page.scannedPages,
  });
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
    tx.create(db.doc(`audit_logs/sos_created_${sosId}`), {
      action: 'sos_created',
      relatedId: sosId,
      actorId: user.uid,
      createdAt: now(),
    });
    return { id: sosId, requestId: requestRef.id, created: true };
  });
  const dispatch = result.created
    ? await notifyNearbyDonorsOnSOS(db, env, sosId)
    : {};
  console.info('[sos] creation completed', { workflow: 'createSosAlert' });
  return { id: result.id, requestId: result.requestId, ...dispatch };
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
  const searchSteps = [];
  for (const radius of SOS_RADIUS_STEPS_KM) {
    donorIds = (await matchingDonors(
      db,
      sos.latitude,
      sos.longitude,
      sos.bloodGroup,
      radius,
    )).matches
      .filter(({ uid, data }) => uid !== sos.receiverId
        && notificationAllowed(data, 'sosAlerts'))
      .map(({ uid }) => uid);
    searchSteps.push({ radiusKm: radius, donorCount: donorIds.length });
    if (donorIds.length) {
      radiusKm = radius;
      break;
    }
  }
  if (!donorIds.length) {
    const nationwide = await requestDonorCandidates(db, {
      ...sos,
      requesterId: sos.receiverId,
      hospitalAddress: sos.hospitalAddress || sos.location || '',
    }, 'nationwide', 50, 'sosAlerts');
    donorIds = nationwide.matches.map(({ uid }) => uid).slice(0, maxDonorsPerRequest(env));
    searchSteps.push({ scope: 'nationwide', donorCount: donorIds.length });
  } else {
    donorIds = donorIds.slice(0, maxDonorsPerRequest(env));
  }
  const requestRef = sos.requestId ? db.doc(`blood_requests/${sos.requestId}`) : null;
  const canNotify = await db.runTransaction(async (tx) => {
    const current = (await tx.get(sosRef)).data();
    const rootSnapshot = current?.requestId
      ? await tx.get(db.doc(`blood_requests/${current.requestId}`))
      : null;
    const root = rootSnapshot?.data();
    if (!current || current.isResolved || current.reviewStatus === 'rejected'
        || (current.requestId && !actionable(root))) return false;
    tx.update(sosRef, {
    notifiedDonors: donorIds,
    radiusKm,
    searchSteps,
    voiceCallCount: 0,
    status: 'processed',
    processedAt: now(),
    });
    if (requestRef && rootSnapshot?.exists) {
      const statuses = Array.isArray(root.notifiedDonorStatuses)
        ? [...root.notifiedDonorStatuses]
        : [];
      const statusMap = new Map(statuses.map((entry) => [entry.donorId, entry]));
      for (const donorId of donorIds) {
        if (!statusMap.has(donorId)) {
          statusMap.set(donorId, {
            donorId,
            status: 'notified',
            notifiedAt: now(),
          });
        }
      }
      tx.update(requestRef, {
        notifiedDonors: [...new Set([...(root.notifiedDonors || []), ...donorIds])],
        notifiedDonorStatuses: [...statusMap.values()],
        updatedAt: now(),
      });
    }
    return true;
  });
  if (!canNotify) return { notified: 0 };

  const results = [];
  for (let offset = 0; offset < donorIds.length; offset += requestNotifyBatchSize(env)) {
    const batch = donorIds.slice(offset, offset + requestNotifyBatchSize(env));
    results.push(...await Promise.all(batch.map(async (donorId) => {
      try {
        const result = await notify(db, env, donorId, {
          title: 'Urgent blood request / خون کی فوری درخواست',
          body: `${sos.bloodGroup} blood is needed nearby. Open the app to respond.`,
          type: 'sosAlerts',
          relatedId: sosId,
          data: { type: 'sosAlerts', relatedId: sosId },
        }, { id: `sos_${sosId}_${donorId}` });
        await db.doc(`audit_logs/sos_notified_${sosId}_${donorId}`).set({
          action: 'sos_donor_notified',
          relatedId: sosId,
          actorId: 'system',
          targetId: donorId,
          pushSent: result.sent === true,
          createdAt: now(),
        });
        return result;
      } catch (error) {
        console.error('[sos] push dispatch failed', { errorType: error.name || 'Error' });
        return { sent: false, reason: 'dispatch-error' };
      }
    })));
  }
  let calledCount = 0;
  if (env.SOS_VOICE_CALLS_ENABLED === 'true') {
    const calls = [];
    for (let offset = 0; offset < donorIds.length; offset += requestNotifyBatchSize(env)) {
      const batch = donorIds.slice(offset, offset + requestNotifyBatchSize(env));
      calls.push(...await Promise.all(batch.map(async (donorId) => {
      const index = donorIds.indexOf(donorId);
    try {
      const initiated = await startSosVoiceCallForDonor(db, env, sosId, donorId);
      if (results[index].reason === 'no-token') {
        try {
          await sendSosSmsFallback(db, env, sosId, donorId, 'no-push-token');
        } catch (error) {
          console.error('[sos] no-token SMS fallback failed', {
            errorType: error.name || 'Error',
          });
        }
      }
      return initiated;
    } catch (error) {
      console.error('[sos] voice call dispatch failed', { errorType: error.name || 'Error' });
      try {
        await sendSosSmsFallback(db, env, sosId, donorId, 'call-failed');
      } catch (fallbackError) {
        console.error('[sos] call-failure SMS fallback failed', {
          errorType: fallbackError.name || 'Error',
        });
      }
      return false;
    }
    })));
    }
    calledCount = calls.filter(Boolean).length;
  }
  const pushSentCount = results.filter((result) => result.sent).length;
  await sosRef.update({
    pushSentCount,
    callStartedCount: calledCount,
    dispatchCompletedAt: now(),
  });
  console.info('[sos-notifications] dispatch completed', {
    donorCount: donorIds.length,
    pushSentCount,
    voiceCallCount: calledCount,
  });
  return {
    notified: donorIds.length,
    radiusKm,
    searchSteps,
    pushSentCount,
    calledCount,
  };
}

async function startSosVoiceCallForDonor(db, env, sosId, donorId) {
  const sosRef = db.doc(`sosRequests/${sosId}`);
  const donorRef = db.doc(`users/${donorId}`);
  const contactRef = donorRef.collection('private').doc('contact');
  const cooldownRef = db.doc(`sos_call_cooldowns/${donorId}`);
  const callRef = sosRef.collection('calls').doc(donorId);
  const reservation = await db.runTransaction(async (tx) => {
    const [sosSnapshot, donorSnapshot, contactSnapshot, cooldownSnapshot, callSnapshot] =
    await Promise.all([
      tx.get(sosRef),
      tx.get(donorRef),
      tx.get(contactRef),
      tx.get(cooldownRef),
      tx.get(callRef),
    ]);
    const sos = sosSnapshot.data();
    const donor = donorSnapshot.data();
    const phoneNumber = contactSnapshot.data()?.phoneNumber;
    if (!sos || sos.isResolved || !sos.notifiedDonors?.includes(donorId)
      || donor?.allowEmergencyPhoneCalls !== true
      || donor?.phoneVerified !== true
      || typeof phoneNumber !== 'string' || !/^\+[1-9]\d{7,14}$/.test(phoneNumber)) {
    return null;
    }
    if (callSnapshot.exists) return null;
    const lastCallAt = millis(cooldownSnapshot.data()?.lastCallAt);
    const cooldownMs = sosCallCooldownMs(env);
    const maxCalls = sosMaxCallsPerAlert(env);
    if ((cooldownMs > 0 && lastCallAt > Date.now() - cooldownMs)
      || (sos.voiceCallCount || 0) >= maxCalls) {
    return null;
    }
    tx.create(callRef, {
    donorId,
    status: 'queued',
    createdAt: now(),
    smsFallbackStatus: 'not-needed',
    });
    tx.set(cooldownRef, { lastCallAt: now(), sosId });
    tx.update(sosRef, { voiceCallCount: FieldValue.increment(1) });
    tx.create(db.doc(`audit_logs/sos_voice_${sosId}_${donorId}`), {
    action: 'sos_voice_call_queued',
    relatedId: sosId,
    actorId: 'system',
    targetId: donorId,
    createdAt: now(),
    });
    return { phoneNumber };
  });
  if (!reservation) return false;

  try {
    const result = await startSosVoiceCall(env, {
    sosId,
    donorId,
    phoneNumber: reservation.phoneNumber,
    });
    await callRef.update({
    status: 'initiated',
    callSid: result.sid || null,
    updatedAt: now(),
    });
    return true;
  } catch (error) {
    await callRef.update({ status: 'failed', updatedAt: now() });
    throw error;
  }
}

async function sendSosSmsFallback(db, env, sosId, donorId, reason) {
  const sosRef = db.doc(`sosRequests/${sosId}`);
  const donorRef = db.doc(`users/${donorId}`);
  const contactRef = donorRef.collection('private').doc('contact');
  const callRef = sosRef.collection('calls').doc(donorId);
  const reservation = await db.runTransaction(async (tx) => {
    const [sosSnapshot, donorSnapshot, contactSnapshot, callSnapshot] = await Promise.all([
    tx.get(sosRef),
    tx.get(donorRef),
    tx.get(contactRef),
    tx.get(callRef),
    ]);
    const sos = sosSnapshot.data();
    const donor = donorSnapshot.data();
    const phoneNumber = contactSnapshot.data()?.phoneNumber;
    const call = callSnapshot.data();
    if (!sos || sos.isResolved || !sos.notifiedDonors?.includes(donorId)
      || donor?.allowEmergencyPhoneCalls !== true
      || donor?.phoneVerified !== true
      || typeof phoneNumber !== 'string' || !/^\+[1-9]\d{7,14}$/.test(phoneNumber)
      || ['accepted', 'declined'].includes(call?.status)
      || ['sending', 'sent'].includes(call?.smsFallbackStatus)) {
    return null;
    }
    if (callSnapshot.exists) {
    tx.update(callRef, { smsFallbackStatus: 'sending', smsFallbackReason: reason });
    } else {
    tx.create(callRef, {
      donorId,
      status: 'not-called',
      createdAt: now(),
      smsFallbackStatus: 'sending',
      smsFallbackReason: reason,
    });
    }
    return { phoneNumber, bloodGroup: sos.bloodGroup };
  });
  if (!reservation) return false;

  try {
    await sendSosSms(env, reservation);
    await callRef.update({ smsFallbackStatus: 'sent', smsSentAt: now() });
    await db.doc(`audit_logs/sos_sms_${sosId}_${donorId}`).set({
    action: 'sos_sms_fallback_sent',
    relatedId: sosId,
    actorId: 'system',
    targetId: donorId,
    createdAt: now(),
    });
    return true;
  } catch (error) {
    await callRef.update({ smsFallbackStatus: 'failed', updatedAt: now() });
    console.error('[sos] SMS fallback failed', { errorType: error.name || 'Error' });
    return false;
  }
}

async function getSos(db, identity, data) {
  const user = await actor(db, identity);
  const sosId = validateId(data?.sosId, 'SOS ID');
  const sosRef = db.doc(`sosRequests/${sosId}`);
  const snapshot = await sosRef.get();
  const sos = snapshot.data();
  if (!sos) fail('not-found', 'SOS no longer exists.');
  const linked = sos.requestId
    ? (await db.doc(`blood_requests/${sos.requestId}`).get()).data()
    : null;
  const participant = linked && participants(linked).includes(user.uid);
  const owner = sos.receiverId === user.uid || user.role === 'admin';
  const alerted = Array.isArray(sos.notifiedDonors) && sos.notifiedDonors.includes(user.uid);
  if (!owner && !participant && !alerted) {
    fail('permission-denied', 'SOS unavailable.');
  }
  const callSnapshot = await sosRef.collection('calls').get();
  const acceptedDonorIds = linked
    ? Object.entries(assignments(linked))
    .filter(([, assignment]) => ['accepted', 'agreed', 'awaiting_confirmation', 'completed']
      .includes(assignment.status))
    .map(([uid]) => uid)
    : [];
  const acceptedByMe = acceptedDonorIds.includes(user.uid);
  const result = {
    id: sosId,
    requestId: sos.requestId,
    bloodGroup: sos.bloodGroup,
    urgency: sos.urgency,
    status: sos.status,
    isResolved: sos.isResolved,
    radiusKm: sos.radiusKm || null,
    searchSteps: sos.searchSteps || [],
    notifiedCount: (sos.notifiedDonors || []).length,
    pushSentCount: sos.pushSentCount || 0,
    calledCount: callSnapshot.docs.filter((doc) => doc.data().status !== 'not-called').length,
    acceptedCount: acceptedDonorIds.length,
    canRespond: !owner && alerted && !sos.isResolved,
    acceptedByMe,
    declinedByMe: Array.isArray(sos.declinedDonors) && sos.declinedDonors.includes(user.uid),
    hospitalName: linked?.hospitalName || '',
    hospitalAddress: linked?.hospitalAddress || linked?.location || '',
    quantity: linked?.quantity || 1,
    createdAt: linked?.createdAt || sos.triggerTime,
    requiredBy: linked?.requiredBy || sos.requiredBy,
  };
  if (owner) {
    result.acceptedDonors = await Promise.all(acceptedDonorIds.map(async (donorId) => {
    const donorRef = db.doc(`users/${donorId}`);
    const [profile, contact] = await Promise.all([
      donorRef.get(),
      donorRef.collection('private').doc('contact').get(),
    ]);
    const donor = profile.data() || {};
    return {
      firstName: String(donor.name || 'Donor').trim().split(/\s+/)[0],
      bloodGroup: donor.bloodGroup || '',
      phoneNumber: sos.receiverId === user.uid ? contact.data()?.phoneNumber || null : null,
    };
    }));
  }
  return result;
}

async function acceptSosAlert(db, identity, data) {
  const donorId = actorId(identity);
  const sosId = validateId(data?.sosId, 'SOS ID');
  const sos = (await db.doc(`sosRequests/${sosId}`).get()).data();
  if (!sos || sos.isResolved || !sos.notifiedDonors?.includes(donorId) || !sos.requestId) {
    fail('permission-denied', 'This SOS alert is no longer available.');
  }
  await acceptDonation(db, identity, { requestId: sos.requestId });
  await db.runTransaction(async (tx) => {
    const ref = db.doc(`sosRequests/${sosId}`);
    const current = (await tx.get(ref)).data();
    if (!current || current.isResolved || !current.notifiedDonors?.includes(donorId)) {
      fail('failed-precondition', 'This SOS has already closed.');
    }
    tx.update(ref, {
      acceptedDonorIds: FieldValue.arrayUnion(donorId),
      status: 'accepted',
      acceptedAt: now(),
    });
    tx.set(db.doc(`audit_logs/sos_accepted_${sosId}_${donorId}`), {
      action: 'sos_accepted',
      relatedId: sosId,
      actorId: donorId,
      createdAt: now(),
    });
  });
  return { accepted: true };
}

async function declineSosAlert(db, identity, data) {
  const donorId = actorId(identity);
  const sosId = validateId(data?.sosId, 'SOS ID');
  const ref = db.doc(`sosRequests/${sosId}`);
  await db.runTransaction(async (tx) => {
    const sos = (await tx.get(ref)).data();
    const requestRef = sos?.requestId
      ? db.doc(`blood_requests/${sos.requestId}`)
      : null;
    const request = requestRef ? (await tx.get(requestRef)).data() : null;
    if (!sos || sos.isResolved || !sos.notifiedDonors?.includes(donorId)) {
      fail('permission-denied', 'This SOS alert is no longer available.');
    }
    if (sos.acceptedDonorIds?.includes(donorId)) {
      fail('failed-precondition', 'You have already accepted this SOS.');
    }
    const declinedAt = now();
    tx.update(ref, { declinedDonors: FieldValue.arrayUnion(donorId) });
    if (request) {
      tx.update(requestRef, {
        notifiedDonorStatuses: updateDonorNotificationStatus(
          request,
          donorId,
          'declined',
          declinedAt,
        ),
        updatedAt: declinedAt,
      });
    }
    tx.set(db.doc(`audit_logs/sos_declined_${sosId}_${donorId}`), {
      action: 'sos_declined',
      relatedId: sosId,
      actorId: donorId,
      createdAt: now(),
    });
  });
  return { declined: true };
}

export async function handleSosTwilioCallback(db, env, pathname, parameters) {
  const sosId = validateId(parameters.get('sosId'), 'SOS ID');
  const donorId = validateId(parameters.get('donorId'), 'donor ID');
  const sosRef = db.doc(`sosRequests/${sosId}`);
  const callRef = sosRef.collection('calls').doc(donorId);
  const call = (await callRef.get()).data();
  if (!call) fail('not-found', 'SOS call no longer exists.');

  if (pathname === '/twilio/voice') {
    return { type: 'voice', sosId, donorId };
  }

  if (pathname === '/twilio/voice/response') {
    const digits = parameters.get('Digits');
    let accepted = false;
    if (digits === '1') {
      try {
        await acceptSosAlert(db, { uid: donorId }, { sosId });
        accepted = true;
      } catch (error) {
        console.warn('[sos] voice acceptance was rejected', {
          errorType: error.name || 'Error',
        });
        accepted = false;
      }
    }
    await callRef.update({
      status: accepted ? 'accepted' : 'declined',
      respondedAt: now(),
    });
    return { type: 'acknowledgement', accepted };
  }

  if (pathname === '/twilio/status') {
    const status = parameters.get('CallStatus');
    if (!['queued', 'initiated', 'ringing', 'in-progress', 'completed', 'busy', 'failed', 'no-answer', 'canceled'].includes(status)) {
      fail('invalid-argument', 'Invalid Twilio call status.');
    }
    const storedStatus = status === 'in-progress' ? 'answered' : status;
    const shouldFallback = await db.runTransaction(async (tx) => {
      const current = (await tx.get(callRef)).data();
      if (!current) fail('not-found', 'SOS call no longer exists.');
      const responded = ['accepted', 'declined'].includes(current.status);
      tx.update(callRef, {
        status: responded ? current.status : storedStatus,
        updatedAt: now(),
      });
      return !responded
        && ['busy', 'failed', 'no-answer', 'canceled'].includes(status);
    });
    if (shouldFallback) {
      await sendSosSmsFallback(db, env, sosId, donorId, `call-${status}`);
    }
    return { type: 'status' };
  }
  fail('not-found', 'Twilio route not found.');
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
  const result = await db.runTransaction(async (tx) => {
    const [requestSnapshot, donorSnapshot, userSnapshot, existing, legacy] = await Promise.all([
      tx.get(requestRef),
      tx.get(donorRef),
      tx.get(db.doc(`users/${caller}`)),
      tx.get(donationRef),
      tx.get(db.doc(`donations/${requestId}`)),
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

function validVoiceCallParticipantPair(request, participantIds) {
  if (!Array.isArray(participantIds) || participantIds.length !== 2
      || new Set(participantIds).size !== 2
      || !participantIds.includes(request.requesterId)) return false;
  const donorId = participantIds.find((id) => id !== request.requesterId);
  return ASSIGNMENT_STATUSES.includes(assignments(request)[donorId]?.status);
}

async function createVoiceCallSession(db, env, identity, data) {
  const user = await actor(db, identity);
  const uid = user.uid;
  const requestId = validateId(data?.requestId, 'request ID');
  const calleeId = validateId(data?.calleeId, 'call participant ID');
  if (calleeId === uid) fail('invalid-argument', 'A different call participant is required.');

  const requestRef = db.doc(`blood_requests/${requestId}`);
  const request = (await requestRef.get()).data();
  if (!request) fail('not-found', 'Request not found.');
  if (!actionable(request)) fail('failed-precondition', 'Request is closed.');

  let donorId;
  if (uid === request.requesterId && calleeId !== request.requesterId) {
    donorId = calleeId;
  } else if (calleeId === request.requesterId && uid !== request.requesterId) {
    donorId = uid;
  } else {
    fail('permission-denied', 'Calls must connect the requester and an accepted donor.');
  }
  if (!ASSIGNMENT_STATUSES.includes(assignments(request)[donorId]?.status)) {
    fail('permission-denied', 'Only an accepted donor can join this call.');
  }
  const callee = (await db.doc(`users/${calleeId}`).get()).data();
  if (!isActive(callee)) fail('permission-denied', 'Active account required.');

  const callRef = db.collection('callSessions').doc();
  const sessionId = callRef.id;
  const channel = `bc_${sessionId}`;
  const issued = await buildAgoraRtcToken(env, channel, uid);
  const timestamp = now();
  const expiresAt = FirestoreTimestamp.fromMillis(Date.now() + VOICE_CALL_TTL_MS);
  const notificationId = `call_${sessionId}`;
  const notification = {
    title: 'Incoming blood-request call',
    body: 'A participant is calling about your accepted blood request.',
    type: 'incoming_call',
    relatedId: sessionId,
    data: { requestId },
  };
  const activeCalls = db.collection('callSessions')
    .where('participantIds', 'array-contains', calleeId)
    .where('status', 'in', ['ringing', 'accepted'])
    .limit(10);

  await db.runTransaction(async (tx) => {
    const requestSnapshot = await tx.get(requestRef);
    const currentRequest = requestSnapshot.data();
    const [callerSnapshot, calleeSnapshot] = await tx.getMany([
      db.doc(`users/${uid}`),
      db.doc(`users/${calleeId}`),
    ]);
    const activeSnapshots = await tx.get(activeCalls);
    if (!actionable(currentRequest)
        || !validVoiceCallParticipantPair(currentRequest, [uid, calleeId])) {
      fail('failed-precondition', 'The accepted request participant status changed.');
    }
    if (!isActive(callerSnapshot.data()) || !isActive(calleeSnapshot.data())) {
      fail('permission-denied', 'Active account required.');
    }
    const busy = activeSnapshots.docs.some((document) =>
      millis(document.data().expiresAt) > Date.now());
    if (busy) fail('resource-exhausted', 'This participant is currently busy.');

    tx.create(callRef, {
      requestId,
      participantIds: [uid, calleeId],
      channel,
      status: 'ringing',
      createdBy: uid,
      createdAt: timestamp,
      updatedAt: timestamp,
      expiresAt,
    });
    tx.create(db.doc(`notifications/${notificationId}`), {
      ...notificationRecord(calleeId, notification),
      requestId,
    });
  });
  try {
    await notify(db, env, calleeId, notification, { id: notificationId });
  } catch (error) {
    console.warn('[voice-call] incoming notification delivery failed', {
      errorType: error.name || 'Error',
    });
  }
  console.info('[voice-call] session created', { workflow: 'createVoiceCallSession' });
  return {
    sessionId,
    appId: issued.appId,
    channel,
    token: issued.token,
    uid: issued.uid,
    status: 'ringing',
  };
}

async function getVoiceCallToken(db, env, identity, data) {
  const user = await actor(db, identity);
  const sessionId = validateId(data?.sessionId, 'call session ID');
  const session = (await db.doc(`callSessions/${sessionId}`).get()).data();
  if (!session || !session.participantIds?.includes(user.uid)) {
    fail('permission-denied', 'Call participants only.');
  }
  if (!['ringing', 'accepted'].includes(session.status)
      || millis(session.expiresAt) <= Date.now()) {
    fail('failed-precondition', 'Call session is no longer active.');
  }
  const request = (await db.doc(`blood_requests/${validateId(session.requestId, 'request ID')}`).get()).data();
  if (!actionable(request) || !validVoiceCallParticipantPair(request, session.participantIds)) {
    fail('failed-precondition', 'Only the requester and an accepted donor can call.');
  }
  const profiles = await db.getMany(session.participantIds.map((id) => `users/${id}`));
  if (profiles.some((profile) => !isActive(profile.data()))) {
    fail('permission-denied', 'Active account required.');
  }
  const issued = await buildAgoraRtcToken(env, session.channel, user.uid);
  return {
    sessionId,
    appId: issued.appId,
    channel: session.channel,
    token: issued.token,
    uid: issued.uid,
    status: session.status,
  };
}

async function updateVoiceCallSession(db, identity, data) {
  const user = await actor(db, identity);
  const sessionId = validateId(data?.sessionId, 'call session ID');
  const status = data?.status;
  if (!['accepted', 'rejected', 'ended', 'missed'].includes(status)) {
    fail('invalid-argument', 'Valid call session status required.');
  }
  const ref = db.doc(`callSessions/${sessionId}`);
  return db.runTransaction(async (tx) => {
    const sessionSnapshot = await tx.get(ref);
    const session = sessionSnapshot.data();
    if (!session || !session.participantIds?.includes(user.uid)) {
      fail('permission-denied', 'Call participants only.');
    }
    const [requestSnapshot, firstProfile, secondProfile] = await tx.getMany([
      db.doc(`blood_requests/${validateId(session.requestId, 'request ID')}`),
      db.doc(`users/${session.participantIds[0]}`),
      db.doc(`users/${session.participantIds[1]}`),
    ]);
    const request = requestSnapshot.data();
    if (firstProfile && !isActive(firstProfile.data())
        || secondProfile && !isActive(secondProfile.data())) {
      fail('permission-denied', 'Active account required.');
    }
    if (status === 'accepted') {
      if (session.createdBy === user.uid
          || millis(session.expiresAt) <= Date.now()
          || !actionable(request)
          || !validVoiceCallParticipantPair(request, session.participantIds)) {
        fail('failed-precondition', 'Call is no longer available.');
      }
    }
    if (status === 'rejected' && session.createdBy === user.uid) {
      fail('permission-denied', 'Only the called participant can reject.');
    }
    if (status === 'missed' && session.createdBy !== user.uid) {
      fail('permission-denied', 'Only the caller can mark a missed call.');
    }
    const transitions = {
      ringing: ['accepted', 'rejected', 'missed'],
      accepted: ['ended'],
      ended: [],
      rejected: [],
      missed: [],
    };
    if (!transitions[session.status]?.includes(status)) {
      fail('failed-precondition', 'Invalid call state transition.');
    }
    const timestamp = now();
    tx.update(ref, {
      status,
      updatedAt: timestamp,
      ...(status === 'accepted' ? { answeredBy: user.uid, answeredAt: timestamp } : {}),
      ...(status === 'ended' ? { endedBy: user.uid, endedAt: timestamp } : {}),
    });
    return { updated: true, status };
  });
}

async function syncVerifiedPhone(db, identity) {
  const user = await actor(db, identity);
  const phoneNumber = identity.phoneNumber;
  if (typeof phoneNumber !== 'string' || !/^\+[1-9]\d{7,14}$/.test(phoneNumber)) {
    fail('failed-precondition', 'Verify a phone number before enabling emergency calls.');
  }
  const contact = (await db.doc(`users/${user.uid}/private/contact`).get()).data();
  if (contact?.phoneNumber !== phoneNumber) {
    fail('failed-precondition', 'The saved contact does not match your verified phone.');
  }
  await db.doc(`users/${user.uid}`).update({ phoneVerified: true });
  return { verified: true };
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

export async function callWorkflow(name, identity, data, env) {
  const db = new FirestoreRestClient(env);
  db.operation = name;
  switch (name) {
    case 'createVoiceCallSession':
      return createVoiceCallSession(db, env, identity, data);
    case 'getVoiceCallToken':
      return getVoiceCallToken(db, env, identity, data);
    case 'updateVoiceCallSession':
      return updateVoiceCallSession(db, identity, data);
    case 'syncVerifiedPhone':
      return syncVerifiedPhone(db, identity);
    case 'sendChatMessage':
      return sendChatMessage(db, env, identity, data);
    case 'getChatDetails':
      return getChatDetails(db, identity, data);
    case 'notifyChatMessage':
      return notifyChatMessage(db, env, identity, data);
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
    case 'acceptSosAlert':
      return acceptSosAlert(db, identity, data);
    case 'declineSosAlert':
      return declineSosAlert(db, identity, data);
    case 'resolveSos':
      return resolveSos(db, identity, data);
    case 'confirmDonation':
      return confirmDonation(db, env, identity, data);
    case 'donationHistory':
      return donationHistory(db, identity, data);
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
    case 'getRequestDonorStatuses':
      return getRequestDonorStatuses(db, identity, data);
    case 'remindRequestDonor':
      return remindRequestDonor(db, env, identity, data);
    case 'discoverRequests':
      return discoverRequests(db, identity, data);
    case 'findDonors':
      return findDonors(db, identity, data);
    case 'notifyRequest':
      return notifyRequest(db, env, identity, data);
    default:
      fail('not-found', `Unsupported workflow: ${name}`);
  }
}

export async function expireOpenRequestsForWorker(env) {
  await expireOpenRequests(new FirestoreRestClient(env));
}
