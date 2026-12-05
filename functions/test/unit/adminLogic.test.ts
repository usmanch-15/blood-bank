import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  analyticsCacheKey,
  audienceMatches,
  bannerEventKey,
  canSubmitVerification,
  isBannerLive,
  isExportable,
  isFresh,
  isOwnEvidencePath,
  parseRange,
  statusForAdminAction,
  stripPrivate,
  summarizeDonors,
  summarizeRequests,
  validateBanner,
  verificationOutcome,
  DAY_MS,
} from '../../src/services/adminLogic';

const NOW = new Date('2026-12-04T10:00:00Z');

test('parseRange defaults to last 30 days and rejects bad input', () => {
  const r = parseRange(undefined, undefined, NOW)!;
  assert.equal(r.to.getTime(), NOW.getTime());
  assert.equal(r.to.getTime() - r.from.getTime(), 30 * DAY_MS);
  assert.equal(parseRange('nope', null, NOW), null);
  assert.equal(parseRange('2026-12-05', '2026-12-01', NOW), null);
  assert.equal(parseRange('2024-01-01', '2026-01-01', NOW), null);
  assert.ok(parseRange('2026-11-01', '2026-12-01', NOW));
  assert.equal(parseRange(5, null, NOW), null);
});

test('analytics cache key + freshness (5 min)', () => {
  const r = parseRange('2026-11-01T00:00:00Z', '2026-12-01T00:00:00Z', NOW)!;
  assert.match(analyticsCacheKey(r, 'AB+'), /^analytics_[a-z0-9]+_[a-z0-9]+_ABp$/);
  assert.match(analyticsCacheKey(r, null), /_all$/);
  assert.notEqual(analyticsCacheKey(r, 'A+'), analyticsCacheKey(r, 'A-'));
  assert.equal(isFresh(1000, 1000 + 299_000), true);
  assert.equal(isFresh(1000, 1000 + 300_000), false);
  assert.equal(isFresh(undefined, 1000), false);
  assert.equal(isFresh(5000, 1000), false);
});

test('summarizeRequests counts by status, group and urgency with filter', () => {
  const rows = [
    { status: 'pending', bloodGroup: 'A+', urgency: 'critical' },
    { status: 'fulfilled', bloodGroup: 'A+', urgency: 'normal' },
    { status: 'cancelled', bloodGroup: 'O-', urgency: 'low' },
  ];
  const all = summarizeRequests(rows, null);
  assert.equal(all.total, 3);
  assert.equal(all.byStatus.pending, 1);
  assert.equal(all.byStatus.expired, 0);
  assert.equal(all.byBloodGroup['A+'], 2);
  assert.equal(all.byUrgency.low, 1);
  const a = summarizeRequests(rows, 'A+');
  assert.equal(a.total, 2);
  assert.equal(a.byBloodGroup['O-'], 0);
});

test('summarizeDonors skips suspended, counts available/verified/active', () => {
  const now = NOW.getTime();
  const s = summarizeDonors(
    [
      { bloodGroup: 'O+', isAvailable: true, verificationStatus: 'verified', lastLoginAtMs: now - DAY_MS },
      { bloodGroup: 'O+', isAvailable: false, verificationStatus: 'pending', lastLoginAtMs: now - 40 * DAY_MS },
      { bloodGroup: 'B+', isAvailable: true, accountStatus: 'suspended' },
    ],
    null,
    now,
  );
  assert.deepEqual([s.total, s.available, s.verified, s.active30d], [2, 1, 1, 1]);
  assert.equal(s.byBloodGroup['O+'], 2);
  assert.equal(summarizeDonors([{ bloodGroup: 'O+' }], 'A+', now).total, 0);
});

test('export allowlist and private stripping', () => {
  assert.equal(isExportable('users'), true);
  assert.equal(isExportable('notifications'), false);
  assert.equal(isExportable('rate_limits'), false);
  assert.equal(isExportable('__proto__'), false);
  assert.equal(isExportable(1), false);
  const u = stripPrivate('users', { name: 'A', phoneNumber: '1', cnic: '2', approxLat: 1, location: {}, email: 'e', fcmToken: 't' });
  assert.deepEqual(u, { name: 'A', email: 'e' });
  assert.deepEqual(stripPrivate('blood_requests', { contactPhone: 'x', hospitalName: 'H' }), { hospitalName: 'H' });
  assert.deepEqual(stripPrivate('audit_logs', { action: 'a', mobilePhone: 'x' }), { action: 'a' });
});

test('validateBanner', () => {
  const ok = validateBanner({ titleEn: ' Give blood ', bodyEn: 'Body', titleUr: 'خون دیں', priority: 80, startAt: '2026-12-01T00:00:00Z', endAt: '2026-12-31T00:00:00Z' });
  assert.ok(typeof ok !== 'string');
  if (typeof ok !== 'string') {
    assert.equal(ok.titleEn, 'Give blood');
    assert.equal(ok.active, true);
    assert.equal(ok.imageUrl, null);
  }
  assert.equal(typeof validateBanner({ titleEn: '', bodyEn: 'b' }), 'string');
  assert.equal(typeof validateBanner({ titleEn: 't', bodyEn: 'b', priority: 101 }), 'string');
  assert.equal(typeof validateBanner({ titleEn: 't', bodyEn: 'b', priority: 1.5 }), 'string');
  assert.equal(typeof validateBanner({ titleEn: 't', bodyEn: 'b', imageUrl: 'http://x' }), 'string');
  assert.equal(typeof validateBanner({ titleEn: 't', bodyEn: 'b', startAt: '2026-12-02', endAt: '2026-12-01' }), 'string');
  assert.equal(typeof validateBanner({ titleEn: 't', bodyEn: 'b', evil: 1 }), 'string');
  assert.equal(typeof validateBanner(null), 'string');
});

test('isBannerLive + event key', () => {
  const n = NOW.getTime();
  assert.equal(isBannerLive({ active: true }, n), true);
  assert.equal(isBannerLive({ active: false }, n), false);
  assert.equal(isBannerLive({ active: true, startAtMs: n + 1 }, n), false);
  assert.equal(isBannerLive({ active: true, endAtMs: n }, n), false);
  assert.equal(bannerEventKey('u1', 'view', NOW), 'u1_20261204_view');
});

test('broadcast audience', () => {
  assert.equal(audienceMatches({ isDonor: true }, 'donors'), true);
  assert.equal(audienceMatches({ isDonor: false, isReceiver: true }, 'donors'), false);
  assert.equal(audienceMatches({ isReceiver: true }, 'receivers'), true);
  assert.equal(audienceMatches({}, 'all'), true);
  assert.equal(audienceMatches({ accountStatus: 'suspended' }, 'all'), false);
});

test('verification rules', () => {
  assert.deepEqual(
    [verificationOutcome('approve').userStatus, verificationOutcome('reject').userStatus, verificationOutcome('more_info_needed').userStatus],
    ['verified', 'rejected', 'unverified'],
  );
  assert.equal(canSubmitVerification('unverified'), true);
  assert.equal(canSubmitVerification('rejected'), true);
  assert.equal(canSubmitVerification('revoked'), true);
  assert.equal(canSubmitVerification('pending'), false);
  assert.equal(canSubmitVerification('verified'), false);
  assert.equal(isOwnEvidencePath('verification/u1/cnic.jpg', 'u1'), true);
  assert.equal(isOwnEvidencePath('verification/u2/cnic.jpg', 'u1'), false);
  assert.equal(isOwnEvidencePath('verification/u1/../x.jpg', 'u1'), false);
  assert.equal(isOwnEvidencePath('verification/u1/a/b.jpg', 'u1'), false);
  assert.equal(isOwnEvidencePath('users/u1/profile/a.jpg', 'u1'), false);
  assert.equal(isOwnEvidencePath('verification/u1/.hidden', 'u1'), false);
});

test('admin request action status', () => {
  assert.equal(statusForAdminAction('close'), 'fulfilled');
  assert.equal(statusForAdminAction('cancel'), 'cancelled');
});
