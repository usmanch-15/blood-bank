import 'package:bloodbank/models/blood_request_model.dart';
import 'package:bloodbank/models/commitment_model.dart';
import 'package:bloodbank/models/donation_model.dart';
import 'package:bloodbank/models/misuse_report_model.dart';
import 'package:bloodbank/models/notification_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime.utc(2026, 5, 1, 12);
  final t1 = DateTime.utc(2026, 5, 3, 12);

  group('BloodRequestModel', () {
    BloodRequestModel sample() => BloodRequestModel(
          id: 'req1',
          requesterId: 'u1',
          requesterName: 'Usman',
          patientName: 'Ali',
          patientAge: 25,
          patientGender: 'Male',
          bloodGroup: 'O+',
          urgency: 'urgent',
          unitsNeeded: 3,
          hospitalName: 'Mayo',
          hospitalAddress: 'Lahore',
          hospitalLat: 31.57,
          hospitalLng: 74.31,
          notes: 'Surgery',
          requiredBy: t1,
          createdAt: t0,
          updatedAt: t0,
          contactPhone: '+923001234567',
        );

    test('toMap writes exactly the contract fields, no phone', () {
      final m = sample().toMap();
      expect(m.keys.toSet().difference(BloodRequestModel.firestoreFields.toSet()),
          isEmpty);
      expect(m.containsKey('contactPhone'), isFalse);
      expect(m['reviewStatus'], 'pending_review');
      expect(m['status'], 'pending');
      expect(m['unitsFulfilled'], 0);
      expect(m['isSos'], false);
      expect(m['requiredBy'], isA<Timestamp>());
    });

    test('round trip fromMap(toMap())', () {
      final a = sample();
      final b = BloodRequestModel.fromMap(a.toMap(), a.id);
      expect(b.toMap(), a.toMap());
      expect(b.requiredBy.isAtSameMomentAs(t1), isTrue);
      expect(b.unitsRemaining, 3);
      expect(b.contactPhone, isNull); // private, not in the public doc
    });

    test('constructor normalises legacy urgency/status', () {
      final r = BloodRequestModel(
          id: '',
          requesterId: 'u',
          bloodGroup: 'A+',
          urgency: 'Critical',
          status: 'Fulfilled',
          requiredBy: t1);
      expect(r.urgency, 'critical');
      expect(r.status, 'fulfilled');
      expect(r.reviewStatus, 'pending_review');
      expect(
          BloodRequestModel(
                  id: '',
                  requesterId: 'u',
                  bloodGroup: 'A+',
                  urgency: 'emergency',
                  requiredBy: t1)
              .urgency,
          'critical');
    });

    test('fromMap tolerates legacy docs and missing fields', () {
      final legacy = {
        'requesterId': 'u1',
        'requesterPhone': '03001234567',
        'bloodGroup': 'B-',
        'unitsRequired': 2,
        'location': 'Lahore',
        'latitude': 31,
        'longitude': 74.5,
        'urgency': 'emergency',
        'status': 'pending',
        'reason': 'Accident',
        'requiredBy': Timestamp.fromDate(t1),
        'createdAt': Timestamp.fromDate(t0),
        'notifiedDonors': ['x'],
      };
      final r = BloodRequestModel.fromMap(legacy, 'old');
      expect(r.unitsNeeded, 2);
      expect(r.hospitalAddress, 'Lahore');
      expect(r.hospitalLat, 31.0);
      expect(r.hospitalLng, 74.5);
      expect(r.urgency, 'critical');
      expect(r.reviewStatus, 'not_required'); // legacy docs stay visible
      expect(r.notes, 'Accident');
      expect(r.contactPhone, '03001234567');

      final empty = BloodRequestModel.fromMap({}, 'e');
      expect(empty.unitsNeeded, 1);
      expect(empty.status, 'pending');
      expect(empty.urgency, 'normal');
    });

    test('legacy constructor parameters and getters still work', () {
      // ignore: deprecated_member_use_from_same_package
      final r = BloodRequestModel(
        id: '1',
        requesterId: 'u',
        bloodGroup: 'O+',
        requiredBy: t1,
        // ignore: deprecated_member_use_from_same_package
        unitsRequired: 4,
        // ignore: deprecated_member_use_from_same_package
        contactNumber: '0300',
        // ignore: deprecated_member_use_from_same_package
        reason: 'why',
        // ignore: deprecated_member_use_from_same_package
        location: 'addr',
      );
      expect(r.unitsNeeded, 4);
      // ignore: deprecated_member_use_from_same_package
      expect(r.unitsRequired, 4);
      expect(r.contactPhone, '0300');
      expect(r.notes, 'why');
    });

    test('discoverability respects status, review and deadline', () {
      final now = DateTime.utc(2026, 5, 2);
      final ok = sample().copyWith(reviewStatus: 'approved');
      expect(ok.isDiscoverable(now: now), isTrue);
      expect(sample().isDiscoverable(now: now), isFalse); // pending_review
      expect(ok.isDiscoverable(now: DateTime.utc(2026, 6, 1)), isFalse);
      expect(ok.copyWith(status: 'cancelled').isDiscoverable(now: now),
          isFalse);
    });
  });

  group('DonationModel', () {
    test('round trip and fixed id', () {
      final d = DonationModel(
        id: DonationModel.docIdFor('req1', 'd1'),
        donorId: 'd1',
        requesterId: 'u1',
        requestId: 'req1',
        bloodGroup: 'O-',
        hospitalName: 'Mayo',
        donationDate: t0,
      );
      expect(d.id, 'req1_d1');
      expect(d.pointsEarned, 50);
      final back = DonationModel.fromMap(d.toMap(), d.id);
      expect(back.toMap(), d.toMap());
      expect(back.status, 'completed');
    });

    test('legacy doc (location, no status)', () {
      final d = DonationModel.fromMap(
          {'donorId': 'd', 'location': 'Lahore', 'donationDate': t0}, 'x');
      expect(d.hospitalName, 'Lahore');
      expect(d.status, 'completed');
      expect(d.donationDate.isAtSameMomentAs(t0), isTrue);
    });
  });

  group('CommitmentModel', () {
    test('round trip; ids default from path', () {
      final c = CommitmentModel(
          requestId: 'r',
          donorId: 'd',
          status: 'awaiting_confirmation',
          acceptedAt: t0,
          readyAt: t1);
      final back =
          CommitmentModel.fromMap(c.toMap(), requestId: 'r', donorId: 'd');
      expect(back.toMap(), c.toMap());
      expect(back.isActive, isTrue);
      final fromEmpty =
          CommitmentModel.fromMap({}, requestId: 'r2', donorId: 'd2');
      expect(fromEmpty.requestId, 'r2');
      expect(fromEmpty.donorId, 'd2');
      expect(fromEmpty.status, 'accepted');
    });
  });

  group('NotificationModel', () {
    test('round trip uses `read`, accepts legacy `isRead`', () {
      final n = NotificationModel(
          id: 'n',
          userId: 'u',
          title: 't',
          body: 'b',
          type: 'blood_request',
          data: {'requestId': 'r1'},
          createdAt: t0);
      final m = n.toMap();
      expect(m['read'], false);
      expect(NotificationModel.fromMap(m, 'n').toMap(), m);
      expect(n.relatedId, 'r1');
      final legacy = NotificationModel.fromMap(
          {'userId': 'u', 'isRead': true, 'relatedId': 'z'}, 'l');
      expect(legacy.read, isTrue);
      expect(legacy.relatedId, 'z');
      expect(n.copyWith(read: true).read, isTrue);
    });
  });

  group('MisuseReportModel', () {
    test('create map is pending and matches rules fields', () {
      final r = MisuseReportModel(
          id: 'm',
          reporterId: 'u',
          reportType: 'nonsense',
          description: 'd',
          reportedAt: t0,
          status: 'resolved');
      final m = r.toCreateMap();
      expect(m['status'], 'pending');
      expect(m['reportType'], 'other');
      final back = MisuseReportModel.fromMap(r.toMap(), 'm');
      expect(back.reportedAt.isAtSameMomentAs(t0), isTrue);
      expect(back.status, 'resolved');
    });
  });
}
