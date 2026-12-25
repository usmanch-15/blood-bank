import 'package:geolocator/geolocator.dart';
import '../models/donor_model.dart';
import '../utils/location_helper.dart';
import 'workflow_service.dart';

class GeoLocationService {
  Future<Position> getCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) throw Exception('Location services are disabled.');

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied.');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      throw StateError(
        'Location permission is blocked. Open app settings to enable it.',
      );
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
  }

  Future<List<DonorWithDistance>> findCompatibleDonorsWithDistance({
    required double receiverLat,
    required double receiverLng,
    String? bloodGroup,
    double maxRadiusKm = 5,
    String? cursor,
  }) async =>
      (await findCompatibleDonorsPage(
        receiverLat: receiverLat,
        receiverLng: receiverLng,
        bloodGroup: bloodGroup,
        maxRadiusKm: maxRadiusKm,
        cursor: cursor,
      )).donors;

  Future<DonorSearchPage> findCompatibleDonorsPage({
    required double receiverLat,
    required double receiverLng,
    String? bloodGroup,
    double maxRadiusKm = 5,
    String? cursor,
  }) async {
    final normalizedGroup = bloodGroup?.trim();
    final result = await WorkflowService.call('findDonors', {
      'latitude': receiverLat,
      'longitude': receiverLng,
      'bloodGroup':
          (normalizedGroup == null || normalizedGroup.isEmpty)
              ? null
              : normalizedGroup,
      'radiusKm': maxRadiusKm,
      if (cursor != null) 'cursor': cursor,
    });
    final rawDonors = result['donors'];
    final donors = <DonorWithDistance>[];
    if (rawDonors is List) {
      for (final raw in rawDonors) {
        if (raw is! Map) continue;
        final d = Map<String, dynamic>.from(raw);
        final uid = d['uid']?.toString().trim();
        final rawDistance = d['distanceKm'];
        final distanceKm =
            rawDistance is num
                ? rawDistance.toDouble()
                : rawDistance is String
                ? double.tryParse(rawDistance.trim())
                : null;
        if (uid == null ||
            uid.isEmpty ||
            distanceKm == null ||
            !distanceKm.isFinite) {
          continue;
        }
        donors.add(
          DonorWithDistance(
            donor: DonorModel.fromFirestore(d, uid),
            distanceKm: distanceKm,
          ),
        );
      }
    }
    return DonorSearchPage(
      donors: donors,
      cursor: result['cursor']?.toString(),
    );
  }

  Future<List<DonorModel>> findNearbyDonors({
    required double receiverLat,
    required double receiverLng,
    String? bloodGroup,
    double radiusKm = 5,
  }) async =>
      (await findCompatibleDonorsWithDistance(
        receiverLat: receiverLat,
        receiverLng: receiverLng,
        bloodGroup: bloodGroup,
        maxRadiusKm: radiusKm,
      )).map((d) => d.donor).toList();
  Future<List<DonorModel>> findNearbyDonorsWithExpand({
    required double receiverLat,
    required double receiverLng,
    String? bloodGroup,
    List<double> radiiKm = const [5, 10, 25, 50, 100, 250, 500, 1000],
  }) async {
    final all = await findCompatibleDonorsWithDistance(
      receiverLat: receiverLat,
      receiverLng: receiverLng,
      bloodGroup: bloodGroup,
      maxRadiusKm: radiiKm.last,
    );
    for (final radius in radiiKm) {
      final donors =
          all.where((d) => d.distanceKm <= radius).map((d) => d.donor).toList();
      if (donors.isNotEmpty) return donors;
    }
    return [];
  }

  double distanceBetween(double lat1, double lng1, double lat2, double lng2) =>
      LocationHelper.calculateDistance(lat1, lng1, lat2, lng2);
}

class DonorWithDistance {
  final DonorModel donor;
  final double distanceKm;
  DonorWithDistance({required this.donor, required this.distanceKm});
}

class DonorSearchPage {
  final List<DonorWithDistance> donors;
  final String? cursor;
  const DonorSearchPage({required this.donors, this.cursor});
}
