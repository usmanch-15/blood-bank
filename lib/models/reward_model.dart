import '../utils/reward_tiers.dart';

class RewardModel {
  final String id;
  final String donorId;
  final int totalPoints;
  final int lifetimePoints;
  final List<Certificate> certificates;
  final DateTime lastUpdated;
  final String tier;

  RewardModel({
    required this.id,
    required this.donorId,
    required this.totalPoints,
    required this.certificates,
    required this.lastUpdated,
    int? lifetimePoints,
    this.tier = 'bronze',
  }) : lifetimePoints = lifetimePoints ?? totalPoints;

  static String getTierFromPoints(int points) {
    return RewardTier.forPoints(points).value;
  }

  factory RewardModel.fromFirestore(Map<String, dynamic> json, String id) {
    return RewardModel(
      id: id,
      donorId: json['donorId'] ?? '',
      totalPoints: json['totalPoints'] ?? 0,
      certificates:
          (json['certificates'] as List?)
              ?.map((cert) => Certificate.fromMap(cert))
              .toList() ??
          [],
      lastUpdated: json['lastUpdated']?.toDate() ?? DateTime.now(),
      lifetimePoints: (json['lifetimePoints'] as num?)?.toInt(),
      tier: json['tier'] ?? 'bronze',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'donorId': donorId,
      'totalPoints': totalPoints,
      'lifetimePoints': lifetimePoints,
      'certificates': certificates.map((cert) => cert.toMap()).toList(),
      'lastUpdated': lastUpdated,
      'tier': tier,
    };
  }
}

class Certificate {
  final String id;
  final String title;
  final String description;
  final String? imageUrl;
  final DateTime issuedDate;
  final String criteria;
  final int pointsEarned; // ✅ naya field

  Certificate({
    required this.id,
    required this.title,
    required this.description,
    this.imageUrl,
    required this.issuedDate,
    required this.criteria,
    this.pointsEarned = 0, // ✅ default 0
  });

  factory Certificate.fromMap(Map<String, dynamic> map) {
    return Certificate(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      imageUrl: map['imageUrl'],
      issuedDate: map['issuedDate']?.toDate() ?? DateTime.now(),
      criteria: map['criteria'] ?? '',
      pointsEarned: map['pointsEarned'] ?? 0, // ✅
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'imageUrl': imageUrl,
      'issuedDate': issuedDate,
      'criteria': criteria,
      'pointsEarned': pointsEarned, // ✅
    };
  }
}
