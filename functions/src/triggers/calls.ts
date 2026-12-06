/**
 * Voice-call timeouts (docs/DATA_CONTRACT.md "v4 — Voice calls").
 * - expireVoiceCalls (every minute): ringing past expiresAt (45 s) → missed and
 *   both sides get a `missed_call` notification; accepted calls older than
 *   2 h (app crashed / lost network) → ended so nobody stays "busy".
 * The callables also apply the timeout lazily (accept after 45 s → missed),
 * so a slow scheduler never lets a stale call connect.
 */
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { Timestamp } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { db, REGION, TIME_ZONE } from '../lib/admin';
import { callDurationSec, MAX_CALL_MS, timeoutAction } from '../domain/calls';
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
