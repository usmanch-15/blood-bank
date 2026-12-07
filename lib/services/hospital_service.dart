import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/model_utils.dart';
import '../models/notification_model.dart' show BloodDriveModel;
import '../utils/geo_utils.dart';
import 'functions_service.dart' show FunctionsService, ServerActionException;

export 'functions_service.dart' show ServerActionException;

/// `hospitals/{id}` (DATA_CONTRACT v5). Admin-managed via `manageHospital`;
/// readable by any signed-in user. No data is seeded: admins add real ones.
@immutable
class HospitalModel {
  const HospitalModel({
    required this.id,
    required this.name,
    this.nameUr,
    required this.city,
    this.address = '',
    required this.lat,
    required this.lng,
    this.phone,
    this.verified = false,
  });

  final String id;
  final String name;
  final String? nameUr;
  final String city;
  final String address;
  final double lat;
  final double lng;
  final String? phone;
  final bool verified;

  factory HospitalModel.fromMap(String id, Map<String, dynamic> m) =>
      HospitalModel(
        id: id,
        name: parseString(m['name']),
        nameUr: parseNullableString(m['nameUr']),
        city: parseString(m['city']),
        address: parseString(m['address']),
        lat: parseDouble(m['lat']) ?? 0,
        lng: parseDouble(m['lng']) ?? 0,
        phone: parseNullableString(m['phone']),
        verified: parseBool(m['verified']),
      );

  /// Urdu name when the UI is in Urdu and one exists.
  String displayName({bool urdu = false}) =>
      urdu && (nameUr ?? '').trim().isNotEmpty ? nameUr!.trim() : name;

  /// Payload for `manageHospital` (create / update).
  Map<String, dynamic> toPayload() => {
    'name': name.trim(),
    if ((nameUr ?? '').trim().isNotEmpty) 'nameUr': nameUr!.trim(),
    'city': city.trim(),
    'address': address.trim(),
    'lat': lat,
    'lng': lng,
    if ((phone ?? '').trim().isNotEmpty) 'phone': phone!.trim(),
    'verified': verified,
  };
}

/// A pending `hospital_suggestions/{id}` (admin read only).
@immutable
class HospitalSuggestion {
  const HospitalSuggestion({
    required this.id,
    required this.name,
    required this.address,
    required this.city,
    required this.lat,
    required this.lng,
    this.createdAt,
  });

  final String id;
  final String name;
  final String address;
  final String city;
  final double lat;
  final double lng;
  final DateTime? createdAt;

  factory HospitalSuggestion.fromMap(String id, Map<String, dynamic> m) =>
      HospitalSuggestion(
        id: id,
        name: parseString(m['name']),
        address: parseString(m['address']),
        city: parseString(m['city']),
        lat: parseDouble(m['lat']) ?? 0,
        lng: parseDouble(m['lng']) ?? 0,
        createdAt: parseDate(m['createdAt']),
      );
}

/// A geocoded place (Nominatim or the platform geocoder).
@immutable
class PlaceResult {
  const PlaceResult({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String address;
  final double lat;
  final double lng;
}

/// Lower-cased, single-spaced search key; matches `nameLower` on the server.
String hospitalSearchKey(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Public Nominatim (OpenStreetMap) search, used on Web where the `geocoding`
/// plugin has no implementation, and as a fallback elsewhere.
///
/// Usage policy (operations.osmfoundation.org/policies/nominatim): at most
/// one request per second, an identifying User-Agent / Referer, cache
/// results, no autocomplete. This client throttles to one request per
/// [minInterval], caches per query, and is only called on explicit search.
/// Browsers do not let scripts set User-Agent; there the page's Referer
/// identifies the app.
class NominatimClient {
  NominatimClient({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    this.minInterval = const Duration(milliseconds: 1100),
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client();

  static const String defaultBaseUrl = 'https://nominatim.openstreetmap.org';
  static const String userAgent =
      'BloodConnect/1.0 (blood donation coordination app; Flutter)';

  final http.Client _client;
  final String baseUrl;
  final Duration minInterval;
  final Duration timeout;
  final Map<String, List<PlaceResult>> _cache = {};
  DateTime? _last;

  static Uri buildUri(
    String query, {
    String baseUrl = defaultBaseUrl,
    int limit = 8,
  }) => Uri.parse('$baseUrl/search').replace(
    queryParameters: {
      'format': 'jsonv2',
      'countrycodes': 'pk',
      'limit': '$limit',
      'q': query.trim(),
    },
  );

  /// Parses a `format=jsonv2` search response. Skips entries without valid
  /// coordinates; never throws.
  static List<PlaceResult> parse(String body) {
    try {
      final json = jsonDecode(body);
      if (json is! List) return const [];
      final out = <PlaceResult>[];
      for (final e in json) {
        if (e is! Map) continue;
        final lat = double.tryParse('${e['lat']}');
        final lng = double.tryParse('${e['lon']}');
        if (lat == null || lng == null || !GeoUtils.isValidLatLng(lat, lng)) {
          continue;
        }
        final display = parseString(e['display_name']).trim();
        var name = parseString(e['name']).trim();
        if (name.isEmpty) name = display.split(',').first.trim();
        if (name.isEmpty) continue;
        out.add(PlaceResult(name: name, address: display, lat: lat, lng: lng));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<List<PlaceResult>> search(String query) async {
    final q = query.trim();
    if (q.length < 3) return const [];
    final key = q.toLowerCase();
    final cached = _cache[key];
    if (cached != null) return cached;
    final last = _last;
    if (last != null) {
      final wait = minInterval - DateTime.now().difference(last);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
    }
    _last = DateTime.now();
    final res = await _client
        .get(
          buildUri(q, baseUrl: baseUrl),
          headers: {
            if (!kIsWeb) 'User-Agent': userAgent,
            'Accept': 'application/json',
          },
        )
        .timeout(timeout);
    if (res.statusCode != 200) {
      throw Exception('Place search failed (${res.statusCode})');
    }
    final out = parse(res.body);
    _cache[key] = out;
    return out;
  }
}

/// Hospitals directory, suggestions and blood-drive admin calls.
class HospitalService {
  HospitalService({FirebaseFirestore? db, FirebaseFunctions? functions})
    : _db = db ?? FirebaseFirestore.instance,
      _fnOverride = functions;

  final FirebaseFirestore _db;
  final FirebaseFunctions? _fnOverride;
  FirebaseFunctions get _fn =>
      _fnOverride ??
      FirebaseFunctions.instanceFor(region: FunctionsService.region);

  CollectionReference<Map<String, dynamic>> get _hospitals =>
      _db.collection('hospitals');

  /// Listed hospitals whose name starts with [prefix] (case-insensitive).
  Future<List<HospitalModel>> searchListed(
    String prefix, {
    int limit = 8,
  }) async {
    final key = hospitalSearchKey(prefix);
    if (key.length < 2) return const [];
    final snap = await _hospitals
        .where('nameLower', isGreaterThanOrEqualTo: key)
        .where('nameLower', isLessThan: '$key')
        .orderBy('nameLower')
        .limit(limit)
        .get();
    return snap.docs.map((d) => HospitalModel.fromMap(d.id, d.data())).toList();
  }

  /// Admin list, alphabetical.
  Stream<List<HospitalModel>> streamAll({int limit = 300}) => _hospitals
      .orderBy('nameLower')
      .limit(limit)
      .snapshots()
      .map(
        (s) =>
            s.docs.map((d) => HospitalModel.fromMap(d.id, d.data())).toList(),
      );

  Stream<List<HospitalSuggestion>> streamPendingSuggestions() => _db
      .collection('hospital_suggestions')
      .where('status', isEqualTo: 'pending')
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => HospitalSuggestion.fromMap(d.id, d.data()))
            .toList(),
      );

  /// Admin: all drives, newest start first.
  Stream<List<BloodDriveModel>> streamDrives({int limit = 200}) => _db
      .collection('blood_drives')
      .orderBy('startDate', descending: true)
      .limit(limit)
      .snapshots()
      .map(
        (s) => s.docs
            .map((d) => BloodDriveModel.fromFirestore(d.data(), d.id))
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

  /// Admin: action create | update | delete | set_verified | dismiss_suggestion.
  Future<String> manageHospital(
    String action, {
    String? hospitalId,
    HospitalModel? hospital,
    bool? verified,
    String? suggestionId,
  }) async {
    final out = await _call('manageHospital', {
      'action': action,
      if (hospitalId != null) 'hospitalId': hospitalId,
      if (hospital != null) 'hospital': hospital.toPayload(),
      if (verified != null) 'verified': verified,
      if (suggestionId != null) 'suggestionId': suggestionId,
    });
    return (out['hospitalId'] as String?) ?? '';
  }

  /// Any user: suggest a place that is not in the directory (rate limited).
  Future<void> suggestHospital({
    required String name,
    required String address,
    required double lat,
    required double lng,
  }) => _call('suggestHospital', {
    'name': name.trim(),
    'address': address.trim(),
    'lat': lat,
    'lng': lng,
  });

  /// Admin: action create | update | delete.
  Future<String> manageBloodDrive(
    String action, {
    String? driveId,
    Map<String, dynamic>? drive,
  }) async {
    final out = await _call('manageBloodDrive', {
      'action': action,
      if (driveId != null) 'driveId': driveId,
      if (drive != null) 'drive': drive,
    });
    return (out['driveId'] as String?) ?? '';
  }
}

/// Payload for `manageBloodDrive` from form values (dates sent as UTC ISO).
Map<String, dynamic> bloodDrivePayload({
  required String title,
  required String description,
  required String organizerName,
  required String organizerPhone,
  required String location,
  required double latitude,
  required double longitude,
  required DateTime start,
  required DateTime end,
  required List<String> bloodGroups,
  required int target,
  int current = 0,
}) => {
  'title': title.trim(),
  'description': description.trim(),
  if (organizerName.trim().isNotEmpty) 'organizerName': organizerName.trim(),
  if (organizerPhone.trim().isNotEmpty) 'organizerPhone': organizerPhone.trim(),
  'location': location.trim(),
  'latitude': latitude,
  'longitude': longitude,
  'startDate': start.toUtc().toIso8601String(),
  'endDate': end.toUtc().toIso8601String(),
  'bloodGroupsNeeded': bloodGroups,
  'targetDonations': target,
  'currentDonations': current,
};
