import '../models/blood_request_model.dart';
import '../models/enums.dart';
import 'blood_compatibility.dart';
import 'geo_utils.dart';

/// Ranking score: urgencyWeight x 100 − distanceKm (higher = better).
class DonorRanking {
  DonorRanking._();

  static double score({required Urgency urgency, required double distanceKm}) =>
      urgency.weight * 100 - distanceKm;

  /// Convenience: score from raw coordinates. If either side has no
  /// coordinates the distance is treated as [unknownDistanceKm].
  static double scoreFor({
    required Urgency urgency,
    double? fromLat,
    double? fromLng,
    double? toLat,
    double? toLng,
    double unknownDistanceKm = 1000,
  }) {
    final d = distanceOrNull(fromLat, fromLng, toLat, toLng) ??
        unknownDistanceKm;
    return score(urgency: urgency, distanceKm: d);
  }

  static double? distanceOrNull(
      double? lat1, double? lng1, double? lat2, double? lng2) {
    if (!GeoUtils.isValidLatLng(lat1, lng1) ||
        !GeoUtils.isValidLatLng(lat2, lng2)) {
      return null;
    }
    return GeoUtils.haversineKm(lat1!, lng1!, lat2!, lng2!);
  }

  /// Returns a new list sorted by score (descending). Ties are broken by
  /// distance (nearer first), then by original order (stable).
  static List<T> rank<T>(
    Iterable<T> items, {
    required Urgency Function(T) urgencyOf,
    required double Function(T) distanceKmOf,
  }) {
    final indexed = items.toList().asMap().entries.toList();
    indexed.sort((a, b) {
      final da = distanceKmOf(a.value), db = distanceKmOf(b.value);
      final sa = score(urgency: urgencyOf(a.value), distanceKm: da);
      final sb = score(urgency: urgencyOf(b.value), distanceKm: db);
      final c = sb.compareTo(sa);
      if (c != 0) return c;
      final d = da.compareTo(db);
      if (d != 0) return d;
      return a.key.compareTo(b.key);
    });
    return [for (final e in indexed) e.value];
  }
}

/// A request annotated with its distance from the donor and ranking score.
class RankedRequest {
  final BloodRequestModel request;

  /// Null when either side has no coordinates.
  final double? distanceKm;
  final double score;

  const RankedRequest(this.request, this.distanceKm, this.score);
}

/// Filters and ranks open requests for a donor:
/// compatible blood group, discoverable (open, review passed, not expired),
/// within [radiusKm] when both locations are known (requests without a
/// hospital location are kept, ranked as [unknownDistanceKm] away), then
/// sorted by urgencyWeight x 100 − distanceKm.
List<RankedRequest> rankRequestsForDonor(
  Iterable<BloodRequestModel> requests, {
  required String donorBloodGroup,
  double? donorLat,
  double? donorLng,
  double? radiusKm,
  double unknownDistanceKm = 1000,
  DateTime? now,
}) {
  final candidates = <RankedRequest>[];
  for (final r in requests) {
    if (!r.isDiscoverable(now: now)) continue;
    if (!BloodCompatibility.isCompatible(
        donorGroup: donorBloodGroup, patientGroup: r.bloodGroup)) {
      continue;
    }
    final d = DonorRanking.distanceOrNull(
        donorLat, donorLng, r.hospitalLat, r.hospitalLng);
    if (d != null && radiusKm != null && d > radiusKm) continue;
    candidates.add(RankedRequest(
      r,
      d,
      DonorRanking.score(
          urgency: r.urgencyLevel, distanceKm: d ?? unknownDistanceKm),
    ));
  }
  return DonorRanking.rank<RankedRequest>(
    candidates,
    urgencyOf: (c) => c.request.urgencyLevel,
    distanceKmOf: (c) => c.distanceKm ?? unknownDistanceKm,
  );
}
