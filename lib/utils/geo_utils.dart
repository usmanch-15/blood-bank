import 'dart:math' as math;

/// Pure geographic helpers (no plugins).
class GeoUtils {
  GeoUtils._();

  static const double earthRadiusKm = 6371.0088;

  /// Great-circle distance in kilometres (Haversine).
  static double haversineKm(
      double lat1, double lng1, double lat2, double lng2) {
    final dLat = _rad(lat2 - lat1);
    final dLng = _rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(lat1)) *
            math.cos(_rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  /// Rounds a coordinate to [decimals] places (default 2 ≈ 1.1 km) for
  /// privacy before it is stored in a public document.
  static double roundCoordinate(double value, {int decimals = 2}) {
    final f = math.pow(10, decimals).toDouble();
    return (value * f).roundToDouble() / f;
  }

  /// Returns `(approxLat, approxLng)` rounded for privacy.
  static ({double lat, double lng}) approximate(double lat, double lng,
          {int decimals = 2}) =>
      (
        lat: roundCoordinate(lat, decimals: decimals),
        lng: roundCoordinate(lng, decimals: decimals),
      );

  static bool isValidLatLng(double? lat, double? lng) =>
      lat != null &&
      lng != null &&
      lat >= -90 &&
      lat <= 90 &&
      lng >= -180 &&
      lng <= 180;

  static double _rad(double deg) => deg * math.pi / 180;
}
