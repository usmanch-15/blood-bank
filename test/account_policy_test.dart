import 'package:flutter_test/flutter_test.dart';
import 'package:bloodbank/utils/account_policy.dart';
import 'package:bloodbank/utils/validators.dart';
import 'package:bloodbank/utils/location_helper.dart';
import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/models/blood_request_model.dart';
import 'package:bloodbank/models/donor_model.dart';
import 'package:bloodbank/services/push_navigation_service.dart';
import 'package:flutter/material.dart';

void main() {
  test(
    'session policy rejects missing, deleted, suspended and unknown accounts',
    () {
      expect(AccountPolicy.isActive(null), isFalse);
      for (final status in [
        'pending',
        'deleted',
        'suspended',
        'rejected',
        'unknown',
      ]) {
        expect(
          AccountPolicy.isActive({'role': 'donor', 'status': status}),
          isFalse,
        );
      }
      expect(
        AccountPolicy.isActive({'role': 'donor', 'status': 'approved'}),
        isTrue,
      );
      expect(
        AccountPolicy.isActive({'role': 'unknown', 'status': 'approved'}),
        isFalse,
      );
    },
  );
  test('mode switching never grants admin and routing shares one policy', () {
    expect(AccountPolicy.canSwitchMode('donor', 'receiver'), isTrue);
    expect(AccountPolicy.canSwitchMode('receiver', 'donor'), isTrue);
    expect(AccountPolicy.canSwitchMode('donor', 'admin'), isFalse);
    expect(AccountPolicy.canSwitchMode('admin', 'donor'), isFalse);
    expect(AccountPolicy.route({'role': 'admin'}), '/admin/dashboard');
    expect(AccountPolicy.route({'role': 'donor'}), '/role-select');
    expect(AccountPolicy.route({'role': 'receiver'}), '/role-select');
  });
  test('Pakistani phone formats normalize consistently', () {
    for (final value in ['0300 1234567', '+92 300-1234567']) {
      expect(AppValidators.normalizePhone(value), '+923001234567');
      expect(AppValidators.validatePhone(value), isNull);
    }
    // Bare 92/0092 prefixes are normalized for storage but are not accepted
    // as input: the app accepts the two real user-facing forms, local 03xx
    // and international +92 3xx.
    expect(AppValidators.validatePhone('923001234567'), isNotNull);
    expect(AppValidators.validatePhone('00923001234567'), isNotNull);
    expect(AppValidators.validatePhone('12345678901'), isNotNull);
  });
  test(
    'Unicode and apostrophes accepted; blank and overlong names rejected',
    () {
      expect(AppValidators.validateHospitalName('شفا ہسپتال'), isNull);
      expect(AppValidators.validateHospitalName("Children's Hospital"), isNull);
      expect(AppValidators.validateHospitalName('<script>'), isNotNull);
      expect(AppValidators.validateName('   '), isNotNull);
      expect(AppValidators.validateName('a' * 101), isNotNull);
    },
  );
  test('location rounding and 15 to 30 km expansion boundaries', () {
    expect(LocationHelper.roundForPrivacy(31.123456), 31.12);
    final distance = LocationHelper.calculateDistance(31, 74, 31.18, 74);
    expect(distance, greaterThan(15));
    expect(distance, lessThan(30));
  });
  test('request model preserves cancellation and quantities', () {
    final request = BloodRequestModel(
      id: 'r',
      requesterId: 'u',
      bloodGroup: 'O+',
      hospitalName: 'Hospital',
      location: 'City',
      quantity: 3,
      createdAt: DateTime(2026),
    );
    expect(request.toFirestore()['quantity'], 3);
    expect(request.copyWith(status: 'cancelled').status, 'cancelled');
    expect(request.status, 'pending');
  });
  test('DonorModel safely parses string and null rewardPoints', () {
    final fromString = DonorModel.fromFirestore({
      'name': 'Ali',
      'role': 'donor',
      'rewardPoints': '15',
      'bloodGroup': 'O+',
    }, 'd1');
    final fromNull = DonorModel.fromFirestore({
      'name': 'Sara',
      'role': 'donor',
      'bloodGroup': 'A+',
    }, 'd2');
    expect(fromString.rewardPoints, 15);
    expect(fromNull.rewardPoints, 0);
  });
  test('PushNavigationService parses accepted notification IDs safely', () {
    final valid = PushNavigationService.parseAcceptedNotification(
      'accepted_req123_donor456',
      'req123',
    );
    expect(valid?.requestId, 'req123');
    expect(valid?.donorId, 'donor456');
    expect(valid?.conversationId, 'req123_donor456');
    expect(
      PushNavigationService.parseAcceptedNotification('other_1', 'req123'),
      isNull,
    );
    expect(
      PushNavigationService.parseAcceptedNotification(
        'accepted_req123_',
        'req123',
      ),
      isNull,
    );
  });
  test('English localization strings use clean UTF-8 punctuation', () {
    final l10n = AppLocalizations(const Locale('en'));
    expect(l10n.donorApproximateDistance('10.5'), 'Approximately 10.5 km • Available');
    expect(l10n.queuing, 'Queuing…');
    expect(l10n.callConnecting, 'Connecting…');
  });
}
