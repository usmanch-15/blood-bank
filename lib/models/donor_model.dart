import 'package:cloud_firestore/cloud_firestore.dart';
import 'user_model.dart';

class DonorModel extends UserModel {
  DonorModel({
    required super.uid,
    required super.email,
    super.phoneNumber,
    required super.name,
    required super.role,
    super.bloodGroup,
    super.location,
    super.latitude,
    super.longitude,
    super.profileImageUrl,
    super.rewardPoints,
    required super.createdAt,
    super.lastDonationDate,
    super.isEligible,
    super.status,
    super.isDonor,
    super.isReceiver,
    super.isAvailable,
    super.locationSharingEnabled,
    super.nextEligibleDate,
    super.phoneVerified,
    super.lastLoginAt,
  });

  factory DonorModel.fromFirestore(Map<String, dynamic> json, String uid) {
    return DonorModel(
      uid: uid,
      email: json['email'] ?? '',
      phoneNumber: json['phoneNumber'],
      name: json['name'] ?? '',
      role: json['role'] ?? 'donor',
      bloodGroup: json['bloodGroup'],
      location: json['location'],
      latitude: UserModel.parseCoordinate(json['latitude']),
      longitude: UserModel.parseCoordinate(json['longitude']),
      profileImageUrl: json['profileImageUrl'],
      rewardPoints:
          json['rewardPoints'] is num
              ? (json['rewardPoints'] as num).toInt()
              : int.tryParse('${json['rewardPoints'] ?? 0}') ?? 0,
      createdAt: json['createdAt']?.toDate() ?? DateTime.now(),
      lastDonationDate: json['lastDonationDate']?.toDate(),
      isEligible: json['isEligible'] ?? true,
      status: json['status'] ?? 'pending',
      isDonor: json['isDonor'] ?? (json['role'] == 'donor'),
      isReceiver: json['isReceiver'] ?? false,
      isAvailable: json['isAvailable'] ?? true,
      locationSharingEnabled: json['locationSharingEnabled'] == true,
      nextEligibleDate: (json['nextEligibleDate'] as Timestamp?)?.toDate(),
      phoneVerified: json['phoneVerified'] ?? false,
      lastLoginAt: (json['lastLoginAt'] as Timestamp?)?.toDate(),
    );
  }

  @override
  DonorModel copyWith({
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
    return DonorModel(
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
