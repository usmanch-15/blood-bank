enum RewardTier {
  bronze('bronze', 'Bronze', 0),
  silver('silver', 'Silver', 1000),
  gold('gold', 'Gold', 3000),
  platinum('platinum', 'Platinum', 5000);

  const RewardTier(this.value, this.label, this.minPoints);

  final String value;
  final String label;
  final int minPoints;

  RewardTier? get next => index + 1 < values.length ? values[index + 1] : null;

  static RewardTier forPoints(int points) {
    var tier = bronze;
    for (final candidate in values) {
      if (points >= candidate.minPoints) tier = candidate;
    }
    return tier;
  }

  static RewardTier parse(Object? raw) {
    final normalized = (raw ?? '').toString().trim().toLowerCase();
    for (final tier in values) {
      if (tier.value == normalized) return tier;
    }
    return bronze;
  }
}

class TierProgress {
  const TierProgress._(
    this.points,
    this.tier,
    this.nextTier,
    this.pointsToNext,
    this.fraction,
  );

  final int points;
  final RewardTier tier;
  final RewardTier? nextTier;
  final int pointsToNext;
  final double fraction;

  factory TierProgress.forPoints(int points) {
    final normalizedPoints = points < 0 ? 0 : points;
    final tier = RewardTier.forPoints(normalizedPoints);
    final nextTier = tier.next;
    if (nextTier == null) {
      return TierProgress._(normalizedPoints, tier, null, 0, 1);
    }

    final bandSize = nextTier.minPoints - tier.minPoints;
    final pointsInBand = normalizedPoints - tier.minPoints;
    return TierProgress._(
      normalizedPoints,
      tier,
      nextTier,
      nextTier.minPoints - normalizedPoints,
      pointsInBand / bandSize,
    );
  }
}
