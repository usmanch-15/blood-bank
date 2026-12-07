import { test } from 'node:test';
import assert from 'node:assert/strict';
import { conversationEndReason, forceEndUpdate } from '../../src/domain/calls';
import {
  chatImagePath,
  closedSystemMessage,
  messagePreview,
  MESSAGE_TYPES,
  systemMessage,
  USER_MESSAGE_TYPES,
} from '../../src/domain/chat';
import { pushAllowed, REWARD_PUSH_TYPES } from '../../src/domain/notificationPrefs';

test('forceEndUpdate ends live calls only, with reason and duration', () => {
  const now = 1_000_000;
  assert.deepEqual(forceEndUpdate({ status: 'ringing' }, now, 'request_closed'), {
    status: 'ended',
    endReason: 'request_closed',
    durationSec: 0,
  });
  assert.deepEqual(forceEndUpdate({ status: 'accepted', acceptedAtMs: now - 30_000 }, now, 'chat_closed'), {
    status: 'ended',
    endReason: 'chat_closed',
    durationSec: 30,
  });
  for (const s of ['rejected', 'missed', 'cancelled', 'ended']) {
    assert.equal(forceEndUpdate({ status: s }, now, 'blocked'), null, s);
  }
});

test('conversationEndReason: close and first block only', () => {
  assert.equal(conversationEndReason({ closed: false }, { closed: true }), 'chat_closed');
  assert.equal(conversationEndReason({ closed: true }, { closed: true }), null);
  assert.equal(conversationEndReason({ blockedBy: [] }, { blockedBy: ['a'] }), 'blocked');
  assert.equal(conversationEndReason({ blockedBy: ['a'] }, { blockedBy: ['a', 'b'] }), null);
  assert.equal(conversationEndReason({ closed: false }, { closed: false, typing: {} } as never), null);
  assert.equal(conversationEndReason({}, undefined), null);
});

test('chat: image messages and coded system messages', () => {
  assert.ok((MESSAGE_TYPES as readonly string[]).includes('image'));
  assert.deepEqual([...USER_MESSAGE_TYPES], ['text', 'phone_share', 'image']);
  assert.equal(messagePreview('image', undefined), '📷 Photo');
  assert.equal(chatImagePath('r1_d1', 'm1'), 'chat/r1_d1/m1.jpg');
  const m = systemMessage('donor_accepted', 'Ali accepted the request.', { name: 'Ali' });
  assert.deepEqual(m, {
    senderId: 'system',
    type: 'system',
    text: 'Ali accepted the request.',
    code: 'donor_accepted',
    params: { name: 'Ali' },
  });
  const c = closedSystemMessage('request_fulfilled');
  assert.equal(c.code, 'closed.request_fulfilled');
  assert.match(c.text, /fulfilled/);
});

test('pushAllowed: master switch, rewards mapping, categories', () => {
  assert.equal(pushAllowed(undefined, 'chat_message'), true);
  assert.equal(pushAllowed({}, 'chat_message'), true);
  // Master off: no push of any type (inbox doc still written by notify()).
  for (const t of ['chat_message', 'missed_call', 'donor_accepted', 'sos_alert', 'report_update']) {
    assert.equal(pushAllowed({ enabled: false }, t), false, t);
  }
  // Rewards covers donation_confirmed, redemption_update, eligible_again.
  for (const t of REWARD_PUSH_TYPES) {
    assert.equal(pushAllowed({ rewards: false }, t), false, t);
    assert.equal(pushAllowed({ donationUpdates: false }, t), false, t);
    assert.equal(pushAllowed({ rewards: true }, t), true, t);
  }
  assert.equal(pushAllowed({ rewards: false }, 'chat_message'), true);
  assert.equal(pushAllowed({ sos: false }, 'sos_alert'), false);
  assert.equal(pushAllowed({ sos: false }, 'donor_accepted'), true);
});
