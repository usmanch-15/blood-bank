/// Pure helpers for the admin panel (unit-tested in test/admin_logic_test.dart).
library;

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/model_utils.dart';

/// Admin panel sections, in navigation order.
enum AdminSection {
  dashboard('Dashboard'),
  users('Users'),
  emergency('Emergency review'),
  requests('Requests'),
  donations('Donations'),
  verification('Verification'),
  reports('Reports'),
  rewards('Rewards catalog'),
  broadcasts('Broadcasts'),
  banners('Banners'),
  hospitals('Hospitals & drives'),
  analytics('Analytics'),
  audit('Audit log'),
  export('Export');

  const AdminSection(this.label);
  final String label;
}

/// Firestore prefix search upper bound (`>= p` and `< p + `).
String prefixEnd(String prefix) => '$prefix';

/// Notes for admin decisions: 1–1000 chars after trimming.
String? validateNote(String? v, {bool required = true}) {
  final s = (v ?? '').trim();
  if (required && s.isEmpty) return 'A note is required';
  if (s.length > 1000) return 'Keep the note under 1000 characters';
  return null;
}

/// Values for a bar chart: (label, value, fraction of max).
List<({String label, num value, double fraction})> bars(Map<String, dynamic>? m,
    {List<String>? order}) {
  if (m == null) return const [];
  final keys = order ?? m.keys.toList();
  final values = {for (final k in keys) k: (m[k] is num ? m[k] as num : 0)};
  final max = values.values.fold<num>(0, (a, b) => b > a ? b : a);
  return [
    for (final k in keys)
      (label: k, value: values[k]!, fraction: max == 0 ? 0.0 : values[k]! / max),
  ];
}

/// Whether an awareness banner should show now (mirror of adminLogic.ts).
bool isBannerLive(Map<String, dynamic> b, DateTime now) {
  if (b['active'] != true) return false;
  final start = parseDate(b['startAt']);
  final end = parseDate(b['endAt']);
  if (start != null && now.isBefore(start)) return false;
  if (end != null && !now.isBefore(end)) return false;
  return true;
}

/// Live banners, highest priority first, then newest start.
List<Map<String, dynamic>> liveBanners(Iterable<Map<String, dynamic>> all, DateTime now) {
  final out = all.where((b) => isBannerLive(b, now)).toList();
  out.sort((a, b) {
    final p = parseInt(b['priority']).compareTo(parseInt(a['priority']));
    if (p != 0) return p;
    final sa = parseDate(a['startAt']) ?? DateTime(0);
    final sb = parseDate(b['startAt']) ?? DateTime(0);
    return sb.compareTo(sa);
  });
  return out;
}

/// Picks the Urdu text when [urdu] and it is not empty, else English.
String localized(Map<String, dynamic> b, String field, {required bool urdu}) {
  final ur = (b['${field}Ur'] ?? '').toString().trim();
  if (urdu && ur.isNotEmpty) return ur;
  return (b['${field}En'] ?? '').toString();
}

Object? _plain(Object? v) {
  if (v is Timestamp) return v.toDate().toUtc().toIso8601String();
  if (v is DateTime) return v.toUtc().toIso8601String();
  if (v is GeoPoint) return {'lat': v.latitude, 'lng': v.longitude};
  if (v is DocumentReference) return v.path;
  if (v is Map) return v.map((k, x) => MapEntry(k.toString(), _plain(x)));
  if (v is List) return v.map(_plain).toList();
  return v;
}

String toPrettyJson(List<Map<String, dynamic>> rows) =>
    const JsonEncoder.withIndent('  ').convert(_plain(rows));

String _cell(Object? v) {
  final p = _plain(v);
  final s = p == null
      ? ''
      : (p is Map || p is List)
          ? jsonEncode(p)
          : p.toString();
  final needsQuote = s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r');
  final safe = s.replaceAll('"', '""');
  // Neutralise spreadsheet formula injection.
  final guarded = RegExp(r'^[=+\-@]').hasMatch(safe) && p is! num ? "'$safe" : safe;
  return needsQuote || guarded != safe ? '"$guarded"' : guarded;
}

/// RFC 4180 CSV with a header of every key seen (id first).
String toCsv(List<Map<String, dynamic>> rows) {
  final cols = <String>[];
  for (final r in rows) {
    for (final k in r.keys) {
      if (!cols.contains(k)) cols.add(k);
    }
  }
  if (cols.remove('id')) cols.insert(0, 'id');
  final b = StringBuffer()..writeln(cols.map(_cell).join(','));
  for (final r in rows) {
    b.writeln(cols.map((c) => _cell(r[c])).join(','));
  }
  return b.toString();
}

/// Short date-time for tables: 2026-12-04 14:05.
String fmtDateTime(Object? v) {
  final d = parseDate(v)?.toLocal();
  if (d == null) return '—';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

String fmtDate(Object? v) {
  final s = fmtDateTime(v);
  return s == '—' ? s : s.substring(0, 10);
}

/// "pending_review" -> "Pending review".
String humanize(Object? v) {
  final s = (v ?? '').toString().replaceAll('_', ' ').trim();
  if (s.isEmpty) return '—';
  return s[0].toUpperCase() + s.substring(1);
}

/// Client-side filter for the requests table (server filters by status only).
bool requestMatches(Map<String, dynamic> r,
    {String? bloodGroup, String? urgency, String search = ''}) {
  if (bloodGroup != null && r['bloodGroup'] != bloodGroup) return false;
  if (urgency != null && (r['urgency'] ?? 'normal') != urgency) return false;
  final q = search.trim().toLowerCase();
  if (q.isEmpty) return true;
  return [r['patientName'], r['hospitalName'], r['requesterName']]
      .any((x) => (x ?? '').toString().toLowerCase().contains(q));
}
