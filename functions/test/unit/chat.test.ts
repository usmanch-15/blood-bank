import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  chatState,
  closedNotice,
  conversationIdFor,
  isConversationId,
  messagePreview,
  otherParticipant,
  sendBlockedReason,
} from '../../src/domain/chat';

test('conversation id is requestId_donorId', () => {
  assert.equal(conversationIdFor('r1', 'd1'), 'r1_d1');
  assert.ok(isConversationId('r1_d1'));
  assert.ok(!isConversationId('a/b'));
  assert.ok(!isConversationId(''));
  assert.ok(!isConversationId(42));
});

test('chat open only while request open and commitment active/completed', () => {
  for (const c of ['accepted', 'agreed', 'awaiting_confirmation', 'completed']) {
    assert.deepEqual(chatState(c, 'accepted'), { open: true, reason: null }, c);
    assert.deepEqual(chatState(c, 'partially_fulfilled'), { open: true, reason: null }, c);
  }
  assert.deepEqual(chatState('withdrawn', 'accepted'), { open: false, reason: 'commitment_withdrawn' });
  assert.deepEqual(chatState('released', 'pending'), { open: false, reason: 'commitment_released' });
  assert.deepEqual(chatState(null, 'pending'), { open: false, reason: 'commitment_missing' });
  assert.deepEqual(chatState('completed', 'fulfilled'), { open: false, reason: 'request_fulfilled' });
  assert.deepEqual(chatState('accepted', 'cancelled'), { open: false, reason: 'request_cancelled' });
  assert.deepEqual(chatState('accepted', 'expired'), { open: false, reason: 'request_expired' });
  assert.deepEqual(chatState('accepted', undefined), { open: false, reason: 'request_closed' });
});

test('closed notices', () => {
  assert.match(closedNotice('request_fulfilled'), /fulfilled/);
  assert.match(closedNotice('commitment_withdrawn'), /withdrew/);
  assert.match(closedNotice('weird'), /read-only/);
});

test('send permission: participant, open, not blocked', () => {
  const base = { participants: ['a', 'b'], closed: false, blockedBy: [] as string[] };
  assert.equal(sendBlockedReason(base, 'a'), null);
  assert.match(sendBlockedReason(base, 'x')!, /not part/);
  assert.match(sendBlockedReason({ ...base, closed: true }, 'a')!, /closed/);
  assert.match(sendBlockedReason({ ...base, blockedBy: ['a'] }, 'a')!, /You blocked/);
  assert.match(sendBlockedReason({ ...base, blockedBy: ['b'] }, 'a')!, /cannot send/);
  assert.match(sendBlockedReason({}, 'a')!, /not part/);
});

test('other participant + preview', () => {
  assert.equal(otherParticipant(['a', 'b'], 'a'), 'b');
  assert.equal(otherParticipant(['a', 'b'], 'b'), 'a');
  assert.equal(otherParticipant('x', 'a'), null);
  assert.equal(messagePreview('phone_share', '+923001234567'), 'Shared a phone number');
  assert.equal(messagePreview('text', '  hi \n there '), 'hi there');
  const long = messagePreview('text', 'x'.repeat(300));
  assert.equal(long.length, 120);
  assert.ok(long.endsWith('…'));
  assert.equal(messagePreview('text', null), '');
});
