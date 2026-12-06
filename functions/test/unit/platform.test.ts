/** v4 platform hardening: SMS fallback decision, response analytics, request validation helpers. */
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { decideSms, phoneRef, smsBody, smsEligibleType, SMS_MAX_PER_HOUR, SmsDecisionInput } from '../../src/lib/sms';
import { firstAcceptances, median, summarizeResponse } from '../../src/domain/responseStats';
import { initialReviewStatus, parseRequiredBy, REQUEST_MAX_PER_HOUR } from '../../src/callables/requests';
import { checkRateLimit } from '../../src/domain/workflow';
import { enforceAppCheck } from '../../src/lib/appCheck';

const NOW = 1_800_000_000_000;
const base: SmsDecisionInput = {
  enabled: true,
  configured: true,
  type: 'sos_alert',
  urgency: null,
  pushDelivered: false,
  phone: '+923001234567',
  phoneVerified: true,
  recent: [],
  nowMs: NOW,
};

test('decideSms: sends for SOS when push failed, phone verified, under limit', () => {
  const d = decideSms(base);
  assert.equal(d.send, true);
  if (d.send) assert.deepEqual(d.kept, [NOW]);
});

test('decideSms: each guard blocks with its reason (cheapest first)', () => {
  const cases: [Partial<SmsDecisionInput>, string][] = [
    [{ enabled: false }, 'disabled'],
    [{ enabled: false, configured: false }, 'disabled'],
    [{ configured: false }, 'not_configured'],
    [{ type: 'chat_message' }, 'type'],
    [{ type: 'new_request', urgency: 'urgent' }, 'type'],
    [{ pushDelivered: true }, 'push_delivered'],
    [{ phone: null }, 'no_phone'],
    [{ phone: '03001234567' }, 'no_phone'],
    [{ phoneVerified: false }, 'unverified'],
    [{ phoneVerified: 'true' }, 'unverified'],
    [{ recent: Array.from({ length: SMS_MAX_PER_HOUR }, (_, i) => NOW - i * 1000) }, 'rate_limited'],
  ];
  for (const [patch, reason] of cases) {
    const d = decideSms({ ...base, ...patch });
    assert.deepEqual(d, { send: false, reason }, JSON.stringify(patch));
  }
});

test('decideSms: critical new_request allowed; old SMS outside the hour do not count', () => {
  assert.equal(decideSms({ ...base, type: 'new_request', urgency: 'critical' }).send, true);
  const old = Array.from({ length: 5 }, (_, i) => NOW - 3_600_000 - i);
  const d = decideSms({ ...base, recent: old });
  assert.equal(d.send, true);
  if (d.send) assert.deepEqual(d.kept, [NOW]);
});

test('smsEligibleType / phoneRef / smsBody', () => {
  assert.equal(smsEligibleType('sos_alert', null), true);
  assert.equal(smsEligibleType('new_request', 'critical'), true);
  assert.equal(smsEligibleType('new_request', 'normal'), false);
  assert.equal(smsEligibleType('invitation', 'critical'), false);
  const r = phoneRef('+923001234567');
  assert.equal(r.phoneLast2, '67');
  assert.equal(r.phoneHash.length, 16);
  assert.ok(!JSON.stringify(r).includes('3001234567'), 'no plain phone');
  assert.equal(smsBody('SOS: O+ blood needed urgently'), 'Blood Connect: SOS: O+ blood needed urgently. Open the app to respond.');
  assert.ok(smsBody('x'.repeat(500)).length <= 160);
  assert.match(smsBody(undefined), /Blood needed urgently/);
});

test('enforceAppCheck defaults to false; only "true" enables', () => {
  const prev = process.env.ENFORCE_APP_CHECK;
  delete process.env.ENFORCE_APP_CHECK;
  assert.equal(enforceAppCheck(), false);
  process.env.ENFORCE_APP_CHECK = '1';
  assert.equal(enforceAppCheck(), false);
  process.env.ENFORCE_APP_CHECK = 'true';
  assert.equal(enforceAppCheck(), true);
  if (prev === undefined) delete process.env.ENFORCE_APP_CHECK;
  else process.env.ENFORCE_APP_CHECK = prev;
});

test('createBloodRequest helpers: review routing, requiredBy, 20/hour window', () => {
  assert.equal(initialReviewStatus('critical'), 'pending_review');
  assert.equal(initialReviewStatus('urgent'), 'pending_review');
  assert.equal(initialReviewStatus('normal'), 'not_required');
  assert.equal(initialReviewStatus('low'), 'not_required');
  assert.equal(parseRequiredBy(NOW + 1000, NOW), NOW + 1000);
  assert.equal(parseRequiredBy(NOW, NOW), null);
  assert.equal(parseRequiredBy(new Date(NOW + 60_000).toISOString(), NOW), NOW + 60_000);
  assert.equal(parseRequiredBy('not a date', NOW), null);
  assert.equal(parseRequiredBy({}, NOW), null);
  const full = Array.from({ length: REQUEST_MAX_PER_HOUR }, (_, i) => NOW - i * 60_000);
  assert.equal(checkRateLimit(full, NOW, REQUEST_MAX_PER_HOUR, 3_600_000).allowed, false);
  assert.equal(checkRateLimit(full.slice(1), NOW, REQUEST_MAX_PER_HOUR, 3_600_000).allowed, true);
});

test('median', () => {
  assert.equal(median([]), null);
  assert.equal(median([5]), 5);
  assert.equal(median([3, 1, 2]), 2);
  assert.equal(median([4, 1, 3, 2]), 2.5);
});

test('summarizeResponse: rates, first-acceptance timing, fulfilment, by urgency, blood-group filter', () => {
  const MIN = 60_000;
  const t0 = NOW;
  const rows = [
    { id: 'a', urgency: 'critical', bloodGroup: 'O+', status: 'fulfilled', createdAtMs: t0, fulfilledAtMs: t0 + 120 * MIN },
    { id: 'b', urgency: 'critical', bloodGroup: 'O+', status: 'accepted', createdAtMs: t0, fulfilledAtMs: null },
    { id: 'c', urgency: 'normal', bloodGroup: 'A+', status: 'pending', createdAtMs: t0, fulfilledAtMs: null },
    { id: 'd', urgency: 'normal', bloodGroup: 'A+', status: 'fulfilled', createdAtMs: t0, fulfilledAtMs: t0 + 60 * MIN },
  ];
  const first = firstAcceptances([
    { requestId: 'a', acceptedAtMs: t0 + 20 * MIN },
    { requestId: 'a', acceptedAtMs: t0 + 10 * MIN }, // earliest wins
    { requestId: 'b', acceptedAtMs: t0 + 30 * MIN },
    { requestId: 'd', acceptedAtMs: t0 + 5 * MIN },
    { requestId: 'zz', acceptedAtMs: t0 }, // request outside the range: ignored
    { requestId: 'c', acceptedAtMs: null },
  ]);
  assert.equal(first.get('a'), t0 + 10 * MIN);
  const s = summarizeResponse(rows, first, null);
  assert.equal(s.overall.requests, 4);
  assert.equal(s.overall.withAcceptance, 3);
  assert.equal(s.overall.responseRate, 0.75);
  assert.equal(s.overall.medianMinutesToFirstAcceptance, 10);
  assert.equal(s.overall.avgMinutesToFirstAcceptance, 15);
  assert.equal(s.overall.fulfilled, 2);
  assert.equal(s.overall.fulfilmentRate, 0.5);
  assert.equal(s.overall.medianMinutesToFulfilment, 90);
  assert.equal(s.byUrgency.critical.requests, 2);
  assert.equal(s.byUrgency.critical.responseRate, 1);
  assert.equal(s.byUrgency.critical.medianMinutesToFirstAcceptance, 20);
  assert.equal(s.byUrgency.normal.responseRate, 0.5);
  assert.equal(s.byUrgency.low.requests, 0);
  assert.equal(s.byUrgency.low.responseRate, null);
  assert.equal(s.byUrgency.low.medianMinutesToFirstAcceptance, null);
  const onlyA = summarizeResponse(rows, first, 'A+');
  assert.equal(onlyA.overall.requests, 2);
  assert.equal(onlyA.overall.responseRate, 0.5);
  assert.equal(onlyA.overall.medianMinutesToFulfilment, 60);
});
