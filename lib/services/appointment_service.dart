import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../utils/eligibility_checker.dart';
import 'workflow_service.dart';

String _stringValue(Object? value, [String fallback = '']) =>
    value is String ? value : fallback;

String? _nullableStringValue(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

double? _doubleValue(Object? value) => value is num ? value.toDouble() : null;

int? _intValue(Object? value) => value is num ? value.toInt() : null;

DateTime? _dateValue(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  if (value is num) return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  if (value is String) return DateTime.tryParse(value);
  return null;
}

abstract final class AppointmentStatus {
  static const scheduled = 'scheduled';
  static const cancelled = 'cancelled';
  static const completed = 'completed';
  static const missed = 'missed';
}

abstract final class AppointmentRules {
  static const minAge = 18;
  static const maxAge = 65;
  static const minWeightKg = 50.0;
  static const maxWeightKg = 250.0;
  static const maxDaysAhead = 60;
  static const minLead = Duration(minutes: 30);
  static const missedAfter = Duration(hours: 12);
}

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

  factory AppointmentModel.fromMap(String id, Map<String, dynamic> map) {
    final selfCheck =
        map['selfCheck'] is Map
            ? Map<String, dynamic>.from(map['selfCheck'] as Map)
            : const <String, dynamic>{};
    return AppointmentModel(
      id: id,
      donorId: _stringValue(map['donorId']),
      hospitalId: _nullableStringValue(map['hospitalId']),
      hospitalName: _stringValue(map['hospitalName']),
      lat: _doubleValue(map['lat']) ?? 0,
      lng: _doubleValue(map['lng']) ?? 0,
      scheduledAt:
          _dateValue(map['scheduledAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      requestId: _nullableStringValue(map['requestId']),
      status: _stringValue(map['status'], AppointmentStatus.scheduled),
      age: _intValue(selfCheck['age']),
      weightKg: _doubleValue(selfCheck['weightKg']),
      createdAt: _dateValue(map['createdAt']),
    );
  }

  bool isUpcoming({DateTime? now}) =>
      status == AppointmentStatus.scheduled &&
      scheduledAt
          .add(AppointmentRules.missedAfter)
          .isAfter(now ?? DateTime.now());
}

List<AppointmentModel> upcomingAppointments(
  Iterable<AppointmentModel> appointments, {
  DateTime? now,
}) =>
    appointments.where((a) => a.isUpcoming(now: now)).toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));

DateTime earliestBookable(DateTime? lastDonation, {DateTime? now}) {
  final soon = (now ?? DateTime.now()).add(AppointmentRules.minLead);
  final nextEligible = EligibilityChecker.nextEligibleDate(lastDonation);
  return nextEligible != null && nextEligible.isAfter(soon)
      ? nextEligible
      : soon;
}

DateTime latestBookable({DateTime? now}) => (now ?? DateTime.now()).add(
  const Duration(days: AppointmentRules.maxDaysAhead),
);

String? validateAge(String? raw) {
  final value = int.tryParse((raw ?? '').trim());
  if ((raw ?? '').trim().isEmpty) return 'Enter your age.';
  if (value == null) return 'Enter your age in whole years.';
  if (value < AppointmentRules.minAge || value > AppointmentRules.maxAge) {
    return 'Donors must be 18–65 years old.';
  }
  return null;
}

String? validateWeight(String? raw) {
  final text = (raw ?? '').trim().replaceAll(',', '.');
  if (text.isEmpty) return 'Enter your weight.';
  final value = double.tryParse(text);
  if (value == null || value <= 0 || value > AppointmentRules.maxWeightKg) {
    return 'Enter a valid weight in kg.';
  }
  if (value < AppointmentRules.minWeightKg) {
    return 'Donors must weigh at least 50 kg.';
  }
  return null;
}

String? validateScheduledAt(
  DateTime? scheduledAt,
  DateTime? lastDonation, {
  DateTime? now,
}) {
  if (scheduledAt == null) return 'Choose a date and time.';
  final currentTime = now ?? DateTime.now();
  if (scheduledAt.isBefore(currentTime.add(AppointmentRules.minLead))) {
    return 'Choose a time at least 30 minutes from now.';
  }
  if (scheduledAt.isAfter(latestBookable(now: currentTime))) {
    return 'You can book at most 60 days ahead.';
  }
  final nextEligible = EligibilityChecker.nextEligibleDate(lastDonation);
  if (nextEligible != null && scheduledAt.isBefore(nextEligible)) {
    return 'You are not yet eligible to donate again.';
  }
  return null;
}

class AppointmentService {
  AppointmentService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  Stream<List<AppointmentModel>> streamMine(String uid, {int limit = 20}) => _db
      .collection('donation_appointments')
      .where('donorId', isEqualTo: uid)
      .orderBy('scheduledAt', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map((doc) => AppointmentModel.fromMap(doc.id, doc.data()))
                .toList(),
      );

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
    final result = await WorkflowService.call('createAppointment', {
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
    final id = result['appointmentId'];
    if (id is! String || id.isEmpty) {
      throw StateError('Appointment service returned no appointment ID.');
    }
    return id;
  }

  Future<void> cancel(String appointmentId) async {
    await WorkflowService.call('cancelAppointment', {
      'appointmentId': appointmentId,
    });
  }
}
