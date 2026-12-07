import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../models/model_utils.dart';
import '../utils/eligibility_checker.dart';
import 'functions_service.dart' show FunctionsService, ServerActionException;

export 'functions_service.dart' show ServerActionException;

/// Appointment status values (DATA_CONTRACT v5).
abstract final class AppointmentStatus {
  static const scheduled = 'scheduled';
  static const cancelled = 'cancelled';
  static const completed = 'completed';
  static const missed = 'missed';
  static const values = [scheduled, cancelled, completed, missed];
}

/// Mirrors functions/src/domain/appointments.ts (server re-checks everything).
abstract final class AppointmentRules {
  static const int minAge = 18;
  static const int maxAge = 65;
  static const double minWeightKg = 50;
  static const double maxWeightKg = 250;
  static const int maxDaysAhead = 60;
  static const Duration minLead = Duration(minutes: 30);
  static const Duration missedAfter = Duration(hours: 12);
}

/// `donation_appointments/{id}` — server-written; owner + admin read.
@immutable
class AppointmentModel {
  const AppointmentModel({
    required this.id,
    required this.donorId,
    this.hospitalId,
    required this.hospitalName,
    required this.lat,
    required this.lng,
    required this.scheduledAt,
    this.requestId,
    required this.status,
    this.age,
    this.weightKg,
    this.createdAt,
  });

  final String id;
  final String donorId;
  final String? hospitalId;
  final String hospitalName;
  final double lat;
  final double lng;
  final DateTime scheduledAt;
  final String? requestId;
  final String status;
  final int? age;
  final double? weightKg;
  final DateTime? createdAt;

  factory AppointmentModel.fromMap(String id, Map<String, dynamic> m) {
    final check = parseMap(m['selfCheck']) ?? const {};
    return AppointmentModel(
      id: id,
      donorId: parseString(m['donorId']),
      hospitalId: parseNullableString(m['hospitalId']),
      hospitalName: parseString(m['hospitalName']),
      lat: parseDouble(m['lat']) ?? 0,
      lng: parseDouble(m['lng']) ?? 0,
      scheduledAt:
          parseDate(m['scheduledAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      requestId: parseNullableString(m['requestId']),
      status: parseString(m['status'], AppointmentStatus.scheduled),
      age: check['age'] == null ? null : parseInt(check['age']),
      weightKg: parseDouble(check['weightKg']),
      createdAt: parseDate(m['createdAt']),
    );
  }

  /// Scheduled and not yet overdue (the server closes it 12 h after).
  bool isUpcoming({DateTime? now}) =>
      status == AppointmentStatus.scheduled &&
      scheduledAt
          .add(AppointmentRules.missedAfter)
          .isAfter(now ?? DateTime.now());
}

/// Upcoming appointments from a donor's list, soonest first.
List<AppointmentModel> upcomingAppointments(
  Iterable<AppointmentModel> all, {
  DateTime? now,
}) =>
    all.where((a) => a.isUpcoming(now: now)).toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

/// Earliest bookable moment: the later of now + 30 min and the next eligible
/// UTC day.
DateTime earliestBookable(DateTime? lastDonation, {DateTime? now}) {
  final soon = (now ?? DateTime.now()).add(AppointmentRules.minLead);
  final next = EligibilityChecker.nextEligibleDate(lastDonation);
  return next != null && next.isAfter(soon) ? next : soon;
}

/// Latest bookable moment (now + 60 days).
DateTime latestBookable({DateTime? now}) => (now ?? DateTime.now()).add(
  const Duration(days: AppointmentRules.maxDaysAhead),
);

/// l10n key for an invalid age (whole years 18–65), or null.
String? validateAge(String? raw) {
  final s = (raw ?? '').trim();
  if (s.isEmpty) return 'schedule.err.ageRequired';
  final v = int.tryParse(s);
  if (v == null) return 'schedule.err.ageWhole';
  if (v < AppointmentRules.minAge || v > AppointmentRules.maxAge) {
    return 'schedule.err.ageRange';
  }
  return null;
}

/// l10n key for an invalid weight (≥ 50 kg), or null.
String? validateWeight(String? raw) {
  final s = (raw ?? '').trim().replaceAll(',', '.');
  if (s.isEmpty) return 'schedule.err.weightRequired';
  final v = double.tryParse(s);
  if (v == null || v <= 0 || v > AppointmentRules.maxWeightKg) {
    return 'schedule.err.weightInvalid';
  }
  if (v < AppointmentRules.minWeightKg) return 'schedule.err.weightMin';
  return null;
}

/// l10n key for an invalid time, or null: not in the past (≥ 30 min), not
/// before the next eligible UTC day, within 60 days.
String? validateScheduledAt(
  DateTime? at,
  DateTime? lastDonation, {
  DateTime? now,
}) {
  if (at == null) return 'schedule.err.timeRequired';
  final n = now ?? DateTime.now();
  if (at.isBefore(n.add(AppointmentRules.minLead))) return 'schedule.err.past';
  if (at.isAfter(latestBookable(now: n))) return 'schedule.err.tooFar';
  final next = EligibilityChecker.nextEligibleDate(lastDonation);
  if (next != null && at.isBefore(next)) return 'schedule.err.notEligible';
  return null;
}

class AppointmentService {
  AppointmentService({FirebaseFirestore? db, FirebaseFunctions? functions})
    : _db = db ?? FirebaseFirestore.instance,
      _fnOverride = functions;

  final FirebaseFirestore _db;
  final FirebaseFunctions? _fnOverride;
  FirebaseFunctions get _fn =>
      _fnOverride ??
      FirebaseFunctions.instanceFor(region: FunctionsService.region);

  /// The donor's recent appointments (newest first). Filter with
  /// [upcomingAppointments].
  Stream<List<AppointmentModel>> streamMine(String uid, {int limit = 20}) => _db
      .collection('donation_appointments')
      .where('donorId', isEqualTo: uid)
      .orderBy('scheduledAt', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => AppointmentModel.fromMap(d.id, d.data()))
            .toList(),
      );

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, dynamic> data,
  ) async {
    try {
      final res = await _fn.httpsCallable(name).call<Object?>(data);
      final out = res.data;
      return out is Map ? Map<String, dynamic>.from(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
        e.code,
        e.message ?? 'Something went wrong. Please try again.',
      );
    }
  }

  Future<String> create({
    String? hospitalId,
    required String hospitalName,
    required double lat,
    required double lng,
    required DateTime scheduledAt,
    String? requestId,
    required int age,
    required double weightKg,
  }) async {
    final out = await _call('createAppointment', {
      if (hospitalId != null) 'hospitalId': hospitalId,
      if (hospitalId == null) ...{
        'hospitalName': hospitalName.trim(),
        'lat': lat,
        'lng': lng,
      },
      'scheduledAt': scheduledAt.toUtc().toIso8601String(),
      if (requestId != null) 'requestId': requestId,
      'age': age,
      'weightKg': weightKg,
    });
    return (out['appointmentId'] as String?) ?? '';
  }

  Future<void> cancel(String appointmentId) =>
      _call('cancelAppointment', {'appointmentId': appointmentId});
}
