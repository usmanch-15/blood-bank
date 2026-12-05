import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

import 'geo_utils.dart';

/// Device-location helpers (plugin-backed). Pure math lives in [GeoUtils].
class LocationHelper {
  LocationHelper._();

  /// Current position. Throws a readable [Exception] if services are off or
  /// permission is denied.
  static Future<Position?> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permissions are denied');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception(
          'Location permissions are permanently denied, we cannot request permissions.');
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  /// Current position rounded to 2 decimals (≈1 km) for storing as
  /// `approxLat`/`approxLng` on the user profile.
  static Future<({double lat, double lng})?> getApproximateLocation() async {
    final p = await getCurrentLocation();
    if (p == null) return null;
    return GeoUtils.approximate(p.latitude, p.longitude);
  }

  /// Distance between two coordinates in km (Haversine).
  static double calculateDistance(
          double lat1, double lon1, double lat2, double lon2) =>
      GeoUtils.haversineKm(lat1, lon1, lat2, lon2);

  static bool isWithinRadius(double lat1, double lon1, double lat2,
          double lon2, double radiusKm) =>
      calculateDistance(lat1, lon1, lat2, lon2) <= radiusKm;

  static Future<String?> getAddressFromCoordinates(
      double latitude, double longitude) async {
    try {
      final placemarks = await placemarkFromCoordinates(latitude, longitude);
      if (placemarks.isEmpty) return null;
      final place = placemarks.first;
      return [place.street, place.locality, place.country]
          .where((s) => s != null && s.isNotEmpty)
          .join(', ');
    } catch (_) {
      return null;
    }
  }

  static Future<Position?> getCoordinatesFromAddress(String address) async {
    try {
      final locations = await locationFromAddress(address);
      if (locations.isEmpty) return null;
      final location = locations.first;
      return Position(
        latitude: location.latitude,
        longitude: location.longitude,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
    } catch (_) {
      return null;
    }
  }
}
