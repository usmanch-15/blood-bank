import 'package:bloodbank/models/reward_model.dart';
import 'package:bloodbank/utils/reward_tiers.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tier thresholds map points to the expected tier', () {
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

  test('progress reports points remaining and fraction within each tier', () {
    final bronze = TierProgress.forPoints(500);
    expect(bronze.tier, RewardTier.bronze);
    expect(bronze.nextTier, RewardTier.silver);
    expect(bronze.pointsToNext, 500);
    expect(bronze.fraction, closeTo(0.5, 1e-9));

    final gold = TierProgress.forPoints(4000);
    expect(gold.tier, RewardTier.gold);
    expect(gold.pointsToNext, 1000);
    expect(gold.fraction, closeTo(0.5, 1e-9));

    final platinum = TierProgress.forPoints(7000);
    expect(platinum.tier, RewardTier.platinum);
    expect(platinum.nextTier, isNull);
    expect(platinum.pointsToNext, 0);
    expect(platinum.fraction, 1);
  });

  test('reward model derives tier from points', () {
    expect(RewardModel.getTierFromPoints(1000), 'silver');
    expect(RewardModel.getTierFromPoints(3050), 'gold');
  });
}
