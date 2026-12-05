import 'package:bloodbank/utils/eligibility_checker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 6, 15, 10);

  DateTime daysAgo(int n) => now.subtract(Duration(days: n));

  test('never donated: eligible, no next date, 0 days left', () {
    expect(EligibilityChecker.isEligible(null, now: now), isTrue);
    expect(EligibilityChecker.nextEligibleDate(null), isNull);
    expect(EligibilityChecker.daysUntilEligible(null, now: now), 0);
  });

  test('89 days ago: not eligible, 1 day left', () {
    expect(EligibilityChecker.isEligible(daysAgo(89), now: now), isFalse);
    expect(EligibilityChecker.daysUntilEligible(daysAgo(89), now: now), 1);
    expect(EligibilityChecker.getEligibilityMessage(daysAgo(89), now: now),
        'You can donate again in 1 day');
  });

  test('90 days ago: eligible', () {
    expect(EligibilityChecker.isEligible(daysAgo(90), now: now), isTrue);
    expect(EligibilityChecker.daysUntilEligible(daysAgo(90), now: now), 0);
  });

  test('91 days ago: eligible', () {
    expect(EligibilityChecker.isEligible(daysAgo(91), now: now), isTrue);
  });

  test('yesterday: 89 days left', () {
    expect(EligibilityChecker.daysUntilEligible(daysAgo(1), now: now), 89);
  });

  test('nextEligibleDate is UTC midnight of donation day + 90', () {
    final last = DateTime.utc(2026, 1, 1, 23, 30);
    expect(EligibilityChecker.nextEligibleDate(last),
        DateTime.utc(2026, 4, 1));
  });

  test('uses UTC calendar days, not the local clock or time of day', () {
    // Donated late on UTC day D; checked early on UTC day D+90 -> eligible
    // even though fewer than 90*24h have passed.
    final last = DateTime.utc(2026, 1, 1, 23, 59);
    final checkAt = DateTime.utc(2026, 4, 1, 0, 1);
    expect(EligibilityChecker.isEligible(last, now: checkAt), isTrue);
    // One minute before UTC midnight of D+90 -> not yet.
    expect(
        EligibilityChecker.isEligible(last,
            now: DateTime.utc(2026, 3, 31, 23, 59)),
        isFalse);
  });

  test('a non-UTC DateTime for the same instant gives the same answer', () {
    final lastUtc = DateTime.utc(2026, 1, 1, 22);
    final lastLocal = lastUtc.toLocal();
    final at = DateTime.utc(2026, 3, 31, 12);
    expect(EligibilityChecker.isEligible(lastLocal, now: at.toLocal()),
        EligibilityChecker.isEligible(lastUtc, now: at));
    expect(EligibilityChecker.daysUntilEligible(lastLocal, now: at.toLocal()),
        EligibilityChecker.daysUntilEligible(lastUtc, now: at));
  });

  test('legacy isEligibleForDonation delegates to isEligible', () {
    expect(EligibilityChecker.isEligibleForDonation(daysAgo(10), now: now),
        isFalse);
  });
}
