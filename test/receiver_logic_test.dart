import 'package:bloodbank/models/blood_request_model.dart';
import 'package:bloodbank/models/enums.dart';
import 'package:bloodbank/screens/maps/nearby_donors_map_screen.dart';
import 'package:bloodbank/screens/receiver/receiver_logic.dart';
import 'package:bloodbank/screens/requests/request_tracking_logic.dart';
import 'package:flutter_test/flutter_test.dart';

BloodRequestModel _req({
  String status = 'pending',
  String urgency = 'normal',
  String? review,
  int units = 2,
  int fulfilled = 0,
  DateTime? requiredBy,
}) =>
    BloodRequestModel(
      id: 'r1',
      requesterId: 'u1',
      bloodGroup: 'A+',
      urgency: urgency,
      status: status,
      reviewStatus: review,
      unitsNeeded: units,
      unitsFulfilled: fulfilled,
      requiredBy: requiredBy ?? DateTime.now().add(const Duration(hours: 5)),
    );

void main() {
  group('RequestFormRules', () {
    test('patient name', () {
      expect(RequestFormRules.validatePatientName(''), isNotNull);
      expect(RequestFormRules.validatePatientName(' A '), isNotNull);
      expect(RequestFormRules.validatePatientName('Ali Khan'), isNull);
    });

    test('age must be a whole number 0–120', () {
      expect(RequestFormRules.validateAge(''), isNotNull);
      expect(RequestFormRules.validateAge('abc'), isNotNull);
      expect(RequestFormRules.validateAge('12.5'), isNotNull);
      expect(RequestFormRules.validateAge('-1'), isNotNull);
      expect(RequestFormRules.validateAge('121'), isNotNull);
      expect(RequestFormRules.validateAge('0'), isNull);
      expect(RequestFormRules.validateAge(' 35 '), isNull);
    });

    test('units 1–10 and clamping', () {
      expect(RequestFormRules.validateUnits(0), isNotNull);
      expect(RequestFormRules.validateUnits(11), isNotNull);
      expect(RequestFormRules.validateUnits(1), isNull);
      expect(RequestFormRules.validateUnits(10), isNull);
      expect(RequestFormRules.clampUnits(0), 1);
      expect(RequestFormRules.clampUnits(42), 10);
    });

    test('required-by must be in the future', () {
      final now = DateTime(2026, 1, 1, 12);
      expect(RequestFormRules.validateRequiredBy(null, now: now), isNotNull);
      expect(RequestFormRules.validateRequiredBy(now, now: now), isNotNull);
      expect(
          RequestFormRules.validateRequiredBy(
              now.subtract(const Duration(hours: 1)),
              now: now),
          isNotNull);
      expect(
          RequestFormRules.validateRequiredBy(
              now.add(const Duration(hours: 1)),
              now: now),
          isNull);
    });

    test('default deadline is ~24 h ahead on the hour', () {
      final d = RequestFormRules.defaultRequiredBy(now: DateTime(2026, 1, 1, 10, 15));
      expect(d, DateTime(2026, 1, 2, 11));
      expect(RequestFormRules.validateRequiredBy(d, now: DateTime(2026, 1, 1, 10, 15)), isNull);
    });

    test('notes length', () {
      expect(RequestFormRules.validateNotes(null), isNull);
      expect(RequestFormRules.validateNotes('x' * 501), isNotNull);
    });
  });

  group('SOS helpers', () {
    test('rate-limit error is explained', () {
      expect(sosErrorMessage('resource-exhausted', 'x'), contains('3 SOS'));
      expect(sosErrorMessage('invalid-argument', 'Bad group'), 'Bad group');
      expect(sosErrorMessage('unavailable', ''), contains('1122'));
    });

    test('radius stage accepts km or index', () {
      expect(sosCurrentRadiusKm(null), 5);
      expect(sosCurrentRadiusKm(10), 10);
      expect(sosCurrentRadiusKm(25.0), 25);
      expect(sosCurrentRadiusKm(0), 5);
      expect(sosCurrentRadiusKm(3), 50);
      expect(sosCurrentRadiusKm(30), 25);
    });
  });

  group('CountdownController', () {
    testWidgets('fires once after 10 s', (tester) async {
      final c = CountdownController(seconds: 10);
      var fired = 0;
      c.start(() => fired++);
      expect(c.isRunning, isTrue);
      expect(c.remaining, 10);
      await tester.pump(const Duration(seconds: 9));
      expect(c.remaining, 1);
      expect(fired, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(fired, 1);
      expect(c.isRunning, isFalse);
      await tester.pump(const Duration(seconds: 5));
      expect(fired, 1);
      c.dispose();
    });

    testWidgets('cancel really stops it', (tester) async {
      final c = CountdownController(seconds: 10);
      var fired = 0;
      c.start(() => fired++);
      await tester.pump(const Duration(seconds: 4));
      c.cancel();
      expect(c.isRunning, isFalse);
      await tester.pump(const Duration(seconds: 20));
      expect(fired, 0);
      // Restart after cancel counts from the full duration again.
      c.start(() => fired++);
      expect(c.remaining, 10);
      await tester.pump(const Duration(seconds: 10));
      expect(fired, 1);
      c.dispose();
    });

    testWidgets('dispose mid-countdown never fires', (tester) async {
      final c = CountdownController(seconds: 3);
      var fired = 0;
      c.start(() => fired++);
      await tester.pump(const Duration(seconds: 1));
      c.dispose();
      await tester.pump(const Duration(seconds: 5));
      expect(fired, 0);
    });
  });

  group('request tracking logic', () {
    test('donor actions follow the commitment lifecycle', () {
      expect(donorActionsFor(null, requestOpen: true), [DonorAction.accept]);
      expect(donorActionsFor(null, requestOpen: false), isEmpty);
      expect(donorActionsFor(CommitmentStatus.accepted, requestOpen: true),
          [DonorAction.agree, DonorAction.withdraw]);
      expect(donorActionsFor(CommitmentStatus.agreed, requestOpen: true),
          [DonorAction.ready, DonorAction.withdraw]);
      expect(donorActionsFor(CommitmentStatus.awaitingConfirmation, requestOpen: true),
          [DonorAction.withdraw]);
      expect(donorActionsFor(CommitmentStatus.completed, requestOpen: true), isEmpty);
      expect(donorActionsFor(CommitmentStatus.released, requestOpen: true),
          [DonorAction.accept]);
    });

    test('contact visible only once committed', () {
      expect(donorCanSeeContact(null), isFalse);
      expect(donorCanSeeContact(CommitmentStatus.withdrawn), isFalse);
      expect(donorCanSeeContact(CommitmentStatus.accepted), isTrue);
      expect(donorCanSeeContact(CommitmentStatus.completed), isTrue);
    });

    test('requester actions', () {
      expect(canConfirmReceived(CommitmentStatus.awaitingConfirmation), isTrue);
      expect(canConfirmReceived(CommitmentStatus.agreed), isFalse);
      expect(canReleaseDonor(CommitmentStatus.accepted), isTrue);
      expect(canReleaseDonor(CommitmentStatus.completed), isFalse);
      expect(canCancelRequest(_req()), isTrue);
      expect(canCancelRequest(_req(status: 'fulfilled')), isFalse);
    });

    test('expiry and accepting donors', () {
      final past = DateTime.now().subtract(const Duration(minutes: 1));
      expect(isRequestExpired(_req(requiredBy: past)), isTrue);
      expect(isRequestExpired(_req(status: 'expired')), isTrue);
      expect(isRequestExpired(_req(status: 'fulfilled', requiredBy: past)), isFalse);
      expect(isAcceptingDonors(_req()), isTrue);
      expect(isAcceptingDonors(_req(urgency: 'critical')), isFalse,
          reason: 'critical requests start in pending_review');
      expect(isAcceptingDonors(_req(urgency: 'critical', review: 'approved')), isTrue);
      expect(isAcceptingDonors(_req(units: 2, fulfilled: 2, status: 'partially_fulfilled')), isFalse);
    });

    test('review banner only when gated', () {
      expect(reviewBannerText(ReviewStatus.pendingReview), isNotNull);
      expect(reviewBannerText(ReviewStatus.notRequired), isNull);
      expect(reviewBannerText(ReviewStatus.approved), isNull);
    });
  });

  group('NearbyDonor', () {
    test('rounds location to 2 decimals and labels distance', () {
      final d = NearbyDonor.fromMap({
        'uid': 'd1',
        'name': 'Sara',
        'bloodGroup': 'O-',
        'approxLat': 31.520412,
        'approxLng': 74.358789,
        'distanceKm': 3.2,
        'verified': true,
      });
      expect(d.point!.latitude, 31.52);
      expect(d.point!.longitude, 74.36);
      expect(d.distanceLabel, '~4 km away');
      expect(d.verified, isTrue);
    });

    test('missing location is tolerated', () {
      final d = NearbyDonor.fromMap({'uid': 'd2', 'distanceKm': 0.4});
      expect(d.point, isNull);
      expect(d.distanceLabel, 'Less than 1 km away');
    });

    test('zoom shrinks as radius grows', () {
      expect(zoomForRadiusKm(5), greaterThan(zoomForRadiusKm(50)));
      for (var i = 1; i < donorSearchRadiiKm.length; i++) {
        expect(zoomForRadiusKm(donorSearchRadiiKm[i]),
            lessThan(zoomForRadiusKm(donorSearchRadiiKm[i - 1])));
      }
    });

    test('map radius chips run 5 km to 1,000 km', () {
      expect(donorSearchRadiiKm.first, 5);
      expect(donorSearchRadiiKm.last, 1000);
    });
  });

  group('newClientId (SOS attempt id)', () {
    test('valid callable id, unique per call', () {
      final a = newClientId();
      final b = newClientId();
      expect(a, matches(RegExp(r'^[A-Za-z0-9]{20}$')));
      expect(a, isNot(b));
    });
  });

  group('activeSosRequests', () {
    BloodRequestModel sos(String id, String status, {bool isSos = true, int day = 1}) =>
        BloodRequestModel(
          id: id,
          requesterId: 'u1',
          bloodGroup: 'A+',
          status: status,
          isSos: isSos,
          createdAt: DateTime(2026, 1, day),
          requiredBy: DateTime.now().add(const Duration(hours: 5)),
        );
    test('open SOS requests only, newest first', () {
      final out = activeSosRequests([
        sos('a', 'pending', day: 1),
        sos('b', 'accepted', day: 3),
        sos('c', 'cancelled'),
        sos('d', 'fulfilled'),
        sos('e', 'pending', isSos: false),
      ]);
      expect(out.map((r) => r.id), ['b', 'a']);
    });
  });
}
