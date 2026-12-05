import 'package:bloodbank/models/reward_model.dart';
import 'package:bloodbank/utils/reward_tiers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tier thresholds', () {
    expect(RewardTier.forPoints(0), RewardTier.bronze);
    expect(RewardTier.forPoints(999), RewardTier.bronze);
    expect(RewardTier.forPoints(1000), RewardTier.silver);
    expect(RewardTier.forPoints(2999), RewardTier.silver);
    expect(RewardTier.forPoints(3000), RewardTier.gold);
    expect(RewardTier.forPoints(4999), RewardTier.gold);
    expect(RewardTier.forPoints(5000), RewardTier.platinum);
    expect(RewardTier.forPoints(100000), RewardTier.platinum);
    expect(RewardTier.forPoints(-5), RewardTier.bronze);
  });

  test('progress to next tier', () {
    final p = TierProgress.forPoints(500);
    expect(p.tier, RewardTier.bronze);
    expect(p.nextTier, RewardTier.silver);
    expect(p.pointsToNext, 500);
    expect(p.fraction, closeTo(0.5, 1e-9));

    final g = TierProgress.forPoints(4000);
    expect(g.tier, RewardTier.gold);
    expect(g.pointsToNext, 1000);
    expect(g.fraction, closeTo(0.5, 1e-9));

    final top = TierProgress.forPoints(7000);
    expect(top.tier, RewardTier.platinum);
    expect(top.nextTier, isNull);
    expect(top.pointsToNext, 0);
    expect(top.fraction, 1.0);
  });

  test('RewardModel derives tier from points (legacy API kept)', () {
    final r = RewardModel.fromPoints(donorId: 'u', points: 3050);
    expect(r.tier, 'gold');
    expect(RewardModel.getTierFromPoints(1000), 'silver');
    expect(r.progress.pointsToNext, 1950);
  });
}
