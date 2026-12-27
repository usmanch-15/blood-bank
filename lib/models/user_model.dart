import 'package:cloud_firestore/cloud_firestore.dart';

/// User model for the application
class UserModel {
  final String uid;
  final String email;
  final String? phoneNumber;
  final String name;
  final String role; // donor, receiver, admin
  final String? bloodGroup;
  final String? location;
  final double? latitude;
  final double? longitude;
  final String? profileImageUrl;
  final int rewardPoints;
  final DateTime createdAt;
  final DateTime? lastDonationDate;
  final bool isEligible;
  final String status; // 'pending', 'approved', 'rejected'

  final bool isDonor;
  final bool isReceiver;

  final bool isAvailable;
  final bool locationSharingEnabled;

  final DateTime? nextEligibleDate;

  final bool phoneVerified;

  final DateTime? lastLoginAt;

  UserModel({
    required this.uid,
    required this.email,
    this.phoneNumber,
    required this.name,
    required this.role,
    this.bloodGroup,
    this.location,
    this.latitude,
    this.longitude,
    this.profileImageUrl,
    this.rewardPoints = 0,
    required this.createdAt,
    this.lastDonationDate,
    this.isEligible = true,
    this.status = 'pending',
    this.isDonor = false,
    this.isReceiver = false,
    this.isAvailable = true,
    this.locationSharingEnabled = false,
    this.nextEligibleDate,
    this.phoneVerified = false,
    this.lastLoginAt,
  });

  /// Safely parses Firestore/JSON numeric coordinates without throwing on
  /// null, string, NaN, or infinite values.
  static double? parseCoordinate(dynamic value) {
    double? parsed;
    if (value is num) {
      parsed = value.toDouble();
    } else if (value is String) {
      parsed = double.tryParse(value.trim());
    }
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }

  static int _parseInt(dynamic value, [int fallback = 0]) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  factory UserModel.fromFirestore(Map<String, dynamic> json, String uid) {
    return UserModel(
      uid: uid,
      email: json['email'] ?? '',
      phoneNumber: json['phoneNumber'],
      name: json['name'] ?? '',
      role: json['role'] ?? 'donor',
      bloodGroup: json['bloodGroup'],
      location: json['location'],
      latitude: parseCoordinate(json['latitude']),
      longitude: parseCoordinate(json['longitude']),
      profileImageUrl: json['profileImageUrl'],
      rewardPoints: _parseInt(json['rewardPoints']),
      createdAt: json['createdAt']?.toDate() ?? DateTime.now(),
      lastDonationDate: json['lastDonationDate']?.toDate(),
      isEligible: json['isEligible'] ?? true,
      status: json['status'] ?? 'pending',
      isDonor: json['isDonor'] ?? (json['role'] == 'donor'),
      isReceiver: json['isReceiver'] ?? (json['role'] == 'receiver'),
      isAvailable: json['isAvailable'] ?? true,
      locationSharingEnabled: json['locationSharingEnabled'] == true,
      nextEligibleDate: (json['nextEligibleDate'] as Timestamp?)?.toDate(),
      phoneVerified: json['phoneVerified'] ?? false,
      lastLoginAt: (json['lastLoginAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Convert UserModel to Firestore document — top-level `users/{uid}` doc.
  /// SECURITY: phoneNumber is intentionally OMITTED here — that doc is
  /// readable by any signed-in user, so phone numbers must only ever be
  /// written to users/{uid}/private/contact.
  Map<String, dynamic> toFirestore() {
    return {
      'email': email,
      'name': name,
      'role': role,
      'bloodGroup': bloodGroup,
      'location': location,
      'latitude': latitude,
      'longitude': longitude,
      'profileImageUrl': profileImageUrl,
      'rewardPoints': rewardPoints,
      'createdAt': createdAt,
      'lastDonationDate': lastDonationDate,
      'isEligible': isEligible,
      'status': status,
      'isDonor': isDonor,
      'isReceiver': isReceiver,
      'isAvailable': isAvailable,
      'nextEligibleDate': nextEligibleDate,
      'phoneVerified': phoneVerified,
      'lastLoginAt': lastLoginAt,
    };
  }

  /// Create a copy with updated fields
  UserModel copyWith({
    String? uid,
    String? email,
    String? phoneNumber,
    String? name,
    String? role,
    String? bloodGroup,
    String? location,
    double? latitude,
    double? longitude,
    String? profileImageUrl,
    int? rewardPoints,
    DateTime? createdAt,
    DateTime? lastDonationDate,
    bool? isEligible,
    String? status,
    bool? isDonor,
    bool? isReceiver,
    bool? isAvailable,
    bool? locationSharingEnabled,
    DateTime? nextEligibleDate,
    bool? phoneVerified,
    DateTime? lastLoginAt,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      name: name ?? this.name,
      role: role ?? this.role,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      location: location ?? this.location,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      rewardPoints: rewardPoints ?? this.rewardPoints,
      createdAt: createdAt ?? this.createdAt,
      lastDonationDate: lastDonationDate ?? this.lastDonationDate,
      isEligible: isEligible ?? this.isEligible,
      status: status ?? this.status,
      isDonor: isDonor ?? this.isDonor,
      isReceiver: isReceiver ?? this.isReceiver,
      isAvailable: isAvailable ?? this.isAvailable,
      locationSharingEnabled:
          locationSharingEnabled ?? this.locationSharingEnabled,
      nextEligibleDate: nextEligibleDate ?? this.nextEligibleDate,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
    );
  }
}
