import 'package:cloud_firestore/cloud_firestore.dart';

/// Public profile stored at `users/{uid}` (see docs/DATA_CONTRACT.md).
///
/// Contains NO phone, CNIC or exact location: those live in
/// `users/{uid}/private/contact` ([UserContact]) or are rounded.
class UserModel {
  // ---- enum values (contract) ----
  static const String roleUser = 'user';
  static const String roleAdmin = 'admin';
  static const String statusActive = 'active';
  static const String statusSuspended = 'suspended';
  static const String verificationUnverified = 'unverified';

  /// Default notification preferences written at sign-up.
  static const Map<String, bool> defaultNotificationPrefs = {
    'bloodRequests': true,
    'bloodDrives': true,
    'donationUpdates': true,
  };

  final String uid;
  final String email;
  final String name;
  final String? bloodGroup;
  final String role; // 'user' | 'admin'
  final bool isDonor;
  final bool isReceiver;
  final bool isAvailable;
  final bool shareLocation;
  final double? approxLat;
  final double? approxLng;
  final String? city;
  final String? profileImageUrl;
  final DateTime? lastDonationDate; // server-written
  final int totalDonations; // server-written
  final int rewardPoints; // server-written
  final String accountStatus; // server-written
  final String verificationStatus; // server-written
  final Map<String, bool> notificationPrefs;
  final DateTime? createdAt;
  final DateTime? lastLoginAt;

  /// Phone read from legacy docs that stored it publicly. Never written back.
  final String? _legacyPhone;

  /// v4 server-only field; null on docs created before v4.
  final int? _lifetimePoints;

  /// All points ever earned — decides the tier (redeeming never lowers it).
  /// Pre-v4 docs: their rewardPoints were never spent, so they are lifetime.
  int get lifetimePoints => _lifetimePoints ?? rewardPoints;

  const UserModel({
    required this.uid,
    required this.email,
    required this.name,
    this.bloodGroup,
    this.role = roleUser,
    this.isDonor = false,
    this.isReceiver = false,
    this.isAvailable = true,
    this.shareLocation = false,
    this.approxLat,
    this.approxLng,
    this.city,
    this.profileImageUrl,
    this.lastDonationDate,
    this.totalDonations = 0,
    this.rewardPoints = 0,
    this.accountStatus = statusActive,
    this.verificationStatus = verificationUnverified,
    this.notificationPrefs = defaultNotificationPrefs,
    this.createdAt,
    this.lastLoginAt,
    String? legacyPhone,
    int? lifetimePoints,
  })  : _legacyPhone = legacyPhone,
        _lifetimePoints = lifetimePoints;

  bool get isAdmin => role == roleAdmin;
  bool get isSuspended => accountStatus == statusSuspended;

  // ---------------------------------------------------------------------
  // Legacy getters kept so older screens still compile.
  // ---------------------------------------------------------------------

  /// Phone is no longer stored on the public doc; read [UserContact].
  @Deprecated('Phone lives in users/{uid}/private/contact (UserContact.phone)')
  String? get phoneNumber => _legacyPhone;

  @Deprecated('Use city')
  String? get location => city;

  @Deprecated('Use approxLat')
  double? get latitude => approxLat;

  @Deprecated('Use approxLng')
  double? get longitude => approxLng;

  /// True when no donation in the last 90 days (computed in UTC).
  @Deprecated('Use EligibilityChecker with lastDonationDate')
  bool get isEligible {
    final last = lastDonationDate;
    if (last == null) return true;
    return DateTime.now().toUtc().difference(last.toUtc()).inDays >= 90;
  }

  // ---------------------------------------------------------------------
  // Serialization
  // ---------------------------------------------------------------------

  static DateTime? _toDate(dynamic v) {
    if (v == null) return null;
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    if (v is String) return DateTime.tryParse(v);
    if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
    return null;
  }

  static double? _toDouble(dynamic v) => v is num ? v.toDouble() : null;
  static int _toInt(dynamic v) => v is num ? v.toInt() : 0;

  /// Builds a model from a `users/{uid}` map. Tolerates missing fields and
  /// legacy shapes (`role: 'donor'|'receiver'`, `latitude`, `phoneNumber`...).
  factory UserModel.fromMap(Map<String, dynamic> map, String uid) {
    final rawRole = (map['role'] as String?) ?? roleUser;
    final legacyDonor = rawRole == 'donor';
    final legacyReceiver = rawRole == 'receiver';
    final role = rawRole == roleAdmin ? roleAdmin : roleUser;

    final prefs = <String, bool>{};
    final rawPrefs = map['notificationPrefs'];
    if (rawPrefs is Map) {
      rawPrefs.forEach((k, v) {
        if (k is String && v is bool) prefs[k] = v;
      });
    }

    return UserModel(
      uid: (map['uid'] as String?) ?? uid,
      email: (map['email'] as String?) ?? '',
      name: (map['name'] as String?) ?? '',
      bloodGroup: map['bloodGroup'] as String?,
      role: role,
      isDonor: (map['isDonor'] as bool?) ?? legacyDonor,
      isReceiver: (map['isReceiver'] as bool?) ?? legacyReceiver,
      isAvailable: (map['isAvailable'] as bool?) ?? true,
      shareLocation: (map['shareLocation'] as bool?) ?? false,
      approxLat: _toDouble(map['approxLat'] ?? map['latitude']),
      approxLng: _toDouble(map['approxLng'] ?? map['longitude']),
      city: (map['city'] ?? map['location']) as String?,
      profileImageUrl: map['profileImageUrl'] as String?,
      lastDonationDate: _toDate(map['lastDonationDate']),
      totalDonations: _toInt(map['totalDonations']),
      rewardPoints: _toInt(map['rewardPoints']),
      accountStatus: (map['accountStatus'] as String?) ?? statusActive,
      verificationStatus:
          (map['verificationStatus'] as String?) ?? verificationUnverified,
      notificationPrefs: prefs.isEmpty ? defaultNotificationPrefs : prefs,
      createdAt: _toDate(map['createdAt']),
      lastLoginAt: _toDate(map['lastLoginAt']),
      legacyPhone: (map['phoneNumber'] ?? map['phone']) as String?,
      lifetimePoints: map['lifetimePoints'] is num
          ? (map['lifetimePoints'] as num).toInt()
          : null,
    );
  }

  /// Legacy alias of [UserModel.fromMap].
  factory UserModel.fromFirestore(Map<String, dynamic> json, String uid) =>
      UserModel.fromMap(json, uid);

  factory UserModel.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> doc) =>
      UserModel.fromMap(doc.data() ?? const {}, doc.id);

  /// Full map of the contract fields (dates as Timestamps).
  Map<String, dynamic> toMap() {
    Timestamp? ts(DateTime? d) => d == null ? null : Timestamp.fromDate(d);
    return {
      'uid': uid,
      'email': email,
      'name': name,
      'bloodGroup': bloodGroup,
      'role': role,
      'isDonor': isDonor,
      'isReceiver': isReceiver,
      'isAvailable': isAvailable,
      'shareLocation': shareLocation,
      'approxLat': approxLat,
      'approxLng': approxLng,
      'city': city,
      'profileImageUrl': profileImageUrl,
      'lastDonationDate': ts(lastDonationDate),
      'totalDonations': totalDonations,
      'rewardPoints': rewardPoints,
      'accountStatus': accountStatus,
      'verificationStatus': verificationStatus,
      'notificationPrefs': notificationPrefs,
      'createdAt': ts(createdAt),
      'lastLoginAt': ts(lastLoginAt),
    };
  }

  /// Legacy alias of [toMap].
  Map<String, dynamic> toFirestore() => toMap();

  /// Only the fields a client may change after creation (contract).
  Map<String, dynamic> toClientUpdateMap() => {
    'name': name,
    'bloodGroup': bloodGroup,
    'isDonor': isDonor,
    'isReceiver': isReceiver,
    'isAvailable': isAvailable,
    'shareLocation': shareLocation,
    'approxLat': approxLat,
    'approxLng': approxLng,
    'city': city,
    'profileImageUrl': profileImageUrl,
    'notificationPrefs': notificationPrefs,
  };

  /// The exact document written at sign-up: protected fields at their
  /// create values and server timestamps.
  static Map<String, dynamic> newUserDoc({
    required String uid,
    required String email,
    required String name,
    required String bloodGroup,
    required bool isDonor,
    required bool isReceiver,
  }) => {
    'uid': uid,
    'email': email,
    'name': name,
    'bloodGroup': bloodGroup,
    'role': roleUser,
    'isDonor': isDonor,
    'isReceiver': isReceiver,
    'isAvailable': true,
    'shareLocation': false,
    'approxLat': null,
    'approxLng': null,
    'city': null,
    'profileImageUrl': null,
    'lastDonationDate': null,
    'totalDonations': 0,
    'rewardPoints': 0,
    'accountStatus': statusActive,
    'verificationStatus': verificationUnverified,
    'notificationPrefs': defaultNotificationPrefs,
    'createdAt': FieldValue.serverTimestamp(),
    'lastLoginAt': FieldValue.serverTimestamp(),
  };

  UserModel copyWith({
    String? name,
    String? bloodGroup,
    bool? isDonor,
    bool? isReceiver,
    bool? isAvailable,
    bool? shareLocation,
    double? approxLat,
    double? approxLng,
    String? city,
    String? profileImageUrl,
    DateTime? lastDonationDate,
    int? totalDonations,
    int? rewardPoints,
    String? accountStatus,
    String? verificationStatus,
    Map<String, bool>? notificationPrefs,
    DateTime? lastLoginAt,
  }) {
    return UserModel(
      uid: uid,
      email: email,
      name: name ?? this.name,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      role: role,
      isDonor: isDonor ?? this.isDonor,
      isReceiver: isReceiver ?? this.isReceiver,
      isAvailable: isAvailable ?? this.isAvailable,
      shareLocation: shareLocation ?? this.shareLocation,
      approxLat: approxLat ?? this.approxLat,
      approxLng: approxLng ?? this.approxLng,
      city: city ?? this.city,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      lastDonationDate: lastDonationDate ?? this.lastDonationDate,
      totalDonations: totalDonations ?? this.totalDonations,
      rewardPoints: rewardPoints ?? this.rewardPoints,
      accountStatus: accountStatus ?? this.accountStatus,
      verificationStatus: verificationStatus ?? this.verificationStatus,
      notificationPrefs: notificationPrefs ?? this.notificationPrefs,
      createdAt: createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      legacyPhone: _legacyPhone,
      lifetimePoints: _lifetimePoints,
    );
  }
}

/// Private contact info at `users/{uid}/private/contact` (owner + admin only).
class UserContact {
  final String phone; // normalized +923XXXXXXXXX
  final String? cnic; // 13 digits, no dashes
  final bool phoneVerified;

  const UserContact({
    required this.phone,
    this.cnic,
    this.phoneVerified = false,
  });

  factory UserContact.fromMap(Map<String, dynamic> map) => UserContact(
    phone: (map['phone'] as String?) ?? '',
    cnic: map['cnic'] as String?,
    phoneVerified: (map['phoneVerified'] as bool?) ?? false,
  );

  Map<String, dynamic> toMap() => {
    'phone': phone,
    'cnic': cnic,
    'phoneVerified': phoneVerified,
  };

  UserContact copyWith({String? phone, String? cnic, bool? phoneVerified}) =>
      UserContact(
        phone: phone ?? this.phone,
        cnic: cnic ?? this.cnic,
        phoneVerified: phoneVerified ?? this.phoneVerified,
      );
}
