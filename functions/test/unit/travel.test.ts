import { test } from 'node:test';
import assert from 'node:assert/strict';
import { canTravel, liveLocationId, parseTravelStatus, travelTransition } from '../../src/callables/travel';
import { liveStopReason } from '../../src/triggers/travel';

test('parseTravelStatus defaults unknown / missing to none', () => {
  assert.equal(parseTravelStatus(undefined), 'none');
  assert.equal(parseTravelStatus('bogus'), 'none');
  assert.equal(parseTravelStatus('on_the_way'), 'on_the_way');
  assert.equal(parseTravelStatus('arrived'), 'arrived');
});

test('travelTransition: none → on_the_way → arrived; no going back', () => {
  assert.equal(travelTransition(undefined, 'on_the_way'), 'ok');
  assert.equal(travelTransition('none', 'arrived'), 'ok');
  assert.equal(travelTransition('on_the_way', 'arrived'), 'ok');
  assert.equal(travelTransition('on_the_way', 'on_the_way'), 'noop');
  assert.equal(travelTransition('arrived', 'arrived'), 'noop');
  assert.equal(travelTransition('arrived', 'on_the_way'), 'invalid');
});

test('canTravel only for agreed / awaiting_confirmation', () => {
  assert.equal(canTravel('agreed'), true);
  assert.equal(canTravel('awaiting_confirmation'), true);
  for (const s of ['accepted', 'completed', 'withdrawn', 'released', 'declined', undefined]) {
    assert.equal(canTravel(s), false, String(s));
  }
});

test('liveStopReason', () => {
  assert.equal(liveStopReason('agreed', 'on_the_way'), null);
  assert.equal(liveStopReason('awaiting_confirmation', 'on_the_way', 'accepted'), null);
  assert.equal(liveStopReason('agreed', 'arrived'), 'arrived');
  assert.equal(liveStopReason('withdrawn', 'on_the_way'), 'commitment_withdrawn');
  assert.equal(liveStopReason('released', 'on_the_way'), 'commitment_released');
  assert.equal(liveStopReason('completed', 'on_the_way'), 'commitment_completed');
  assert.equal(liveStopReason(null, undefined), 'commitment_inactive');
  assert.equal(liveStopReason('agreed', 'none'), 'commitment_inactive');
  assert.equal(liveStopReason('agreed', 'on_the_way', 'fulfilled'), 'request_closed');
  assert.equal(liveStopReason('agreed', 'on_the_way', 'cancelled'), 'request_closed');
});

test('liveLocationId', () => {
  assert.equal(liveLocationId('r1', 'd1'), 'r1_d1');
});
