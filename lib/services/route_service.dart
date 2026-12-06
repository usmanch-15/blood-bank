import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../utils/geo_utils.dart';

/// A driving route (or a straight-line fallback) between two points.
@immutable
class RouteResult {
  const RouteResult({
    required this.points,
    required this.distanceKm,
    required this.duration,
    required this.isFallback,
    required this.computedAt,
  });

  /// Polyline to draw (OSRM geometry, or just [from, to] for the fallback).
  final List<LatLng> points;
  final double distanceKm;

  /// Driving time, or null when unavailable (fallback).
  final Duration? duration;

  /// True when OSRM failed and this is a straight line.
  final bool isFallback;
  final DateTime computedAt;

  bool get hasEta => duration != null;
}

/// Driving routes from the public OSRM demo server
/// (`router.project-osrm.org`). It has NO uptime guarantee and a fair-use
/// policy, so every call has a timeout and falls back to a straight line
/// with "ETA unavailable". Use [RouteTracker] to throttle requests.
class RouteService {
  RouteService({
    http.Client? client,
    this.baseUrl = defaultBaseUrl,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client ?? http.Client();

  static const String defaultBaseUrl = 'https://router.project-osrm.org';

  final http.Client _client;
  final String baseUrl;
  final Duration timeout;

  static Uri buildUri(LatLng from, LatLng to,
          {String baseUrl = defaultBaseUrl}) =>
      Uri.parse('$baseUrl/route/v1/driving/'
          '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
          '?overview=full&geometries=geojson');

  /// Parses an OSRM `route` response body. Returns null when the body is not
  /// a usable route (code != Ok, no routes, bad geometry).
  static RouteResult? parseOsrm(String body, {DateTime? now}) {
    try {
      final json = jsonDecode(body);
      if (json is! Map || json['code'] != 'Ok') return null;
      final routes = json['routes'];
      if (routes is! List || routes.isEmpty || routes.first is! Map) return null;
      final r = routes.first as Map;
      final distance = r['distance'];
      final duration = r['duration'];
      final geometry = r['geometry'];
      if (distance is! num || duration is! num || geometry is! Map) return null;
      final coords = geometry['coordinates'];
      if (coords is! List) return null;
      final points = <LatLng>[];
      for (final c in coords) {
        if (c is List && c.length >= 2 && c[0] is num && c[1] is num) {
          final lng = (c[0] as num).toDouble();
          final lat = (c[1] as num).toDouble();
          if (GeoUtils.isValidLatLng(lat, lng)) points.add(LatLng(lat, lng));
        }
      }
      if (points.length < 2) return null;
      return RouteResult(
        points: List.unmodifiable(points),
        distanceKm: distance.toDouble() / 1000,
        duration: Duration(seconds: duration.round()),
        isFallback: false,
        computedAt: now ?? DateTime.now(),
      );
    } on FormatException {
      return null;
    }
  }

  /// Straight-line (Haversine) fallback with no ETA.
  static RouteResult straightLine(LatLng from, LatLng to, {DateTime? now}) =>
      RouteResult(
        points: List.unmodifiable([from, to]),
        distanceKm: GeoUtils.haversineKm(
            from.latitude, from.longitude, to.latitude, to.longitude),
        duration: null,
        isFallback: true,
        computedAt: now ?? DateTime.now(),
      );

  /// Never throws: on any failure returns [straightLine].
  Future<RouteResult> route(LatLng from, LatLng to) async {
    try {
      final res = await _client.get(buildUri(from, to, baseUrl: baseUrl),
          headers: const {
            // OSRM demo server policy: identify the application.
            if (!kIsWeb) 'User-Agent': 'BloodConnect/1.0 (final-year project)',
          }).timeout(timeout);
      if (res.statusCode == 200) {
        final parsed = parseOsrm(res.body);
        if (parsed != null) return parsed;
      }
    } catch (_) {
      // Timeout, offline, DNS, rate limit… fall through.
    }
    return straightLine(from, to);
  }

  void close() => _client.close();
}

/// Decides when to ask OSRM again and keeps the last result (cache).
///
/// Re-routes when: there is no route yet, the destination changed, the donor
/// moved more than [rerouteDistanceM] (150 m) since the last route, or
/// [rerouteInterval] (30 s) passed AND the donor moved at least
/// [minMoveM] (or the last attempt was a fallback, to retry OSRM).
/// Never more often than [minInterval].
class RouteTracker {
  RouteTracker(this._service, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final RouteService _service;
  final DateTime Function() _clock;

  static const rerouteInterval = Duration(seconds: 30);
  static const minInterval = Duration(seconds: 5);
  static const double rerouteDistanceM = 150;
  static const double minMoveM = 25;

  RouteResult? _last;
  LatLng? _lastFrom;
  LatLng? _lastTo;
  DateTime? _lastAt;
  Future<RouteResult>? _inFlight;

  RouteResult? get last => _last;

  static double metersBetween(LatLng a, LatLng b) =>
      GeoUtils.haversineKm(a.latitude, a.longitude, b.latitude, b.longitude) *
      1000;

  /// Pure decision (exposed for tests).
  static bool shouldReroute({
    required LatLng from,
    required LatLng to,
    required LatLng? lastFrom,
    required LatLng? lastTo,
    required DateTime? lastAt,
    required bool lastWasFallback,
    required DateTime now,
  }) {
    if (lastAt == null || lastFrom == null || lastTo == null) return true;
    if (metersBetween(lastTo, to) > 1) return true;
    final elapsed = now.difference(lastAt);
    if (elapsed < minInterval) return false;
    final moved = metersBetween(lastFrom, from);
    if (moved > rerouteDistanceM) return true;
    if (elapsed >= rerouteInterval && (moved >= minMoveM || lastWasFallback)) {
      return true;
    }
    return false;
  }

  /// Returns the cached route when fresh enough, otherwise asks OSRM.
  /// Concurrent calls share one request.
  Future<RouteResult> update(LatLng from, LatLng to) {
    final now = _clock();
    final cached = _last;
    if (cached != null &&
        !shouldReroute(
          from: from,
          to: to,
          lastFrom: _lastFrom,
          lastTo: _lastTo,
          lastAt: _lastAt,
          lastWasFallback: cached.isFallback,
          now: now,
        )) {
      return Future.value(cached);
    }
    final inFlight = _inFlight;
    if (inFlight != null) return inFlight;
    _lastFrom = from;
    _lastTo = to;
    _lastAt = now;
    final f = _service.route(from, to).then((r) {
      _last = r;
      return r;
    }).whenComplete(() => _inFlight = null);
    _inFlight = f;
    return f;
  }
}

/// Pure display helpers for live tracking (unit-tested).
class TrackingFormat {
  TrackingFormat._();

  /// A live position older than this is shown with a warning.
  static const staleAfter = Duration(minutes: 2);

  static bool isStale(DateTime? updatedAt, DateTime now) =>
      updatedAt == null || now.difference(updatedAt) > staleAfter;

  static String distance(double km) {
    if (km < 1) {
      final m = (km * 1000 / 10).round() * 10;
      return '${m < 10 ? 10 : m} m';
    }
    return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km';
  }

  static String duration(Duration d) {
    final mins = (d.inSeconds / 60).ceil().clamp(1, 100000);
    if (mins < 60) return '$mins min';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '$h h' : '$h h $m min';
  }

  /// "Arrives in ~12 min · 4.3 km" or "ETA unavailable · ~4.3 km away".
  static String eta(RouteResult r) {
    final d = r.duration;
    if (d == null || r.isFallback) {
      return 'ETA unavailable · ~${distance(r.distanceKm)} away (straight line)';
    }
    return 'Arrives in ~${duration(d)} · ${distance(r.distanceKm)}';
  }

  /// "Updated just now" / "Updated 40 s ago" / "Updated 3 min ago".
  static String lastUpdated(DateTime? updatedAt, DateTime now) {
    if (updatedAt == null) return 'Waiting for first location…';
    final s = now.difference(updatedAt).inSeconds;
    if (s < 10) return 'Updated just now';
    if (s < 60) return 'Updated $s s ago';
    final m = s ~/ 60;
    if (m < 60) return 'Updated $m min ago';
    return 'Updated ${m ~/ 60} h ago';
  }
}
