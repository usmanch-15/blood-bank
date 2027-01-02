import '../core/errors/app_exceptions.dart';

/// Client-side rate/cooldown guard supplementing Firebase Authentication server limits
/// across login, signup, and password reset flows.
class AuthAbuseGuard {
  static final AuthAbuseGuard shared = AuthAbuseGuard();

  static const Duration failureWindow = Duration(minutes: 15);
  static const Duration passwordResetCooldown = Duration(seconds: 60);
  static const int maxFreeFailures = 4;

  final DateTime Function() _now;
  final Map<String, List<DateTime>> _failures = <String, List<DateTime>>{};
  final Map<String, DateTime> _blockedUntil = <String, DateTime>{};
  final Map<String, DateTime> _lastResetAt = <String, DateTime>{};
  final Map<String, DateTime> _lastSignupAt = <String, DateTime>{};

  AuthAbuseGuard({DateTime Function()? now}) : _now = now ?? DateTime.now;

  String _key(String email) => email.trim().toLowerCase();

  void checkLoginAllowed(String email) {
    final k = _key(email);
    if (k.isEmpty) return;
    final current = _now();
    final blocked = _blockedUntil[k];
    if (blocked != null && current.isBefore(blocked)) {
      final secs = blocked.difference(current).inSeconds.clamp(1, 120);
      throw AuthException(
        'Too many sign-in attempts. Please wait ${secs}s and try again.',
      );
    }
  }

  void recordLoginFailure(String email) {
    final k = _key(email);
    if (k.isEmpty) return;
    final current = _now();
    final recent = (_failures[k] ?? <DateTime>[])
        .where((t) => current.difference(t) < failureWindow)
        .toList()
      ..add(current);
    _failures[k] = recent;
    if (recent.length > maxFreeFailures) {
      final exponent = (recent.length - maxFreeFailures - 1).clamp(0, 2);
      final seconds = 15 * (1 << exponent); // 15s, 30s, 60s
      _blockedUntil[k] = current.add(Duration(seconds: seconds));
    }
  }

  void recordLoginSuccess(String email) {
    final k = _key(email);
    _failures.remove(k);
    _blockedUntil.remove(k);
  }

  void checkResetAllowed(String email) {
    final k = _key(email);
    if (k.isEmpty) return;
    final current = _now();
    final previous = _lastResetAt[k];
    if (previous != null) {
      final elapsed = current.difference(previous);
      if (elapsed < passwordResetCooldown) {
        final remaining = (passwordResetCooldown - elapsed).inSeconds.clamp(1, 60);
        throw AuthException(
          'Password reset already requested. Please wait ${remaining}s before trying again.',
        );
      }
    }
  }

  void recordResetSent(String email) {
    final k = _key(email);
    if (k.isNotEmpty) _lastResetAt[k] = _now();
  }

  void checkSignupAllowed(String email) {
    final k = _key(email);
    if (k.isEmpty) return;
    final current = _now();
    final previous = _lastSignupAt[k];
    if (previous != null && current.difference(previous) < const Duration(seconds: 10)) {
      throw AuthException(
        'Please wait a few seconds before submitting signup again.',
      );
    }
    _lastSignupAt[k] = current;
  }

  void resetAll() {
    _failures.clear();
    _blockedUntil.clear();
    _lastResetAt.clear();
    _lastSignupAt.clear();
  }
}
