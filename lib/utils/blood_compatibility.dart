/// Red-cell blood compatibility per docs/DATA_CONTRACT.md.
///
/// Pure Dart; no Flutter or Firebase imports.
class BloodCompatibility {
  BloodCompatibility._();

  static const List<String> bloodGroups = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', //
  ];

  /// patient group -> donor groups the patient can receive from.
  static const Map<String, List<String>> _receiveFrom = {
    'A+': ['A+', 'A-', 'O+', 'O-'],
    'A-': ['A-', 'O-'],
    'B+': ['B+', 'B-', 'O+', 'O-'],
    'B-': ['B-', 'O-'],
    'AB+': ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'],
    'AB-': ['A-', 'B-', 'AB-', 'O-'],
    'O+': ['O+', 'O-'],
    'O-': ['O-'],
  };

  /// Normalises user input such as ' ab+ ', 'O pos', 'A negative', 'B−'.
  /// Returns null if it is not one of the 8 groups.
  static String? normalize(String? raw) {
    if (raw == null) return null;
    var s = raw.trim().toUpperCase().replaceAll(' ', '');
    s = s
        .replaceAll('−', '-') // unicode minus
        .replaceAll('POSITIVE', '+')
        .replaceAll('NEGATIVE', '-')
        .replaceAll('POS', '+')
        .replaceAll('NEG', '-')
        .replaceAll('VE', '');
    return _receiveFrom.containsKey(s) ? s : null;
  }

  static bool isValid(String? group) => normalize(group) != null;

  /// Donor groups that [patientGroup] can safely receive from.
  /// Empty list for an unknown group.
  static List<String> compatibleDonorGroups(String patientGroup) {
    final p = normalize(patientGroup);
    return p == null ? const [] : List.unmodifiable(_receiveFrom[p]!);
  }

  /// Patient groups that a donor of [donorGroup] can give to.
  static List<String> canDonateTo(String donorGroup) {
    final d = normalize(donorGroup);
    if (d == null) return const [];
    return List.unmodifiable([
      for (final p in bloodGroups)
        if (_receiveFrom[p]!.contains(d)) p,
    ]);
  }

  /// True if a donor of [donorGroup] can give to a patient of [patientGroup].
  static bool isCompatible({
    required String donorGroup,
    required String patientGroup,
  }) {
    final d = normalize(donorGroup);
    final p = normalize(patientGroup);
    if (d == null || p == null) return false;
    return _receiveFrom[p]!.contains(d);
  }
}
