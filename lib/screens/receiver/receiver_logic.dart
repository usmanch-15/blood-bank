import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../constants/app_constants.dart';
import '../../models/blood_request_model.dart';

/// Pure helpers for the receiver screens (no Firebase), unit-tested in
/// test/receiver_logic_test.dart.
class RequestFormRules {
  RequestFormRules._();

  static const int minAge = 0;
  static const int maxAge = 120;
  static const int maxNotesLength = 500;

  static String? validatePatientName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return "Please enter the patient's name";
    if (v.length < 2) return 'Name is too short';
    if (v.length > 60) return 'Name must be at most 60 characters';
    return null;
  }

  static String? validateAge(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return "Please enter the patient's age";
    final n = int.tryParse(v);
    if (n == null) return 'Age must be a whole number';
    if (n < minAge || n > maxAge) return 'Age must be between $minAge and $maxAge';
    return null;
  }

  static String? validateUnits(int units) {
    if (units < AppConstants.minUnitsPerRequest ||
        units > AppConstants.maxUnitsPerRequest) {
      return 'Units must be between ${AppConstants.minUnitsPerRequest} '
          'and ${AppConstants.maxUnitsPerRequest}';
    }
    return null;
  }

  static int clampUnits(int units) => units
      .clamp(AppConstants.minUnitsPerRequest, AppConstants.maxUnitsPerRequest)
      .toInt();

  static String? validateNotes(String? value) {
    if ((value?.length ?? 0) > maxNotesLength) {
      return 'Notes must be at most $maxNotesLength characters';
    }
    return null;
  }

  /// Required-by must be set and at least a few minutes in the future (the
  /// server rejects past deadlines).
  static String? validateRequiredBy(DateTime? value, {DateTime? now}) {
    if (value == null) return 'Please choose when the blood is needed';
    final ref = (now ?? DateTime.now()).add(const Duration(minutes: 5));
    if (!value.isAfter(ref)) return 'Choose a time in the future';
    return null;
  }

  static DateTime combine(DateTime date, int hour, int minute) =>
      DateTime(date.year, date.month, date.day, hour, minute);

  /// Sensible default deadline: 24 h from now, rounded up to the hour.
  static DateTime defaultRequiredBy({DateTime? now}) {
    final t = (now ?? DateTime.now()).add(const Duration(hours: 24));
    final rounded = DateTime(t.year, t.month, t.day, t.hour);
    return rounded.isBefore(t) ? rounded.add(const Duration(hours: 1)) : rounded;
  }
}

/// User-facing message for a failed `createSosAlert` call.
String sosErrorMessage(String code, String serverMessage) {
  switch (code) {
    case 'resource-exhausted':
      return 'You can send at most 3 SOS alerts per hour. Call 1122 or '
          'create a normal blood request instead.';
    case 'unauthenticated':
      return 'Please sign in again and retry.';
    case 'permission-denied':
      return serverMessage.isNotEmpty
          ? serverMessage
          : 'Your account cannot send SOS alerts right now.';
    case 'unavailable':
    case 'deadline-exceeded':
    case 'internal':
      return 'Could not reach the server. Check your connection and try again. '
          'In a life-threatening emergency call 1122.';
    default:
      return serverMessage.isNotEmpty
          ? serverMessage
          : 'The SOS could not be sent. Please try again.';
  }
}

/// SOS widening-circle stages (km).
const List<int> sosRadiusStagesKm = [5, 10, 25, 50];

/// Current SOS radius in km from the `radiusStepKm` field. Accepts either a
/// km value (5/10/25/50) or a 0-based stage index; defaults to the first stage.
int sosCurrentRadiusKm(Object? raw) {
  if (raw is! num) return sosRadiusStagesKm.first;
  final v = raw.toInt();
  if (sosRadiusStagesKm.contains(v)) return v;
  if (v >= 0 && v < sosRadiusStagesKm.length) return sosRadiusStagesKm[v];
  // Any other km value: the largest stage not exceeding it.
  var best = sosRadiusStagesKm.first;
  for (final s in sosRadiusStagesKm) {
    if (s <= v) best = s;
  }
  return best;
}

/// A cancelable 1-second countdown. The callback fires exactly once, and
/// never after [cancel] or [dispose].
class CountdownController extends ChangeNotifier {
  CountdownController({this.seconds = 10});

  final int seconds;
  Timer? _timer;
  int _remaining = 0;
  bool _running = false;
  bool _disposed = false;

  int get remaining => _remaining;
  bool get isRunning => _running;

  void start(VoidCallback onFinished) {
    if (_disposed) return;
    _timer?.cancel();
    _remaining = seconds;
    _running = true;
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_disposed || !_running) {
        t.cancel();
        return;
      }
      _remaining -= 1;
      if (_remaining <= 0) {
        _remaining = 0;
        _running = false;
        t.cancel();
        _timer = null;
        notifyListeners();
        onFinished();
      } else {
        notifyListeners();
      }
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    if (_running) {
      _running = false;
      _remaining = 0;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _running = false;
    super.dispose();
  }
}

const _idChars =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// A Firestore-style random id (20 chars, [A-Za-z0-9]) generated on the
/// client, e.g. the SOS attempt id that makes createSosAlert retry-safe.
String newClientId([Random? random]) {
  final r = random ?? Random.secure();
  return List.generate(20, (_) => _idChars[r.nextInt(_idChars.length)]).join();
}

/// The receiver's SOS requests that are still open (the SOS and its linked
/// request share one id), newest first — shown as "Your SOS is active" cards
/// linking back to the SOS status screen (spec 5.3 step 4).
List<BloodRequestModel> activeSosRequests(List<BloodRequestModel> mine) =>
    mine.where((r) => r.isSos && r.requestStatus.isOpen).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
