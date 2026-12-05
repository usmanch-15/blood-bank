/// Input validators and normalizers shared by auth and profile screens.
///
/// Every `validateX` method returns `null` when the value is valid and a
/// user-facing message otherwise, so they can be passed straight to
/// `TextFormField.validator`.
class Validators {
  Validators._();

  static const int minPasswordLength = 10;

  static final RegExp _email = RegExp(
    r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$",
  );
  static final RegExp _upper = RegExp(r'[A-Z]');
  static final RegExp _lower = RegExp(r'[a-z]');
  static final RegExp _digit = RegExp(r'[0-9]');
  static final RegExp _symbol = RegExp(r'[^A-Za-z0-9\s]');
  static final RegExp _localPhone = RegExp(r'^03\d{9}$');
  static final RegExp _intlPhone = RegExp(r'^\+923\d{9}$');
  static final RegExp _name = RegExp(r"^[A-Za-z؀-ۿ][A-Za-z؀-ۿ .'-]*$");

  // ---------------------------------------------------------------- email

  static String? validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your email';
    if (!_email.hasMatch(v)) return 'Please enter a valid email address';
    return null;
  }

  static String normalizeEmail(String value) => value.trim().toLowerCase();

  // ----------------------------------------------------------------- name

  static String? validateName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your full name';
    if (v.length < 3) return 'Name must be at least 3 characters';
    if (v.length > 60) return 'Name must be at most 60 characters';
    if (!_name.hasMatch(v)) {
      return 'Name can only contain letters, spaces, dots and hyphens';
    }
    return null;
  }

  // ------------------------------------------------------------- password

  /// Individual password rules, in display order, for a live checklist.
  static List<PasswordRule> passwordRules(String password) => [
    PasswordRule(
      'At least $minPasswordLength characters',
      password.length >= minPasswordLength,
    ),
    PasswordRule('An uppercase letter', _upper.hasMatch(password)),
    PasswordRule('A lowercase letter', _lower.hasMatch(password)),
    PasswordRule('A number', _digit.hasMatch(password)),
    PasswordRule('A symbol (e.g. ! @ # \$)', _symbol.hasMatch(password)),
  ];

  static bool isStrongPassword(String password) =>
      passwordRules(password).every((r) => r.satisfied);

  static String? validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Please enter a password';
    final failed = passwordRules(v).where((r) => !r.satisfied).toList();
    if (failed.isEmpty) return null;
    return 'Password needs: ${failed.map((r) => r.label.toLowerCase()).join(', ')}';
  }

  /// Login only checks presence: old accounts may predate the policy.
  static String? validateLoginPassword(String? value) {
    if (value == null || value.isEmpty) return 'Please enter your password';
    return null;
  }

  static String? validateConfirmPassword(String? value, String password) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != password) return 'Passwords do not match';
    return null;
  }

  // ---------------------------------------------------------------- phone

  static String _stripPhone(String value) =>
      value.trim().replaceAll(RegExp(r'[\s\-()]'), '');

  static bool isValidPhone(String? value) {
    if (value == null) return false;
    final v = _stripPhone(value);
    return _localPhone.hasMatch(v) || _intlPhone.hasMatch(v);
  }

  static String? validatePhone(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your phone number';
    if (!isValidPhone(v)) return 'Use 03XXXXXXXXX or +923XXXXXXXXX';
    return null;
  }

  /// Returns the phone in `+923XXXXXXXXX` form, or `null` if invalid.
  static String? normalizePhone(String? value) {
    if (!isValidPhone(value)) return null;
    final v = _stripPhone(value!);
    if (v.startsWith('+92')) return v;
    return '+92${v.substring(1)}';
  }

  // ----------------------------------------------------------------- CNIC

  static String _stripCnic(String value) =>
      value.trim().replaceAll(RegExp(r'[\s-]'), '');

  /// CNIC is optional: empty input is valid.
  static String? validateCnic(String? value, {bool required = false}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return required ? 'Please enter your CNIC' : null;
    if (normalizeCnic(v) == null) {
      return 'CNIC must be 13 digits (e.g. 35202-1234567-1)';
    }
    return null;
  }

  /// Returns the CNIC as 13 digits without dashes, or `null` if invalid.
  /// Accepts `3520212345671` or `35202-1234567-1`.
  static String? normalizeCnic(String? value) {
    if (value == null) return null;
    final digits = _stripCnic(value);
    return RegExp(r'^\d{13}$').hasMatch(digits) ? digits : null;
  }

  // ---------------------------------------------------------------- other

  static String? validateRequired(String? value, String fieldName) {
    if (value == null || value.trim().isEmpty) return 'Please enter $fieldName';
    return null;
  }

  static String? validateOtp(String? value) {
    final v = value?.trim() ?? '';
    if (!RegExp(r'^\d{6}$').hasMatch(v)) return 'Enter the 6-digit code';
    return null;
  }
}

/// One line of the password checklist.
class PasswordRule {
  final String label;
  final bool satisfied;
  const PasswordRule(this.label, this.satisfied);
}
