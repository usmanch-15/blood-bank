import 'package:cloud_firestore/cloud_firestore.dart';

/// Tolerant converters shared by the models' `fromMap` factories.
/// They accept Firestore types, plain Dart types and legacy shapes, and never
/// throw on missing or malformed values.

DateTime? parseDate(Object? v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String) return DateTime.tryParse(v);
  return null;
}

/// Converts a [DateTime] into a Firestore [Timestamp] (null-safe).
Timestamp? toTimestamp(DateTime? d) => d == null ? null : Timestamp.fromDate(d);

int parseInt(Object? v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v.trim()) ?? fallback;
  return fallback;
}

double? parseDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.trim());
  return null;
}

String parseString(Object? v, [String fallback = '']) =>
    v == null ? fallback : v.toString();

String? parseNullableString(Object? v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

bool parseBool(Object? v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is String) return v.toLowerCase() == 'true';
  if (v is num) return v != 0;
  return fallback;
}

Map<String, dynamic>? parseMap(Object? v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  return null;
}
