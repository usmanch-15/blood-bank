/// Reward tiers: Bronze 0, Silver 1000, Gold 3000, Platinum 5000 points.
enum RewardTier {
  bronze('bronze', 'Bronze', 0),
  silver('silver', 'Silver', 1000),
  gold('gold', 'Gold', 3000),
  platinum('platinum', 'Platinum', 5000);

  const RewardTier(this.value, this.label, this.minPoints);

  final String value;
  final String label;
  final int minPoints;

  /// Next tier, or null for the top tier.
  RewardTier? get next =>
      index + 1 < RewardTier.values.length ? RewardTier.values[index + 1] : null;

  static RewardTier forPoints(int points) {
    var tier = bronze;
    for (final t in values) {
      if (points >= t.minPoints) tier = t;
    }
    return tier;
  }

  static RewardTier parse(Object? raw) {
    final s = (raw ?? '').toString().trim().toLowerCase();
    for (final t in values) {
      if (t.value == s) return t;
    }
    return bronze;
  }
}

/// Progress from the current tier towards the next one.
class TierProgress {
  final int points;
  final RewardTier tier;
  final RewardTier? nextTier;

  /// Points still needed to reach [nextTier] (0 at the top tier).
  final int pointsToNext;

  /// 0.0–1.0 within the current tier band (1.0 at the top tier).
  final double fraction;

  const TierProgress._(
      this.points, this.tier, this.nextTier, this.pointsToNext, this.fraction);

  factory TierProgress.forPoints(int points) {
    final p = points < 0 ? 0 : points;
    final tier = RewardTier.forPoints(p);
    final next = tier.next;
    if (next == null) return TierProgress._(p, tier, null, 0, 1.0);
    final band = next.minPoints - tier.minPoints;
    final into = p - tier.minPoints;
    return TierProgress._(p, tier, next, next.minPoints - p, into / band);
  }
}
