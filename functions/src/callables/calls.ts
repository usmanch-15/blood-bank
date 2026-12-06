/**
 * In-app voice calls over Agora RTC (docs/DATA_CONTRACT.md "v4 — Voice calls").
 * callSessions/{id} are server-written only; participants read them.
 * Agora App ID + App Certificate are Secret Manager secrets (spec 7: secrets
 * stay on the server); the client only ever receives short-lived RTC tokens.
 */
import { randomUUID } from 'crypto';
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { defineSecret } from 'firebase-functions/params';
import { logger } from 'firebase-functions/v2';
import { DocumentData, Timestamp, Transaction } from 'firebase-admin/firestore';
import { RtcRole, RtcTokenBuilder } from 'agora-token';
import { col, db, messaging, REGION } from '../lib/admin';
import { notifyInTx } from '../lib/notify';
import { payload, reqEnum, reqId, requireActiveCaller } from '../lib/guard';
import {
  agoraConfig,
  agoraUidFor,
  CALL_ACTIONS,
  CallLike,
  callDurationSec,
  callPairCheck,
  channelFor,
  isBusySession,
  isParticipant,
  isRingExpired,
  LIVE_CALL_STATUSES,
  NotConfiguredError,
  nextCallState,
  RING_TIMEOUT_MS,
  TOKEN_TTL_SECONDS,
} from '../domain/calls';
import { conversationIdFor } from '../domain/chat';
import { isActiveCommitment, isOpenStatus } from '../domain/workflow';
import { chatCol } from '../triggers/chat';

export const AGORA_APP_ID = defineSecret('AGORA_APP_ID');
export const AGORA_APP_CERTIFICATE = defineSecret('AGORA_APP_CERTIFICATE');

const opts = { region: REGION, secrets: [AGORA_APP_ID, AGORA_APP_CERTIFICATE] };

export const callCol = {
  sessions: () => db.collection('callSessions'),
  session: (id: string) => db.collection('callSessions').doc(id),
};

const ms = (v: unknown): number | null => (v instanceof Timestamp ? v.toMillis() : null);

export function toCallLike(d: DocumentData): CallLike {
  return {
    status: d.status,
    callerId: d.callerId,
    calleeId: d.calleeId,
    createdAtMs: ms(d.createdAt),
    expiresAtMs: ms(d.expiresAt),
    acceptedAtMs: ms(d.acceptedAt),
  };
}

/** Reads the Agora secrets; failed-precondition when they are not set. */
function requireAgora(): { appId: string; certificate: string } {
  try {
    let appId = '';
    let cert = '';
    try {
      appId = AGORA_APP_ID.value();
      cert = AGORA_APP_CERTIFICATE.value();
    } catch {
      // Secret not bound / not set in this environment.
    }
    return agoraConfig(appId, cert);
  } catch (e) {
    if (e instanceof NotConfiguredError) throw new HttpsError('failed-precondition', e.message);
    throw e;
  }
}

/**
 * Missed-call notifications (inside the status transaction): the callee
 * always; the caller too when the call timed out (not when they hung up).
 */
export function notifyMissedInTx(tx: Transaction, callId: string, c: DocumentData, who: 'both' | 'callee' = 'both'): void {
  const data = { callId, requestId: String(c.requestId ?? '') };
  const callerName = String(c.callerName ?? '') || 'Someone';
  const calleeName = String(c.calleeName ?? '') || 'They';
  notifyInTx(tx, c.calleeId, {
    title: 'Missed call',
    body: `You missed a call from ${callerName}.`,
    type: 'missed_call',
    data,
  });
  if (who === 'callee') return;
  notifyInTx(tx, c.callerId, {
    title: 'No answer',
    body: `${calleeName} did not answer your call.`,
    type: 'missed_call',
    data,
  });
}

/** Busy = in a ringing (not expired) or accepted (not stale) call, as caller or callee. */
async function isBusy(tx: Transaction, uid: string, nowMs: number): Promise<boolean> {
  const live = [...LIVE_CALL_STATUSES];
  const [asCaller, asCallee] = await Promise.all([
    tx.get(callCol.sessions().where('callerId', '==', uid).where('status', 'in', live).limit(10)),
    tx.get(callCol.sessions().where('calleeId', '==', uid).where('status', 'in', live).limit(10)),
  ]);
  return [...asCaller.docs, ...asCallee.docs].some((d) => isBusySession(toCallLike(d.data()), nowMs));
}

/**
 * High-priority data-only push so the callee's app can show the full-screen
 * incoming-call UI (flutter_callkit_incoming) even in the background. No
 * notifications doc: a ringing call is not an inbox item (missed calls are).
 */
async function pushIncomingCall(calleeId: string, data: Record<string, string>): Promise<void> {
  try {
    const device = await col.device(calleeId).get();
    const tokens: string[] = (device.get('tokens') ?? []).filter((t: unknown) => typeof t === 'string' && t);
    if (tokens.length === 0) return;
    const res = await messaging().sendEachForMulticast({
      tokens: tokens.slice(0, 500),
      data,
      android: { priority: 'high', ttl: RING_TIMEOUT_MS },
      apns: {
        headers: { 'apns-priority': '10', 'apns-push-type': 'background' },
        payload: { aps: { contentAvailable: true } },
      },
    });
    logger.info('incoming call push', { calleeId, ok: res.successCount, failed: res.failureCount });
  } catch (e) {
    logger.warn('incoming call push failed', { calleeId, error: String(e) });
  }
}

// --------------------------------------------------- createVoiceCallSession
export const createVoiceCallSession = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['requestId', 'calleeId']);
  const requestId = reqId(p, 'requestId');
  const calleeId = reqId(p, 'calleeId');
  requireAgora(); // don't ring anyone when the call could never connect

  const callId = randomUUID();
  const ref = callCol.session(callId);
  const channel = channelFor(callId);

  const created = await db.runTransaction(async (tx) => {
    const rSnap = await tx.get(col.request(requestId));
    if (!rSnap.exists) throw new HttpsError('not-found', 'This request no longer exists.');
    const r = rSnap.data()!;
    const requesterId = r.requesterId;
    const donorId = requesterId === caller.uid ? calleeId : caller.uid; // validated by callPairCheck
    const [cSnap, convSnap, calleeSnap] = await Promise.all([
      tx.get(col.commitment(requestId, donorId)),
      tx.get(chatCol.conversation(conversationIdFor(requestId, donorId))),
      tx.get(col.users().doc(calleeId)),
    ]);
    const check = callPairCheck({
      callerId: caller.uid,
      calleeId,
      requesterId,
      requestOpen: isOpenStatus(r.status),
      commitmentActive: cSnap.exists && isActiveCommitment(cSnap.get('status')),
      conversation: convSnap.exists ? convSnap.data()! : null,
    });
    if (!check.ok) throw new HttpsError(check.code, check.message);
    if (!calleeSnap.exists || (calleeSnap.get('accountStatus') ?? 'active') !== 'active') {
      throw new HttpsError('failed-precondition', 'This user cannot take calls right now.');
    }
    const nowMs = Date.now();
    const [meBusy, themBusy] = [await isBusy(tx, caller.uid, nowMs), await isBusy(tx, calleeId, nowMs)];
    if (meBusy) throw new HttpsError('failed-precondition', 'You are already in a call.');
    if (themBusy) throw new HttpsError('failed-precondition', 'This person is on another call. Try again shortly.');

    const names = (convSnap.exists ? convSnap.get('participantNames') : null) ?? {};
    const callerName = String(names[caller.uid] ?? '') || String(caller.user.name ?? '') || 'Blood Connect user';
    const calleeName = String(names[calleeId] ?? '') || String(calleeSnap.get('name') ?? '') || 'Blood Connect user';
    const doc = {
      requestId,
      callerId: caller.uid,
      calleeId,
      donorId: check.donorId,
      participants: [caller.uid, calleeId],
      callerName,
      calleeName,
      requestBloodGroup: String(r.bloodGroup ?? ''),
      channel,
      status: 'ringing',
      createdAt: Timestamp.fromMillis(nowMs),
      expiresAt: Timestamp.fromMillis(nowMs + RING_TIMEOUT_MS),
      acceptedAt: null,
      endedAt: null,
      endedBy: null,
      durationSec: 0,
    };
    tx.create(ref, doc);
    return doc;
  });

  await pushIncomingCall(calleeId, {
    type: 'incoming_call',
    callId,
    callerId: caller.uid,
    callerName: created.callerName,
    requestId,
    requestBloodGroup: created.requestBloodGroup,
    expiresAt: String(created.expiresAt.toMillis()),
  });
  logger.info('call created', { callId, requestId, callerId: caller.uid, calleeId });
  return { callId, channel, status: 'ringing', expiresAt: created.expiresAt.toDate().toISOString() };
});

// -------------------------------------------------------- getVoiceCallToken
export const getVoiceCallToken = onCall(opts, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['callId']);
  const callId = reqId(p, 'callId');
  const snap = await callCol.session(callId).get();
  if (!snap.exists) throw new HttpsError('not-found', 'This call no longer exists.');
  const c = snap.data()!;
  const like = toCallLike(c);
  if (!isParticipant(like, caller.uid)) throw new HttpsError('permission-denied', 'You are not part of this call.');
  const live = c.status === 'accepted' || (c.status === 'ringing' && !isRingExpired(like, Date.now()));
  if (!live) throw new HttpsError('failed-precondition', 'This call has ended.');
  const { appId, certificate } = requireAgora();
  const uid = agoraUidFor(caller.uid);
  const token = RtcTokenBuilder.buildTokenWithUid(
    appId,
    certificate,
    c.channel,
    uid,
    RtcRole.PUBLISHER,
    TOKEN_TTL_SECONDS,
    TOKEN_TTL_SECONDS,
  );
  return {
    appId,
    token,
    channel: c.channel,
    uid,
    expiresAt: new Date(Date.now() + TOKEN_TTL_SECONDS * 1000).toISOString(),
  };
});

// -------------------------------------------------- updateVoiceCallSession
export const updateVoiceCallSession = onCall({ region: REGION }, async (req) => {
  const caller = await requireActiveCaller(req);
  const p = payload(req.data, ['callId', 'action']);
  const callId = reqId(p, 'callId');
  const action = reqEnum(p, 'action', CALL_ACTIONS);
  const ref = callCol.session(callId);

  const out = await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) throw new HttpsError('not-found', 'This call no longer exists.');
    const c = snap.data()!;
    const nowMs = Date.now();
    const t = nextCallState(toCallLike(c), caller.uid, action, nowMs);
    if (!t.ok) {
      if (t.expire) {
        tx.update(ref, { status: 'missed', endedAt: Timestamp.fromMillis(nowMs), endedBy: null });
        notifyMissedInTx(tx, callId, c);
        return { error: t };
      }
      throw new HttpsError(t.code, t.message);
    }
    if (t.noop) return { status: t.status };
    const now = Timestamp.fromMillis(nowMs);
    const update: Record<string, unknown> = { status: t.status };
    if (t.status === 'accepted') {
      update.acceptedAt = now;
    } else {
      update.endedAt = now;
      update.endedBy = t.status === 'missed' ? null : caller.uid;
      update.durationSec = callDurationSec(ms(c.acceptedAt), nowMs);
    }
    tx.update(ref, update);
    if (t.missedFor) notifyMissedInTx(tx, callId, c, t.missedFor);
    return { status: t.status };
  });
  // Throw after the transaction so the "missed" write commits.
  if ('error' in out && out.error) throw new HttpsError(out.error.code, out.error.message);
  return out;
});
