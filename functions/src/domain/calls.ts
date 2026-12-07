/**
 * Voice-call rules (docs/DATA_CONTRACT.md "v4 — Voice calls & pre-accept chat").
 * Pure and unit-tested; the callables / schedules in callables/calls.ts and
 * triggers/calls.ts apply them to Firestore.
 */
import { createHash } from 'crypto';

/** How long a call rings before it counts as missed. */
export const RING_TIMEOUT_MS = 45_000;
/** Agora RTC tokens are valid for one hour (the app renews before expiry). */
export const TOKEN_TTL_SECONDS = 3600;
/** An "accepted" call older than this is treated as dead (app crashed / lost network). */
export const MAX_CALL_MS = 2 * 60 * 60 * 1000;

export const CALL_STATUSES = ['ringing', 'accepted', 'rejected', 'missed', 'cancelled', 'ended'] as const;
export type CallStatus = (typeof CALL_STATUSES)[number];
export const LIVE_CALL_STATUSES = ['ringing', 'accepted'] as const;
export const CALL_ACTIONS = ['accept', 'reject', 'end'] as const;
export type CallAction = (typeof CALL_ACTIONS)[number];

export interface CallLike {
  status?: unknown;
  callerId?: unknown;
  calleeId?: unknown;
  /** Millis. */
  createdAtMs?: number | null;
  expiresAtMs?: number | null;
  acceptedAtMs?: number | null;
}

export function isParticipant(c: CallLike, uid: string): boolean {
  return c.callerId === uid || c.calleeId === uid;
}

/** Ringing past expiresAt (or createdAt + 45 s when expiresAt is missing). */
export function isRingExpired(c: CallLike, nowMs: number): boolean {
  if (c.status !== 'ringing') return false;
  const exp = c.expiresAtMs ?? (c.createdAtMs != null ? c.createdAtMs + RING_TIMEOUT_MS : null);
  return exp != null && nowMs >= exp;
}

export function isStaleAccepted(c: CallLike, nowMs: number): boolean {
  return c.status === 'accepted' && c.acceptedAtMs != null && nowMs - c.acceptedAtMs >= MAX_CALL_MS;
}

/** Whether this session keeps its participants busy (a live, non-stale call). */
export function isBusySession(c: CallLike, nowMs: number): boolean {
  if (c.status === 'ringing') return !isRingExpired(c, nowMs);
  if (c.status === 'accepted') return !isStaleAccepted(c, nowMs);
  return false;
}

/** What the timeout sweep should do with a session: mark missed, end a stale call, or nothing. */
export function timeoutAction(c: CallLike, nowMs: number): 'missed' | 'ended' | null {
  if (isRingExpired(c, nowMs)) return 'missed';
  if (isStaleAccepted(c, nowMs)) return 'ended';
  return null;
}

export type Transition =
  | { ok: true; status: CallStatus; missedFor: 'both' | 'callee' | null; noop?: boolean }
  | { ok: false; code: 'permission-denied' | 'failed-precondition'; message: string; expire?: boolean };

/**
 * Next state for [action] by [uid]. Terminal sessions are idempotent for
 * reject/end (returns the current status with noop). An accept/reject after
 * the ring timeout reports expire=true so the caller can mark it missed.
 */
export function nextCallState(c: CallLike, uid: string, action: CallAction, nowMs: number): Transition {
  if (!isParticipant(c, uid)) {
    return { ok: false, code: 'permission-denied', message: 'You are not part of this call.' };
  }
  const isCallee = c.calleeId === uid;
  const status = c.status as CallStatus;
  const live = (LIVE_CALL_STATUSES as readonly unknown[]).includes(status);
  if (status === 'ringing' && isRingExpired(c, nowMs)) {
    if (action === 'accept') {
      return { ok: false, code: 'failed-precondition', message: 'This call has ended.', expire: true };
    }
    return { ok: true, status: 'missed', missedFor: 'both' };
  }
  switch (action) {
    case 'accept':
      if (!isCallee) return { ok: false, code: 'permission-denied', message: 'Only the person being called can answer.' };
      if (status === 'accepted') return { ok: true, status: 'accepted', missedFor: null, noop: true };
      if (status !== 'ringing') return { ok: false, code: 'failed-precondition', message: 'This call has ended.' };
      return { ok: true, status: 'accepted', missedFor: null };
    case 'reject':
      if (!isCallee) return { ok: false, code: 'permission-denied', message: 'Only the person being called can decline.' };
      if (status !== 'ringing') return { ok: true, status, missedFor: null, noop: true };
      return { ok: true, status: 'rejected', missedFor: null };
    case 'end':
      if (!live) return { ok: true, status, missedFor: null, noop: true };
      if (status === 'accepted') return { ok: true, status: 'ended', missedFor: null };
      // Ringing: the caller hanging up is a missed call for the callee; the callee hanging up is a decline.
      return isCallee
        ? { ok: true, status: 'rejected', missedFor: null }
        : { ok: true, status: 'cancelled', missedFor: 'callee' };
  }
}

/** Whole seconds between accept and end (0 when never connected). */
export function callDurationSec(acceptedAtMs: number | null | undefined, endedAtMs: number): number {
  if (acceptedAtMs == null || endedAtMs <= acceptedAtMs) return 0;
  return Math.round((endedAtMs - acceptedAtMs) / 1000);
}

/**
 * Deterministic Agora uid for a Firebase uid: first 32 bits of SHA-256,
 * mapped to 1..2^32-1 (0 means "let Agora pick" and is never returned).
 */
export function agoraUidFor(firebaseUid: string): number {
  const n = createHash('sha256').update(firebaseUid).digest().readUInt32BE(0);
  return n === 0 ? 1 : n;
}

/** Agora channel name for a call (< 64 bytes, allowed charset). */
export function channelFor(callId: string): string {
  return `bc_${callId.replace(/[^A-Za-z0-9]/g, '')}`.slice(0, 63);
}

export class NotConfiguredError extends Error {
  constructor() {
    super('Voice calling is not configured yet');
  }
}

/** Validates the Agora secrets; throws NotConfiguredError when either is missing/blank. */
export function agoraConfig(appId: unknown, certificate: unknown): { appId: string; certificate: string } {
  const a = typeof appId === 'string' ? appId.trim() : '';
  const c = typeof certificate === 'string' ? certificate.trim() : '';
  if (!a || !c) throw new NotConfiguredError();
  return { appId: a, certificate: c };
}

/**
 * Who may call whom on a request: one side must be the requester and the
 * other a donor with an active commitment or an open pre-accept chat.
 * Returns the donor uid, or an error message.
 */
export function callPairCheck(args: {
  callerId: string;
  calleeId: string;
  requesterId: unknown;
  requestOpen: boolean;
  commitmentActive: boolean;
  conversation: { preAccept?: unknown; closed?: unknown; blockedBy?: unknown } | null;
}): { ok: true; donorId: string } | { ok: false; code: 'permission-denied' | 'failed-precondition'; message: string } {
  const { callerId, calleeId, requesterId } = args;
  if (callerId === calleeId) return { ok: false, code: 'permission-denied', message: 'You cannot call yourself.' };
  if (requesterId !== callerId && requesterId !== calleeId) {
    return { ok: false, code: 'permission-denied', message: 'Calls are only between a requester and their donor.' };
  }
  const donorId = requesterId === callerId ? calleeId : callerId;
  const conv = args.conversation;
  const blocked = Array.isArray(conv?.blockedBy) ? conv!.blockedBy : [];
  if (blocked.length > 0) return { ok: false, code: 'permission-denied', message: 'You cannot call this user.' };
  if (!args.requestOpen) return { ok: false, code: 'failed-precondition', message: 'This request is closed.' };
  const preAcceptOpen = conv != null && conv.preAccept === true && conv.closed !== true;
  if (!args.commitmentActive && !preAcceptOpen) {
    return {
      ok: false,
      code: 'permission-denied',
      message: 'You can call once the donor has accepted, or after starting a chat with them.',
    };
  }
  return { ok: true, donorId };
}

/** Why the server ended a live call (callSessions.endReason). */
export const CALL_END_REASONS = ['request_closed', 'chat_closed', 'blocked'] as const;
export type CallEndReason = (typeof CALL_END_REASONS)[number];

/**
 * The update that force-ends a live call because the request or the chat
 * closed (or someone blocked). Null when the call is no longer live.
 * Status is `ended` for both ringing and connected calls; no missed-call
 * notice is sent (the call screen shows [reason]).
 */
export function forceEndUpdate(
  c: CallLike,
  nowMs: number,
  reason: CallEndReason,
): { status: 'ended'; endReason: CallEndReason; durationSec: number } | null {
  if (!(LIVE_CALL_STATUSES as readonly unknown[]).includes(c.status)) return null;
  const durationSec = c.status === 'accepted' ? callDurationSec(c.acceptedAtMs, nowMs) : 0;
  return { status: 'ended', endReason: reason, durationSec };
}

/** Which reason (if any) a conversation change gives to end its calls. */
export function conversationEndReason(
  before: { closed?: unknown; blockedBy?: unknown } | undefined,
  after: { closed?: unknown; blockedBy?: unknown } | undefined,
): CallEndReason | null {
  if (!after) return null;
  const nb = (v: unknown) => (Array.isArray(v) ? v.length : 0);
  if (after.closed === true && before?.closed !== true) return 'chat_closed';
  if (nb(after.blockedBy) > 0 && nb(before?.blockedBy) === 0) return 'blocked';
  return null;
}
