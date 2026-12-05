import 'package:bloodbank/models/enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('urgency: contract values and weights', () {
    expect(Urgency.values.map((u) => u.value),
        ['critical', 'urgent', 'normal', 'low']);
    expect(Urgency.values.map((u) => u.weight), [4, 3, 2, 1]);
  });

  test('urgency: legacy values', () {
    expect(Urgency.parse('emergency'), Urgency.critical);
    expect(Urgency.parse('life_threatening'), Urgency.critical);
    expect(Urgency.parse('Life Threatening'), Urgency.critical);
    expect(Urgency.parse('Critical'), Urgency.critical);
    expect(Urgency.parse('Urgent'), Urgency.urgent);
    expect(Urgency.parse('Normal'), Urgency.normal);
    expect(Urgency.parse('LOW'), Urgency.low);
    expect(Urgency.parse(null), Urgency.normal);
    expect(Urgency.parse('???'), Urgency.normal);
  });

  test('review gate', () {
    expect(ReviewStatus.initialFor(Urgency.critical), ReviewStatus.pendingReview);
    expect(ReviewStatus.initialFor(Urgency.urgent), ReviewStatus.pendingReview);
    expect(ReviewStatus.initialFor(Urgency.normal), ReviewStatus.notRequired);
    expect(ReviewStatus.initialFor(Urgency.low), ReviewStatus.notRequired);
    expect(ReviewStatus.approved.isVisibleToDonors, isTrue);
    expect(ReviewStatus.pendingReview.isVisibleToDonors, isFalse);
  });

  test('every enum round-trips its own values', () {
    for (final v in RequestStatus.values) {
      expect(RequestStatus.parse(v.value), v);
    }
    for (final v in ReviewStatus.values) {
      expect(ReviewStatus.parse(v.value), v);
    }
    for (final v in CommitmentStatus.values) {
      expect(CommitmentStatus.parse(v.value), v);
    }
    for (final v in DonationStatus.values) {
      expect(DonationStatus.parse(v.value), v);
    }
    for (final v in VerificationStatus.values) {
      expect(VerificationStatus.parse(v.value), v);
    }
    for (final v in UserRole.values) {
      expect(UserRole.parse(v.value), v);
    }
    for (final v in AccountStatus.values) {
      expect(AccountStatus.parse(v.value), v);
    }
  });

  test('legacy status / role values', () {
    expect(RequestStatus.parse('Fulfilled'), RequestStatus.fulfilled);
    expect(RequestStatus.parse('completed'), RequestStatus.fulfilled);
    expect(RequestStatus.parse('canceled'), RequestStatus.cancelled);
    expect(RequestStatus.parse('partially fulfilled'),
        RequestStatus.partiallyFulfilled);
    expect(RequestStatus.parse(null), RequestStatus.pending);
    expect(RequestStatus.pending.isOpen, isTrue);
    expect(RequestStatus.fulfilled.isOpen, isFalse);
    expect(UserRole.parse('donor'), UserRole.user);
    expect(UserRole.parse('receiver'), UserRole.user);
    expect(DonationStatus.parse(null), DonationStatus.completed);
    expect(CommitmentStatus.awaitingConfirmation.isActive, isTrue);
    expect(CommitmentStatus.released.isActive, isFalse);
  });
}
