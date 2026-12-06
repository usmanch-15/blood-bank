import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Timestamp } from 'firebase-admin/firestore';
import {
  certificateResult,
  disputeBlocker,
  firstName,
  lifetimeOf,
  parseCertificateCode,
  redeemBlocker,
  spendableOf,
  subFloor0,
  tierFor,
  validateRewardItem,
} from '../../src/domain/rewards';

test('tierFor thresholds', () => {
  assert.equal(tierFor(0), 'bronze');
  assert.equal(tierFor(999), 'bronze');
  assert.equal(tierFor(1000), 'silver');
  assert.equal(tierFor(3000), 'gold');
  assert.equal(tierFor(5000), 'platinum');
});

test('lifetimeOf falls back to rewardPoints for pre-v4 users', () => {
  assert.equal(lifetimeOf({ rewardPoints: 1200 }), 1200);
  assert.equal(lifetimeOf({ rewardPoints: 200, lifetimePoints: 1200 }), 1200);
  assert.equal(lifetimeOf({ rewardPoints: 200, lifetimePoints: 0 }), 0);
  assert.equal(lifetimeOf({}), 0);
  assert.equal(lifetimeOf(undefined), 0);
  assert.equal(spendableOf({ rewardPoints: -5 }), 0);
});

test('subFloor0 never goes negative', () => {
  assert.equal(subFloor0(30, 50), 0);
  assert.equal(subFloor0(80, 50), 30);
  assert.equal(subFloor0(undefined, 1), 0);
});

test('parseCertificateCode accepts the QR text and bare ids', () => {
  assert.equal(parseCertificateCode('BLOODBANK-CERT:req1_don1'), 'req1_don1');
  assert.equal(parseCertificateCode('  bloodbank-cert: req1_don1 '), 'req1_don1');
  assert.equal(parseCertificateCode('req1_don1'), 'req1_don1');
  assert.equal(parseCertificateCode('BLOODBANK-CERT:'), null);
  assert.equal(parseCertificateCode('a/b'), null);
  assert.equal(parseCertificateCode(42), null);
});

test('certificateResult exposes only public fields', () => {
  const d = {
    donorId: 'secretUid',
    requesterId: 'reqUid',
    requestId: 'r1',
    donorName: 'Ali Khan',
    bloodGroup: 'O+',
    hospitalName: 'Mayo',
    status: 'completed',
    pointsEarned: 50,
    donationDate: Timestamp.now(),
  };
  const r = certificateResult(d, '2026-12-01T00:00:00.000Z');
  assert.deepEqual(Object.keys(r).sort(), ['bloodGroup', 'donationDate', 'donorFirstName', 'hospitalName', 'status', 'valid']);
  assert.equal(r.valid, true);
  if (r.valid) assert.equal(r.donorFirstName, 'Ali');
  assert.deepEqual(certificateResult(undefined, null), { valid: false, reason: 'not_found' });
  assert.equal(certificateResult({ ...d, status: 'disputed' }, null).valid, false);
  assert.equal(certificateResult({ ...d, status: 'cancelled' }, null).valid, false);
  assert.equal(firstName('  '), '');
});

test('disputeBlocker', () => {
  const d = { donorId: 'a', requesterId: 'b', status: 'completed' };
  assert.equal(disputeBlocker(d, 'a'), null);
  assert.equal(disputeBlocker(d, 'b'), null);
  assert.equal(disputeBlocker(d, 'c'), 'forbidden');
  assert.ok(disputeBlocker({ ...d, status: 'disputed' }, 'a'));
  assert.ok(disputeBlocker({ ...d, status: 'cancelled' }, 'a'));
  assert.ok(disputeBlocker({ ...d, disputeResolvedAt: 1 }, 'a'));
});

test('validateRewardItem', () => {
  const ok = validateRewardItem({ title: ' Mug ', costPoints: 100, stock: null });
  assert.deepEqual(ok, { title: 'Mug', titleUr: '', description: '', costPoints: 100, stock: null, active: true });
  assert.equal(typeof validateRewardItem({ title: '', costPoints: 1 }), 'string');
  assert.equal(typeof validateRewardItem({ title: 'x', costPoints: 0 }), 'string');
  assert.equal(typeof validateRewardItem({ title: 'x', costPoints: 1.5 }), 'string');
  assert.equal(typeof validateRewardItem({ title: 'x', costPoints: 1, stock: -1 }), 'string');
  assert.equal(typeof validateRewardItem({ title: 'x', costPoints: 1, hack: true }), 'string');
  assert.equal(typeof validateRewardItem(null), 'string');
});

test('redeemBlocker', () => {
  const item = { active: true, costPoints: 100, stock: 2 };
  assert.equal(redeemBlocker(item, { rewardPoints: 100 }), null);
  assert.match(redeemBlocker(item, { rewardPoints: 99 })!, /need 100/);
  assert.ok(redeemBlocker({ ...item, active: false }, { rewardPoints: 500 }));
  assert.ok(redeemBlocker({ ...item, stock: 0 }, { rewardPoints: 500 }));
  assert.equal(redeemBlocker({ ...item, stock: null }, { rewardPoints: 500 }), null);
  assert.ok(redeemBlocker(undefined, { rewardPoints: 500 }));
});
