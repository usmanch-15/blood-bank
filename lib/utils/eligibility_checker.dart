import '../constants/app_constants.dart';

/// 90-day donation interval, computed on UTC calendar days.
///
/// A donor who last donated on UTC day D is eligible again from UTC day
/// D + 90 (00:00 UTC). Every function takes an optional [now] so it is
/// deterministic in tests. Pure Dart.
class EligibilityChecker {
  EligibilityChecker._();

  static const int intervalDays = AppConstants.minDaysBetweenDonations;

  static DateTime _utcDay(DateTime d) {
    final u = d.toUtc();
    return DateTime.utc(u.year, u.month, u.day);
  }

  /// First UTC day on which the donor may donate again, or null if they have
  /// never donated (eligible now).
  static DateTime? nextEligibleDate(DateTime? lastDonationDate) {
    if (lastDonationDate == null) return null;
    return _utcDay(lastDonationDate).add(const Duration(days: intervalDays));
  }

  /// Whole UTC days since the last donation (null if never donated).
  static int? daysSinceLastDonation(DateTime? lastDonationDate,
      {DateTime? now}) {
    if (lastDonationDate == null) return null;
    return _utcDay(now ?? DateTime.now())
        .difference(_utcDay(lastDonationDate))
        .inDays;
  }

  static bool isEligible(DateTime? lastDonationDate, {DateTime? now}) {
    final days = daysSinceLastDonation(lastDonationDate, now: now);
    return days == null || days >= intervalDays;
  }

  /// Days left until eligible (0 when already eligible).
  static int daysUntilEligible(DateTime? lastDonationDate, {DateTime? now}) {
    final days = daysSinceLastDonation(lastDonationDate, now: now);
    if (days == null) return 0;
    final left = intervalDays - days;
    return left > 0 ? left : 0;
  }

  /// Legacy name used by existing screens.
  static bool isEligibleForDonation(DateTime? lastDonationDate,
          {DateTime? now}) =>
      isEligible(lastDonationDate, now: now);

  static String getEligibilityMessage(DateTime? lastDonationDate,
      {DateTime? now}) {
    final left = daysUntilEligible(lastDonationDate, now: now);
    if (left == 0) return 'You are eligible to donate blood!';
    return left == 1
        ? 'You can donate again in 1 day'
        : 'You can donate again in $left days';
  }
}
