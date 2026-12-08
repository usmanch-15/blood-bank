import 'package:bloodbank/utils/blood_compatibility.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all blood groups have the expected donor compatibility', () {
    expect(BloodCompatibility.compatibleDonorGroups('A+'), [
      'A+',
      'A-',
      'O+',
      'O-',
    ]);
    expect(BloodCompatibility.compatibleDonorGroups('A-'), ['A-', 'O-']);
    expect(BloodCompatibility.compatibleDonorGroups('B+'), [
      'B+',
      'B-',
      'O+',
      'O-',
    ]);
    expect(BloodCompatibility.compatibleDonorGroups('B-'), ['B-', 'O-']);
    expect(BloodCompatibility.compatibleDonorGroups('AB+'), [
      'A+',
      'A-',
      'B+',
      'B-',
      'AB+',
      'AB-',
      'O+',
      'O-',
    ]);
    expect(BloodCompatibility.compatibleDonorGroups('AB-'), [
      'A-',
      'B-',
      'AB-',
      'O-',
    ]);
    expect(BloodCompatibility.compatibleDonorGroups('O+'), ['O+', 'O-']);
    expect(BloodCompatibility.compatibleDonorGroups('O-'), ['O-']);
  });

  test('normalizes common blood group formats and rejects unknown values', () {
    expect(BloodCompatibility.normalize(' ab+ '), 'AB+');
    expect(BloodCompatibility.normalize('O positive'), 'O+');
    expect(BloodCompatibility.normalize('A negative'), 'A-');
    expect(BloodCompatibility.normalize('B−'), 'B-');
    expect(BloodCompatibility.normalize('unknown'), isNull);
    expect(BloodCompatibility.normalize(null), isNull);
  });

  test('compatibility is symmetric with the receive matrix', () {
    for (final patient in BloodCompatibility.bloodGroups) {
      for (final donor in BloodCompatibility.bloodGroups) {
        expect(
          BloodCompatibility.isCompatible(
            donorGroup: donor,
            patientGroup: patient,
          ),
          BloodCompatibility.compatibleDonorGroups(patient).contains(donor),
        );
      }
    }
    expect(
      BloodCompatibility.isCompatible(
        donorGroup: 'not-a-group',
        patientGroup: 'AB+',
      ),
      isFalse,
    );
  });
}
