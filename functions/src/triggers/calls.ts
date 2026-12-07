/**
 * Voice-call timeouts (docs/DATA_CONTRACT.md "v4 — Voice calls").
 * - expireVoiceCalls (every minute): ringing past expiresAt (45 s) → missed and
 *   both sides get a `missed_call` notification; accepted calls older than
 *   2 h (app crashed / lost network) → ended so nobody stays "busy".
 * The callables also apply the timeout lazily (accept after 45 s → missed),
 * so a slow scheduler never lets a stale call connect.
 * - onRequestClosedCalls / onConversationClosedCalls: a request that closes
 *   (fulfilled / cancelled / expired), a chat that closes, or a block ends
 *   every ringing / connected call between those people: status `ended` +
 *   `endReason` (request_closed | chat_closed | blocked). The call screen
 *   streams the session and shows the reason.
 */
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { Query, Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { db, REGION, TIME_ZONE } from '../lib/admin';
import {
  CallEndReason,
  callDurationSec,
  conversationEndReason,
  forceEndUpdate,
  LIVE_CALL_STATUSES,
  MAX_CALL_MS,
  timeoutAction,
} from '../domain/calls';
import { isOpenStatus } from '../domain/workflow';
import { callCol, notifyMissedInTx, toCallLike } from '../callables/calls';

/** Applies timeoutAction to one session in a transaction. Returns what it did. */
export async function expireCall(callId: string, nowMs = Date.now()): Promise<'missed' | 'ended' | null> {
  const ref = callCol.session(callId);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) return null;
    const c = snap.data()!;
    const action = timeoutAction(toCallLike(c), nowMs);
    if (!action) return null;
    const now = Timestamp.fromMillis(nowMs);
    if (action === 'missed') {
      tx.update(ref, { status: 'missed', endedAt: now, endedBy: null, durationSec: 0 });
      notifyMissedInTx(tx, callId, c, 'both');
    } else {
      const acceptedAt = c.acceptedAt instanceof Timestamp ? c.acceptedAt.toMillis() : null;
      tx.update(ref, { status: 'ended', endedAt: now, endedBy: null, durationSec: callDurationSec(acceptedAt, nowMs) });
    }
    return action;
  });
}

export async function runExpireVoiceCalls(nowMs = Date.now()): Promise<{ missed: number; ended: number }> {
  const now = Timestamp.fromMillis(nowMs);
  const [ringing, stale] = await Promise.all([
    callCol.sessions().where('status', '==', 'ringing').where('expiresAt', '<=', now).limit(300).get(),
    callCol
      .sessions()
      .where('status', '==', 'accepted')
      .where('acceptedAt', '<=', Timestamp.fromMillis(nowMs - MAX_CALL_MS))
      .limit(300)
      .get(),
  ]);
  let missed = 0;
  let ended = 0;
  for (const d of [...ringing.docs, ...stale.docs]) {
    const r = await expireCall(d.id, nowMs);
    if (r === 'missed') missed++;
    if (r === 'ended') ended++;
  }
  return { missed, ended };
}

export const expireVoiceCalls = onSchedule(
  { region: REGION, schedule: 'every 1 minutes', timeZone: TIME_ZONE },
  async () => {
    const res = await runExpireVoiceCalls();
    if (res.missed || res.ended) logger.info('voice calls expired', res);
  },
);

/** Ends every live call matched by [q] (transaction per call; idempotent). */
export async function endLiveCalls(q: Query, reason: CallEndReason, nowMs = Date.now()): Promise<number> {
  const live = await q.where('status', 'in', [...LIVE_CALL_STATUSES]).limit(50).get();
  let ended = 0;
  for (const d of live.docs) {
    const done = await db.runTransaction(async (tx) => {
      const snap = await tx.get(d.ref);
      if (!snap.exists) return false;
      const update = forceEndUpdate(toCallLike(snap.data()!), nowMs, reason);
      if (!update) return false;
      tx.update(d.ref, { ...update, endedAt: Timestamp.fromMillis(nowMs), endedBy: null });
      return true;
    });
    if (done) ended++;
  }
  return ended;
}

/** Request left an open status → end its live calls. */
export const onRequestClosedCalls = onDocumentUpdated(
  { region: REGION, document: 'blood_requests/{requestId}' },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (!isOpenStatus(before.status) || isOpenStatus(after.status)) return;
    const requestId = event.params.requestId;
    const n = await endLiveCalls(callCol.sessions().where('requestId', '==', requestId), 'request_closed');
    if (n) logger.info('calls ended (request closed)', { requestId, n });
  },
);

/** Chat closed or blocked → end the live calls between its two participants. */
export const onConversationClosedCalls = onDocumentUpdated(
  { region: REGION, document: 'conversations/{conversationId}' },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    const reason = conversationEndReason(before, after);
    if (!reason || !after) return;
    const requestId = String(after.requestId ?? '');
    const donorId = String(after.donorId ?? '');
    if (!requestId || !donorId) return;
    const n = await endLiveCalls(
      callCol.sessions().where('requestId', '==', requestId).where('donorId', '==', donorId),
      reason,
    );
    if (n) logger.info('calls ended (chat)', { conversationId: event.params.conversationId, reason, n });
  },
);
