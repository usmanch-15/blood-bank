import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  agoraConfig,
  agoraUidFor,
  callDurationSec,
  callPairCheck,
  channelFor,
  isBusySession,
  isRingExpired,
  MAX_CALL_MS,
  NotConfiguredError,
  nextCallState,
  RING_TIMEOUT_MS,
  timeoutAction,
} from '../../src/domain/calls';
import { preAcceptCheck } from '../../src/callables/preAcceptChat';

const T0 = 1_700_000_000_000;
const ringing = { status: 'ringing', callerId: 'a', calleeId: 'b', createdAtMs: T0, expiresAtMs: T0 + RING_TIMEOUT_MS };

test('ringing expires after 45 s (missed)', () => {
  assert.equal(isRingExpired(ringing, T0 + 44_999), false);
  assert.equal(isRingExpired(ringing, T0 + 45_000), true);
  assert.equal(timeoutAction(ringing, T0 + 10_000), null);
  assert.equal(timeoutAction(ringing, T0 + 46_000), 'missed');
  // createdAt fallback when expiresAt is missing
  assert.equal(isRingExpired({ ...ringing, expiresAtMs: null }, T0 + 45_000), true);
  assert.equal(timeoutAction({ ...ringing, status: 'rejected' }, T0 + 99_000), null);
});

test('stale accepted calls end; busy only for live calls', () => {
  const acc = { ...ringing, status: 'accepted', acceptedAtMs: T0 + 5000 };
  assert.equal(timeoutAction(acc, T0 + 60_000), null);
  assert.equal(timeoutAction(acc, T0 + 5000 + MAX_CALL_MS), 'ended');
  assert.equal(isBusySession(ringing, T0 + 1000), true);
  assert.equal(isBusySession(ringing, T0 + 50_000), false);
  assert.equal(isBusySession(acc, T0 + 60_000), true);
  assert.equal(isBusySession(acc, T0 + 5000 + MAX_CALL_MS), false);
  for (const s of ['rejected', 'missed', 'cancelled', 'ended']) assert.equal(isBusySession({ ...ringing, status: s }, T0), false);
});

test('call state transitions', () => {
  const now = T0 + 1000;
  assert.deepEqual(nextCallState(ringing, 'x', 'accept', now), {
    ok: false, code: 'permission-denied', message: 'You are not part of this call.',
  });
  assert.equal((nextCallState(ringing, 'a', 'accept', now) as { code: string }).code, 'permission-denied');
  assert.deepEqual(nextCallState(ringing, 'b', 'accept', now), { ok: true, status: 'accepted', missedFor: null });
  assert.deepEqual(nextCallState(ringing, 'b', 'reject', now), { ok: true, status: 'rejected', missedFor: null });
  assert.deepEqual(nextCallState(ringing, 'a', 'end', now), { ok: true, status: 'cancelled', missedFor: 'callee' });
  assert.deepEqual(nextCallState(ringing, 'b', 'end', now), { ok: true, status: 'rejected', missedFor: null });
  const acc = { ...ringing, status: 'accepted', acceptedAtMs: now };
  assert.deepEqual(nextCallState(acc, 'a', 'end', now + 5000), { ok: true, status: 'ended', missedFor: null });
  assert.equal((nextCallState(acc, 'b', 'accept', now) as { noop?: boolean }).noop, true);
  // terminal sessions are idempotent for end/reject, accept refused
  const ended = { ...ringing, status: 'ended' };
  assert.deepEqual(nextCallState(ended, 'a', 'end', now), { ok: true, status: 'ended', missedFor: null, noop: true });
  assert.equal((nextCallState(ended, 'b', 'accept', now) as { code: string }).code, 'failed-precondition');
  // after the ring timeout: accept → expire (missed), end → missed for both
  const late = T0 + RING_TIMEOUT_MS + 1;
  assert.deepEqual(nextCallState(ringing, 'b', 'accept', late), {
    ok: false, code: 'failed-precondition', message: 'This call has ended.', expire: true,
  });
  assert.deepEqual(nextCallState(ringing, 'a', 'end', late), { ok: true, status: 'missed', missedFor: 'both' });
});

test('duration, uid, channel', () => {
  assert.equal(callDurationSec(null, T0), 0);
  assert.equal(callDurationSec(T0, T0 + 61_400), 61);
  const u = agoraUidFor('someFirebaseUid');
  assert.equal(u, agoraUidFor('someFirebaseUid'));
  assert.notEqual(u, agoraUidFor('otherUid'));
  assert.ok(Number.isInteger(u) && u >= 1 && u <= 0xffffffff);
  const ch = channelFor('3f2b9c1e-0000-4000-8000-123456789abc');
  assert.match(ch, /^bc_[A-Za-z0-9]+$/);
  assert.ok(ch.length < 64);
});

test('agora config: missing or blank secrets → not configured', () => {
  assert.throws(() => agoraConfig('', 'c'), NotConfiguredError);
  assert.throws(() => agoraConfig('a', '  '), NotConfiguredError);
  assert.throws(() => agoraConfig(undefined, undefined), (e: Error) => e.message === 'Voice calling is not configured yet');
  assert.deepEqual(agoraConfig(' a ', 'c'), { appId: 'a', certificate: 'c' });
});

test('who may call whom', () => {
  const base = { callerId: 'req', calleeId: 'don', requesterId: 'req', requestOpen: true, commitmentActive: true, conversation: null };
  assert.deepEqual(callPairCheck(base), { ok: true, donorId: 'don' });
  assert.deepEqual(callPairCheck({ ...base, callerId: 'don', calleeId: 'req' }), { ok: true, donorId: 'don' });
  assert.equal(callPairCheck({ ...base, callerId: 'x', calleeId: 'don' }).ok, false);
  assert.equal(callPairCheck({ ...base, calleeId: 'req' }).ok, false);
  assert.equal(callPairCheck({ ...base, requestOpen: false }).ok, false);
  assert.equal(callPairCheck({ ...base, commitmentActive: false }).ok, false);
  assert.equal(callPairCheck({ ...base, commitmentActive: false, conversation: { preAccept: true, closed: false, blockedBy: [] } }).ok, true);
  assert.equal(callPairCheck({ ...base, commitmentActive: false, conversation: { preAccept: true, closed: true, blockedBy: [] } }).ok, false);
  assert.equal(callPairCheck({ ...base, conversation: { preAccept: false, closed: false, blockedBy: ['don'] } }).ok, false);
});

test('pre-accept chat eligibility', () => {
  const base = {
    callerId: 'req', donorId: 'don', requesterId: 'req', requestStatus: 'pending', reviewStatus: 'not_required',
    requiredByMs: T0 + 86_400_000, nowMs: T0, requestBloodGroup: 'A+',
    donor: { exists: true, accountStatus: 'active', bloodGroup: 'O+', isDonor: true }, invited: false, declined: false,
  };
  assert.deepEqual(preAcceptCheck(base), { ok: true });
  assert.equal(preAcceptCheck({ ...base, callerId: 'eve' }).ok, false);
  assert.equal(preAcceptCheck({ ...base, callerId: 'don' }).ok, false, 'donor needs an invite');
  assert.deepEqual(preAcceptCheck({ ...base, callerId: 'don', invited: true }), { ok: true });
  assert.equal(preAcceptCheck({ ...base, requestStatus: 'fulfilled' }).ok, false);
  assert.equal(preAcceptCheck({ ...base, requiredByMs: T0 - 1 }).ok, false);
  assert.equal(preAcceptCheck({ ...base, reviewStatus: 'pending_review' }).ok, false);
  assert.equal(preAcceptCheck({ ...base, declined: true }).ok, false);
  assert.equal(preAcceptCheck({ ...base, donor: { ...base.donor, bloodGroup: 'B+' } }).ok, false, 'incompatible');
  assert.deepEqual(preAcceptCheck({ ...base, invited: true, donor: { ...base.donor, bloodGroup: 'B+' } }), { ok: true });
  assert.equal(preAcceptCheck({ ...base, donor: { ...base.donor, accountStatus: 'suspended' } }).ok, false);
  assert.equal(preAcceptCheck({ ...base, donor: { exists: false } }).ok, false);
});
