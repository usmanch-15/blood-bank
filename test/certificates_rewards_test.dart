import 'package:flutter_test/flutter_test.dart';

import 'package:bloodbank/models/donation_model.dart';
import 'package:bloodbank/models/reward_item_model.dart';
import 'package:bloodbank/models/user_model.dart';
import 'package:bloodbank/services/certificate_service.dart';
import 'package:bloodbank/services/rewards_service.dart';
import 'package:bloodbank/utils/reward_tiers.dart';

DonationModel donation({String status = 'completed', Map<String, dynamic> extra = const {}}) =>
    DonationModel.fromMap({
      'donorId': 'don1',
      'requesterId': 'req1',
      'requestId': 'r1',
      'donorName': 'Ali Khan',
      'bloodGroup': 'O+',
      'hospitalName': 'Mayo Hospital',
      'donationDate': DateTime(2026, 11, 30, 10),
      'pointsEarned': 50,
      'status': status,
      ...extra,
    }, 'r1_don1');

void main() {
  group('certificate content', () {
    test('QR data is exactly BLOODBANK-CERT:<donationId>', () {
      final c = CertificateContent.fromDonation(donation(), donorName: 'ignored');
      expect(c.qrData, 'BLOODBANK-CERT:r1_don1');
      expect(c.appName, 'Blood Connect');
      expect(c.title, 'Donation Acknowledgement');
      expect(c.donorName, 'Ali Khan');
      expect(c.bloodGroup, 'O+');
      expect(c.hospitalName, 'Mayo Hospital');
      expect(c.dateText, '30 November 2026');
      expect(c.points, 50);
      expect(c.disclaimer, contains('not a medical record'));
      expect(c.fileName, 'blood-connect-certificate-r1_don1.pdf');
      expect(c.rows.map((r) => r.$1), containsAll(['Donor', 'Blood group', 'Donation date', 'Hospital', 'Points earned', 'Donation ID']));
    });

    test('falls back to the given donor name', () {
      final d = DonationModel.fromMap({...donation().toMap(), 'donorName': ''}, 'x_y');
      expect(CertificateContent.fromDonation(d, donorName: 'Sara').donorName, 'Sara');
      expect(CertificateContent.fromDonation(d, donorName: ' ').donorName, 'Blood donor');
    });

    test('only completed donations have certificates', () {
      for (final s in ['disputed', 'cancelled', 'accepted']) {
        final d = donation(status: s);
        expect(CertificateContent.isEligible(d), isFalse, reason: s);
        expect(() => CertificateContent.fromDonation(d, donorName: 'x'), throwsArgumentError);
      }
    });

    test('parseCertificateCode', () {
      expect(parseCertificateCode('BLOODBANK-CERT:r1_don1'), 'r1_don1');
      expect(parseCertificateCode('  bloodbank-cert: r1_don1 '), 'r1_don1');
      expect(parseCertificateCode('r1_don1'), 'r1_don1');
      expect(parseCertificateCode('BLOODBANK-CERT:'), isNull);
      expect(parseCertificateCode('a/b'), isNull);
      expect(parseCertificateCode(null), isNull);
    });

    test('PDF builds', () async {
      final bytes = await CertificateService()
          .buildPdf(CertificateContent.fromDonation(donation(), donorName: 'x'));
      expect(bytes.length, greaterThan(1000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });
  });

  group('donation acknowledge / dispute', () {
    test('canAcknowledge and canDispute mirror the server', () {
      final d = donation();
      expect(d.canAcknowledge('don1'), isTrue);
      expect(d.canAcknowledge('req1'), isFalse);
      expect(d.canDispute('don1'), isTrue);
      expect(d.canDispute('req1'), isTrue);
      expect(d.canDispute('stranger'), isFalse);
      final acked = donation(extra: {'acknowledgedAt': DateTime(2026, 12, 1)});
      expect(acked.canAcknowledge('don1'), isFalse);
      expect(donation(status: 'disputed').canDispute('don1'), isFalse);
      final reviewed = donation(extra: {'disputeResolvedAt': DateTime(2026, 12, 2), 'disputeOutcome': 'completed'});
      expect(reviewed.canDispute('don1'), isFalse);
      expect(reviewed.hasCertificate, isTrue);
    });

    test('dispute fields parse', () {
      final d = donation(status: 'disputed', extra: {
        'disputedBy': 'req1',
        'disputedByRole': 'requester',
        'disputeReason': 'blood_not_received',
        'disputeReportId': 'rep1',
        'pointsReversed': true,
      });
      expect(d.disputedByRole, 'requester');
      expect(d.disputeReportId, 'rep1');
      expect(d.pointsReversed, isTrue);
      expect(kDisputeReasons.keys, ['did_not_happen', 'wrong_details', 'blood_not_received', 'other']);
    });

    test('verification result never exposes private fields', () {
      final v = CertificateVerification.fromMap({
        'valid': true,
        'status': 'completed',
        'bloodGroup': 'O+',
        'donationDate': '2026-11-30T05:00:00.000Z',
        'hospitalName': 'Mayo',
        'donorFirstName': 'Ali',
      });
      expect(v.valid, isTrue);
      expect(v.donationDate, DateTime.utc(2026, 11, 30, 5));
      expect(CertificateVerification.fromMap({'valid': false, 'reason': 'disputed'}).message, contains('under review'));
    });
  });

  group('tier from lifetimePoints', () {
    test('missing lifetimePoints falls back to rewardPoints', () {
      final u = UserModel.fromMap({'name': 'a', 'rewardPoints': 1200}, 'u');
      expect(u.lifetimePoints, 1200);
      expect(TierProgress.forPoints(u.lifetimePoints).tier, RewardTier.silver);
    });

    test('redeeming lowers rewardPoints but not the tier', () {
      final u = UserModel.fromMap({'name': 'a', 'rewardPoints': 200, 'lifetimePoints': 3100}, 'u');
      expect(u.rewardPoints, 200);
      expect(u.lifetimePoints, 3100);
      expect(TierProgress.forPoints(u.lifetimePoints).tier, RewardTier.gold);
      expect(u.copyWith(name: 'b').lifetimePoints, 3100);
    });

    test('lifetimePoints is server-only (not in toMap / client update)', () {
      final u = UserModel.fromMap({'name': 'a', 'lifetimePoints': 10}, 'u');
      expect(u.toMap().containsKey('lifetimePoints'), isFalse);
      expect(u.toClientUpdateMap().containsKey('lifetimePoints'), isFalse);
    });
  });

  group('reward items', () {
    test('blocker', () {
      const item = RewardItem(id: 'i', title: 'Mug', costPoints: 500, stock: 2);
      expect(item.blocker(500), isNull);
      expect(item.blocker(450), 'Needs 50 more points');
      const out = RewardItem(id: 'i', title: 'Mug', costPoints: 1, stock: 0);
      expect(out.blocker(999), 'Out of stock');
      const off = RewardItem(id: 'i', title: 'Mug', costPoints: 1, active: false);
      expect(off.blocker(999), isNotNull);
      const unlimited = RewardItem(id: 'i', title: 'Mug', costPoints: 1);
      expect(unlimited.inStock, isTrue);
    });

    test('fromMap / payload / Urdu title', () {
      final i = RewardItem.fromMap({'title': 'Mug', 'titleUr': 'مگ', 'costPoints': 300, 'stock': null, 'active': true}, 'i1');
      expect(i.stock, isNull);
      expect(i.titleFor(urdu: true), 'مگ');
      expect(i.titleFor(urdu: false), 'Mug');
      expect(i.toPayload(), {'title': 'Mug', 'titleUr': 'مگ', 'description': '', 'costPoints': 300, 'stock': null, 'active': true});
    });

    test('redemption parse', () {
      final r = Redemption.fromMap({'userId': 'u', 'itemId': 'i', 'title': 'Mug', 'costPoints': 300, 'status': 'weird'}, 'x');
      expect(r.status, Redemption.pending);
      expect(r.isPending, isTrue);
      expect(Redemption.fromMap({'status': 'cancelled', 'refunded': true}, 'y').refunded, isTrue);
    });
  });
}
