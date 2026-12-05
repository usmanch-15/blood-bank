import 'package:bloodbank/utils/blood_compatibility.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Contract table: patient <- donors.
  const receiveFrom = <String, Set<String>>{
    'A+': {'A+', 'A-', 'O+', 'O-'},
    'A-': {'A-', 'O-'},
    'B+': {'B+', 'B-', 'O+', 'O-'},
    'B-': {'B-', 'O-'},
    'AB+': {'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'},
    'AB-': {'A-', 'B-', 'AB-', 'O-'},
    'O+': {'O+', 'O-'},
    'O-': {'O-'},
  };
  const groups = BloodCompatibility.bloodGroups;

  group('isCompatible: all 8 x 8 pairs', () {
    for (final donor in groups) {
      for (final patient in groups) {
        final expected = receiveFrom[patient]!.contains(donor);
        test('$donor -> $patient is $expected', () {
          expect(
            BloodCompatibility.isCompatible(
                donorGroup: donor, patientGroup: patient),
            expected,
          );
        });
      }
    }
  });

  test('compatibleDonorGroups matches the contract for every patient group',
      () {
    for (final p in groups) {
      expect(BloodCompatibility.compatibleDonorGroups(p).toSet(),
          receiveFrom[p], reason: p);
    }
  });

  test('canDonateTo is the inverse of compatibleDonorGroups', () {
    for (final d in groups) {
      final expected = {
        for (final p in groups)
          if (receiveFrom[p]!.contains(d)) p,
      };
      expect(BloodCompatibility.canDonateTo(d).toSet(), expected, reason: d);
    }
    expect(BloodCompatibility.canDonateTo('O-').length, 8);
    expect(BloodCompatibility.canDonateTo('AB+'), ['AB+']);
  });

  test('normalize accepts common spellings and rejects junk', () {
    expect(BloodCompatibility.normalize(' ab+ '), 'AB+');
    expect(BloodCompatibility.normalize('O pos'), 'O+');
    expect(BloodCompatibility.normalize('A negative'), 'A-');
    expect(BloodCompatibility.normalize('B−'), 'B-');
    expect(BloodCompatibility.normalize('C+'), isNull);
    expect(BloodCompatibility.normalize(null), isNull);
    expect(BloodCompatibility.compatibleDonorGroups('XYZ'), isEmpty);
    expect(
        BloodCompatibility.isCompatible(donorGroup: 'O-', patientGroup: '??'),
        isFalse);
  });
}
