import test from 'node:test';
import assert from 'node:assert/strict';
import { chatMessageBlocked, chatMessagePreview } from '../src/chat_policy.js';

test('chat previews are trimmed and capped without assuming message data exists', () => {
  assert.equal(chatMessagePreview({ body: '  Hello  ' }), 'Hello');
  assert.equal(chatMessagePreview({ body: 'x'.repeat(200) }).length, 160);
  assert.equal(chatMessagePreview({ type: 'image' }), '');
  assert.equal(chatMessagePreview(null), '');
});

test('blocking applies to either party that has blocked the sender', () => {
  assert.equal(chatMessageBlocked({ blockedUserIds: ['donor'] }, 'donor'), true);
  assert.equal(chatMessageBlocked({ blocks: { donor: { blockedUserId: 'receiver' } } }, 'donor'), true);
  assert.equal(chatMessageBlocked({ blockedUserIds: ['donor'] }, 'receiver'), false);
  assert.equal(chatMessageBlocked({}, 'donor'), false);
});
