class BloodCompatibility {
  BloodCompatibility._();

  static const List<String> bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
  ];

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

  static String? normalize(String? raw) {
    if (raw == null) return null;
    var group = raw.trim().toUpperCase().replaceAll(' ', '');
    group = group
        .replaceAll('−', '-')
        .replaceAll('POSITIVE', '+')
        .replaceAll('NEGATIVE', '-')
        .replaceAll('POS', '+')
        .replaceAll('NEG', '-')
        .replaceAll('VE', '');
    return _receiveFrom.containsKey(group) ? group : null;
  }

  static bool isValid(String? group) => normalize(group) != null;

  static List<String> compatibleDonorGroups(String patientGroup) {
    final normalized = normalize(patientGroup);
    return normalized == null
        ? const []
        : List.unmodifiable(_receiveFrom[normalized]!);
  }

  static List<String> canDonateTo(String donorGroup) {
    final normalized = normalize(donorGroup);
    if (normalized == null) return const [];
    return List.unmodifiable([
      for (final patientGroup in bloodGroups)
        if (_receiveFrom[patientGroup]!.contains(normalized)) patientGroup,
    ]);
  }

  static bool isCompatible({
    required String donorGroup,
    required String patientGroup,
  }) {
    final donor = normalize(donorGroup);
    final patient = normalize(patientGroup);
    return donor != null &&
        patient != null &&
        _receiveFrom[patient]!.contains(donor);
  }
}
