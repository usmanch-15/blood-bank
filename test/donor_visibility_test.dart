import 'package:bloodbank/models/donor_model.dart';
import 'package:bloodbank/models/user_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Coordinate and donor visibility parsing', () {
    test('parseCoordinate accepts finite numbers and numeric strings', () {
      expect(UserModel.parseCoordinate(30.1575), 30.1575);
      expect(UserModel.parseCoordinate(71), 71.0);
      expect(UserModel.parseCoordinate('30.1575'), 30.1575);
      expect(UserModel.parseCoordinate(' 71.52 '), 71.52);
    });

    test('parseCoordinate safely rejects null, NaN, infinity, and bad text', () {
      expect(UserModel.parseCoordinate(null), isNull);
      expect(UserModel.parseCoordinate(double.nan), isNull);
      expect(UserModel.parseCoordinate(double.infinity), isNull);
      expect(UserModel.parseCoordinate('NaN'), isNull);
      expect(UserModel.parseCoordinate('not-a-coord'), isNull);
      expect(UserModel.parseCoordinate({}), isNull);
    });

    test('DonorModel.fromFirestore handles API payloads with string coords and opt-in flag', () {
      final donor = DonorModel.fromFirestore({
        'name': 'Test Donor',
        'bloodGroup': 'O+',
        'latitude': '30.16',
        'longitude': 71.52,
        'isAvailable': true,
        'locationSharingEnabled': true,
        'status': 'approved',
      }, 'donor-1');

      expect(donor.uid, 'donor-1');
      expect(donor.latitude, 30.16);
      expect(donor.longitude, 71.52);
      expect(donor.locationSharingEnabled, isTrue);
      expect(donor.isAvailable, isTrue);
    });

    test('DonorModel.fromFirestore defaults locationSharingEnabled to false', () {
      final donor = DonorModel.fromFirestore({
        'name': 'Legacy Donor',
        'bloodGroup': 'A+',
        'latitude': double.nan,
        'longitude': 'invalid',
      }, 'donor-2');

      expect(donor.latitude, isNull);
      expect(donor.longitude, isNull);
      expect(donor.locationSharingEnabled, isFalse);
    });
  });
}
