import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodbank/models/user_model.dart';

void main() {
  group('UserModel.fromFirestore rewardPoints', () {
    test('parses integer, double, and numeric string values', () {
      final createdAt = Timestamp.fromDate(DateTime(2026, 10, 30));

      expect(
        UserModel.fromFirestore({
          'rewardPoints': 7,
          'createdAt': createdAt,
        }, 'integer-user').rewardPoints,
        7,
      );
      expect(
        UserModel.fromFirestore({
          'rewardPoints': 7.9,
          'createdAt': createdAt,
        }, 'double-user').rewardPoints,
        7,
      );
      expect(
        UserModel.fromFirestore({
          'rewardPoints': '12',
          'createdAt': createdAt,
        }, 'string-user').rewardPoints,
        12,
      );
    });

    test('defaults missing or invalid values to zero', () {
      final admin = UserModel.fromFirestore({
        'email': 'admin@example.com',
        'role': 'admin',
        'status': 'approved',
      }, 'admin-user');
      final invalid = UserModel.fromFirestore({
        'rewardPoints': 'not-a-number',
      }, 'invalid-user');

      expect(admin.rewardPoints, 0);
      expect(invalid.rewardPoints, 0);
    });
  });
}
