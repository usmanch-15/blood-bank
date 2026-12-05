import 'package:bloodbank/models/blood_request_model.dart';
import 'package:bloodbank/models/enums.dart';
import 'package:bloodbank/utils/donor_ranking.dart';
import 'package:bloodbank/utils/geo_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GeoUtils', () {
    test('Lahore <-> Karachi is about 1030 km', () {
      final d = GeoUtils.haversineKm(31.5204, 74.3587, 24.8607, 67.0011);
      expect(d, closeTo(1030, 15));
    });

    test('distance to self is 0 and symmetric', () {
      expect(GeoUtils.haversineKm(31.5, 74.3, 31.5, 74.3), 0);
      expect(GeoUtils.haversineKm(31.5, 74.3, 33.7, 73.0),
          closeTo(GeoUtils.haversineKm(33.7, 73.0, 31.5, 74.3), 1e-9));
    });

    test('roundCoordinate rounds to 2 decimals for privacy', () {
      expect(GeoUtils.roundCoordinate(31.520436), 31.52);
      expect(GeoUtils.roundCoordinate(74.358749), 74.36);
      expect(GeoUtils.roundCoordinate(-0.005), anyOf(-0.01, 0.0, -0.0));
      final a = GeoUtils.approximate(31.5204, 74.3587);
      expect(a.lat, 31.52);
      expect(a.lng, 74.36);
    });

    test('isValidLatLng', () {
      expect(GeoUtils.isValidLatLng(31, 74), isTrue);
      expect(GeoUtils.isValidLatLng(null, 74), isFalse);
      expect(GeoUtils.isValidLatLng(91, 0), isFalse);
      expect(GeoUtils.isValidLatLng(0, -181), isFalse);
    });
  });

  group('DonorRanking', () {
    test('score = urgencyWeight x 100 - distanceKm', () {
      expect(DonorRanking.score(urgency: Urgency.critical, distanceKm: 10),
          390);
      expect(DonorRanking.score(urgency: Urgency.low, distanceKm: 0), 100);
    });

    test('rank sorts by score, then distance, stable', () {
      final items = [
        ('normal-near', Urgency.normal, 5.0), // 195
        ('critical-far', Urgency.critical, 150.0), // 250
        ('urgent-near', Urgency.urgent, 2.0), // 298
        ('low-0', Urgency.low, 0.0), // 100
        ('normal-near-dup', Urgency.normal, 5.0), // 195 (tie, stable)
      ];
      final ranked = DonorRanking.rank(items,
          urgencyOf: (i) => i.$2, distanceKmOf: (i) => i.$3);
      expect(ranked.map((i) => i.$1).toList(), [
        'urgent-near',
        'critical-far',
        'normal-near',
        'normal-near-dup',
        'low-0',
      ]);
    });

    test('rankRequestsForDonor filters compatibility, review, radius', () {
      final now = DateTime.utc(2026, 6, 1);
      BloodRequestModel req(String id, String group, String urgency,
              {double? lat,
              double? lng,
              String status = 'pending',
              String? review}) =>
          BloodRequestModel(
            id: id,
            requesterId: 'r',
            bloodGroup: group,
            urgency: urgency,
            hospitalLat: lat,
            hospitalLng: lng,
            status: status,
            reviewStatus: review,
            requiredBy: now.add(const Duration(days: 1)),
            createdAt: now,
          );
      // Donor in Lahore, O-.
      final requests = [
        req('near-normal', 'A+', 'normal', lat: 31.55, lng: 74.35),
        req('karachi-critical', 'B+', 'critical',
            lat: 24.86, lng: 67.0, review: 'approved'),
        req('pending-review', 'A+', 'urgent', lat: 31.5, lng: 74.3),
        req('cancelled', 'A+', 'normal',
            lat: 31.5, lng: 74.3, status: 'cancelled'),
        req('no-location', 'O+', 'low'),
      ];
      final out = rankRequestsForDonor(requests,
          donorBloodGroup: 'O-',
          donorLat: 31.52,
          donorLng: 74.36,
          radiusKm: 50,
          now: now);
      expect(out.map((r) => r.request.id).toList(),
          ['near-normal', 'no-location']);
      expect(out.first.distanceKm, lessThan(5));
      expect(out.last.distanceKm, isNull);

      final wide = rankRequestsForDonor(requests,
          donorBloodGroup: 'O-',
          donorLat: 31.52,
          donorLng: 74.36,
          radiusKm: 1500,
          now: now);
      // critical in Karachi: 400 - ~1030 = ~-630; near normal: ~197;
      // no-location low: 100 - 1000 = -900.
      expect(wide.map((r) => r.request.id).toList(),
          ['near-normal', 'karachi-critical', 'no-location']);

      // AB+ donor can only give to AB+ -> nothing.
      expect(
          rankRequestsForDonor(requests, donorBloodGroup: 'AB+', now: now),
          isEmpty);
    });
  });
}
