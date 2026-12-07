import 'package:bloodbank/models/commitment_model.dart';
import 'package:bloodbank/models/enums.dart';
import 'package:bloodbank/models/notification_model.dart';
import 'package:bloodbank/screens/donor/donor_logic.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeServerDate', () {
    test('converts callable timestamp maps', () {
      final t = normalizeServerDate({'_seconds': 1700000000, '_nanoseconds': 0});
      expect(t, isA<Timestamp>());
      expect((t as Timestamp).seconds, 1700000000);
      final t2 = normalizeServerDate({'seconds': 5, 'nanoseconds': 7});
      expect((t2 as Timestamp).nanoseconds, 7);
    });
    test('passes strings and ints through', () {
      expect(normalizeServerDate('2026-01-01T00:00:00Z'), '2026-01-01T00:00:00Z');
      expect(normalizeServerDate(42), 42);
      expect(normalizeServerDate(null), isNull);
      expect(normalizeServerDate({'foo': 1}), isNull);
    });
  });

  group('DiscoveredRequest.fromMap', () {
    test('parses id, distance and server dates', () {
      final d = DiscoveredRequest.fromMap({
        'id': 'req1',
        'bloodGroup': 'O+',
        'urgency': 'critical',
        'unitsNeeded': 3,
        'unitsFulfilled': 1,
        'hospitalName': 'Mayo',
        'hospitalLat': 31.56,
        'hospitalLng': 74.31,
        'requiredBy': {'_seconds': 1900000000, '_nanoseconds': 0},
        'createdAt': '2026-12-01T10:00:00Z',
        'distanceKm': 3.25,
      });
      expect(d.request.id, 'req1');
      expect(d.distanceKm, 3.25);
      expect(d.request.urgencyLevel, Urgency.critical);
      expect(d.request.unitsRemaining, 2);
      expect(d.request.requiredBy.toUtc().millisecondsSinceEpoch,
          1900000000 * 1000);
      expect(d.request.hasHospitalLocation, isTrue);
    });
    test('tolerates missing distance and requestId key', () {
      final d = DiscoveredRequest.fromMap({'requestId': 'x', 'bloodGroup': 'A-'});
      expect(d.request.id, 'x');
      expect(d.distanceKm, isNull);
      expect(d.hospitalCity, isNull);
    });
    test('redacted preview: drops patient/requester details, keeps city', () {
      final d = DiscoveredRequest.fromMap({
        'id': 'r2',
        'bloodGroup': 'B+',
        'hospitalName': 'Mayo',
        'hospitalCity': 'Lahore',
        'unitsRemaining': 1,
        'isSos': true,
        // A stale or modified server must not leak these into the UI.
        'patientName': 'Ali',
        'patientAge': 40,
        'patientGender': 'Male',
        'notes': 'ward 3',
        'hospitalAddress': 'Jail Road',
        'requesterName': 'Ayesha',
        'requesterId': 'u1',
      });
      expect(d.hospitalCity, 'Lahore');
      expect(d.request.isSos, isTrue);
      expect(d.request.patientName, isEmpty);
      expect(d.request.patientAge, 0);
      expect(d.request.patientGender, isEmpty);
      expect(d.request.notes, isNull);
      expect(d.request.hospitalAddress, isEmpty);
      expect(d.request.requesterName, isEmpty);
      expect(d.request.requesterId, isEmpty);
    });
  });

  test('formatDistance', () {
    expect(formatDistance(null), '');
    expect(formatDistance(0.4), '<1 km away');
    expect(formatDistance(3.26), '3.3 km away');
    expect(formatDistance(42.6), '43 km away');
  });

  test('commitment step and labels cover every status', () {
    for (final s in CommitmentStatus.values) {
      expect(commitmentStatusLabel(s), isNotEmpty);
      expect(commitmentNextStep(s), isNotEmpty);
    }
    expect(commitmentStep(CommitmentStatus.accepted), 0);
    expect(commitmentStep(CommitmentStatus.awaitingConfirmation), 2);
    expect(commitmentStep(CommitmentStatus.completed), 3);
    expect(commitmentStep(CommitmentStatus.withdrawn), -1);
  });

  test('activeCommitment picks the first active one', () {
    CommitmentModel c(String id, String status) =>
        CommitmentModel(requestId: id, donorId: 'd', status: status);
    expect(activeCommitment([]), isNull);
    expect(activeCommitment([c('a', 'completed'), c('b', 'released')]), isNull);
    expect(
        activeCommitment([c('a', 'completed'), c('b', 'agreed'), c('c', 'accepted')])
            ?.requestId,
        'b');
  });

  test('greeting and first name', () {
    expect(greetingFor(DateTime(2026, 1, 1, 8)), 'Good morning');
    expect(greetingFor(DateTime(2026, 1, 1, 13)), 'Good afternoon');
    expect(greetingFor(DateTime(2026, 1, 1, 20)), 'Good evening');
    expect(firstName('  Ali   Khan '), 'Ali');
    expect(firstName(''), 'there');
  });

  test('unreadCount', () {
    NotificationModel n(bool read) => NotificationModel(
        id: 'x', userId: 'u', title: 't', body: 'b', type: 'system', read: read);
    expect(unreadCount([n(true), n(false), n(false)]), 2);
  });

  group('avatar validation', () {
    test('content type by extension', () {
      expect(avatarContentType('a.JPG'), 'image/jpeg');
      expect(avatarContentType('a.png'), 'image/png');
      expect(avatarContentType('a.gif'), isNull);
    });
    test('size limit is below 5 MB', () {
      expect(validateAvatar(bytes: 1000, fileName: 'a.jpg'), isNull);
      expect(validateAvatar(bytes: maxAvatarBytes, fileName: 'a.jpg'), isNotNull);
      expect(validateAvatar(bytes: 0, fileName: 'a.jpg'), isNotNull);
      expect(validateAvatar(bytes: 10, fileName: 'a.pdf'), isNotNull);
    });
  });

  test('trimmedChanged', () {
    expect(trimmedChanged(' a ', 'a'), isFalse);
    expect(trimmedChanged(null, ''), isFalse);
    expect(trimmedChanged('a', 'b'), isTrue);
  });

  test('discovery filters match the contract', () {
    expect(discoveryRadiiKm.first, 5);
    expect(discoveryRadiiKm.last, 1000);
    expect(discoveryRadiiKm, [5, 10, 25, 50, 100, 250, 500, 1000]);
    expect(discoveryUrgencyFilters['All'], isNull);
    expect(discoveryUrgencyFilters.values.whereType<String>(),
        everyElement(isIn(Urgency.values.map((u) => u.value))));
  });
}
