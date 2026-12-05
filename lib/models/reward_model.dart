import '../utils/reward_tiers.dart';
import 'model_utils.dart';

/// Read-only reward summary for a donor.
///
/// Points live on `users/{uid}.rewardPoints` (server-written); this model is a
/// view over them. Use [RewardModel.fromPoints] to build it from a user doc.
class RewardModel {
  final String id;
  final String donorId;
  final int totalPoints;
  final int totalDonations;
  final List<Certificate> certificates;
  final DateTime lastUpdated;

  RewardModel({
    required this.id,
    required this.donorId,
    required this.totalPoints,
    this.totalDonations = 0,
    this.certificates = const [],
    DateTime? lastUpdated,
    @Deprecated('Derived from totalPoints; ignored') String? tier,
  }) : lastUpdated = lastUpdated ?? DateTime.now();

  factory RewardModel.fromPoints({
    required String donorId,
    required int points,
    int totalDonations = 0,
  }) =>
      RewardModel(
        id: donorId,
        donorId: donorId,
        totalPoints: points,
        totalDonations: totalDonations,
      );

  RewardTier get rewardTier => RewardTier.forPoints(totalPoints);
  TierProgress get progress => TierProgress.forPoints(totalPoints);

  /// Lowercase tier value (bronze/silver/gold/platinum).
  String get tier => rewardTier.value;

  /// Kept for existing callers.
  static String getTierFromPoints(int points) =>
      RewardTier.forPoints(points).value;

  factory RewardModel.fromMap(Map<String, dynamic> json, String id) {
    return RewardModel(
      id: id,
      donorId: parseString(json['donorId'], id),
      totalPoints: parseInt(json['totalPoints'] ?? json['rewardPoints']),
      totalDonations: parseInt(json['totalDonations']),
      certificates: (json['certificates'] is List)
          ? (json['certificates'] as List)
              .whereType<Map>()
              .map((c) => Certificate.fromMap(Map<String, dynamic>.from(c)))
              .toList()
          : const [],
      lastUpdated: parseDate(json['lastUpdated']),
    );
  }

  factory RewardModel.fromFirestore(Map<String, dynamic> json, String id) =>
      RewardModel.fromMap(json, id);

  Map<String, dynamic> toMap() => {
        'donorId': donorId,
        'totalPoints': totalPoints,
        'totalDonations': totalDonations,
        'certificates': certificates.map((c) => c.toMap()).toList(),
        'lastUpdated': toTimestamp(lastUpdated),
        'tier': tier,
      };

  Map<String, dynamic> toFirestore() => toMap();
}

/// Certificate for achievements.
class Certificate {
  final String id;
  final String title;
  final String description;
  final String? imageUrl;
  final DateTime issuedDate;
  final String criteria;

  Certificate({
    required this.id,
    required this.title,
    required this.description,
    this.imageUrl,
    required this.issuedDate,
    required this.criteria,
  });

  factory Certificate.fromMap(Map<String, dynamic> map) {
    return Certificate(
      id: parseString(map['id']),
      title: parseString(map['title']),
      description: parseString(map['description']),
      imageUrl: parseNullableString(map['imageUrl']),
      issuedDate:
          parseDate(map['issuedDate']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      criteria: parseString(map['criteria']),
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'description': description,
        'imageUrl': imageUrl,
        'issuedDate': toTimestamp(issuedDate),
        'criteria': criteria,
      };
}
