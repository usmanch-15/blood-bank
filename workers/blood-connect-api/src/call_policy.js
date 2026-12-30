export const CALL_RING_MS = 45_000;
export const CALL_TOKEN_TTL_SECONDS = 3600;
export const CALL_MAX_AGE_MS = 2 * 60 * 60 * 1000;
export const LIVE_CALL_STATUSES = ['ringing', 'accepted'];

export function channelFor(callId) {
  return `bc_${callId.replace(/[^A-Za-z0-9]/g, '')}`.slice(0, 63);
}

export async function agoraUidFor(uid) {
  const digest = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(uid)),
  );
  const value = new DataView(digest.buffer).getUint32(0, false);
  return value || 1;
}

export function isRingExpired(call, nowMs) {
  if (call.status !== 'ringing') return false;
  const expiresAt = call.expiresAt?.toMillis?.()
    ?? (Number.isFinite(call.createdAt?.toMillis?.())
      ? call.createdAt.toMillis() + CALL_RING_MS
      : null);
  return expiresAt !== null && nowMs >= expiresAt;
}

export function isStaleCall(call, nowMs) {
  return call.status === 'accepted'
    && Number.isFinite(call.acceptedAt?.toMillis?.())
    && nowMs - call.acceptedAt.toMillis() >= CALL_MAX_AGE_MS;
}

export function isBusyCall(call, nowMs) {
  return (call.status === 'ringing' && !isRingExpired(call, nowMs))
    || (call.status === 'accepted' && !isStaleCall(call, nowMs));
}

export function callTransition(call, uid, action, nowMs) {
  if (call.callerId !== uid && call.calleeId !== uid) {
    return { error: ['permission-denied', 'You are not part of this call.'] };
  }
  const isCallee = call.calleeId === uid;
  if (call.status === 'ringing' && isRingExpired(call, nowMs)) {
    if (action === 'end') return { status: 'missed' };
    return { error: ['failed-precondition', 'This call has ended.'] };
  }

  if (action === 'accept') {
    if (!isCallee) return { error: ['permission-denied', 'Only the recipient can answer.'] };
    if (call.status === 'accepted') return { status: 'accepted', noop: true };
    if (call.status !== 'ringing') return { error: ['failed-precondition', 'This call has ended.'] };
    return { status: 'accepted' };
  }
  if (action === 'reject') {
    if (!isCallee) return { error: ['permission-denied', 'Only the recipient can decline.'] };
    return call.status === 'ringing' ? { status: 'rejected' } : { status: call.status, noop: true };
  }
  if (action === 'end') {
    if (!LIVE_CALL_STATUSES.includes(call.status)) {
      return { status: call.status, noop: true };
    }
    if (call.status === 'accepted') return { status: 'ended' };
    return isCallee ? { status: 'rejected' } : { status: 'cancelled', notifyCallee: true };
  }
  return { error: ['invalid-argument', 'Action must be accept, reject, or end.'] };
}

export function callDurationSec(call, endedAtMs) {
  const acceptedAtMs = call.acceptedAt?.toMillis?.();
  return Number.isFinite(acceptedAtMs) && endedAtMs > acceptedAtMs
    ? Math.round((endedAtMs - acceptedAtMs) / 1000)
    : 0;
}
