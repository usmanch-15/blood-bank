import 'model_utils.dart';

/// `notifications/{id}` per docs/DATA_CONTRACT.md.
///
/// Server-written. The owner may only flip `read` (see
/// `FirestoreService.markNotificationRead`).
class NotificationModel {
  final String id;
  final String userId;
  final String title;
  final String body;

  /// e.g. blood_request, request_review, commitment, donation, reward,
  /// eligibility, sos, blood_drive, system.
  final String type;
  final Map<String, dynamic> data;
  final bool read;
  final DateTime createdAt;

  NotificationModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    DateTime? createdAt,
    bool? read,
    Map<String, dynamic>? data,
    @Deprecated('Use read') bool? isRead,
    @Deprecated('Use data[\'relatedId\']') String? relatedId,
  })  : read = read ?? isRead ?? false,
        createdAt = createdAt ?? DateTime.now(),
        data = {
          ...?data,
          if (relatedId != null) 'relatedId': relatedId,
        };

  @Deprecated('Use read')
  bool get isRead => read;

  /// Id of the related request/donation/etc, if any.
  String? get relatedId => parseNullableString(data['relatedId'] ?? data['requestId']);

  factory NotificationModel.fromMap(Map<String, dynamic> json, String id) {
    final data = parseMap(json['data']) ?? <String, dynamic>{};
    if (json['relatedId'] != null && data['relatedId'] == null) {
      data['relatedId'] = json['relatedId'];
    }
    return NotificationModel(
      id: id,
      userId: parseString(json['userId']),
      title: parseString(json['title']),
      body: parseString(json['body']),
      type: parseString(json['type'], 'system'),
      data: data,
      read: parseBool(json['read'] ?? json['isRead']),
      createdAt:
          parseDate(json['createdAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  factory NotificationModel.fromFirestore(Map<String, dynamic> json, String id) =>
      NotificationModel.fromMap(json, id);

  Map<String, dynamic> toMap() => {
        'userId': userId,
        'title': title,
        'body': body,
        'type': type,
        'data': data,
        'read': read,
        'createdAt': toTimestamp(createdAt),
      };

  Map<String, dynamic> toFirestore() => toMap();

  NotificationModel copyWith({bool? read}) => NotificationModel(
        id: id,
        userId: userId,
        title: title,
        body: body,
        type: type,
        data: data,
        read: read ?? this.read,
        createdAt: createdAt,
      );
}

/// Blood drive model for scheduled donation drives
class BloodDriveModel {
  final String id;
  final String title;
  final String description;
  final String? organizerName;
  final String? organizerPhone;
  final String location;
  final double latitude;
  final double longitude;
  final DateTime startDate;
  final DateTime endDate;
  final String? imageUrl;
  final List<String> bloodGroupsNeeded;
  final int targetDonations;
  final int currentDonations;

  BloodDriveModel({
    required this.id,
    required this.title,
    required this.description,
    this.organizerName,
    this.organizerPhone,
    required this.location,
    required this.latitude,
    required this.longitude,
    required this.startDate,
    required this.endDate,
    this.imageUrl,
    required this.bloodGroupsNeeded,
    this.targetDonations = 100,
    this.currentDonations = 0,
  });

  /// Create BloodDriveModel from Firestore document
  factory BloodDriveModel.fromFirestore(Map<String, dynamic> json, String id) {
    return BloodDriveModel(
      id: id,
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      organizerName: json['organizerName'],
      organizerPhone: json['organizerPhone'],
      location: json['location'] ?? '',
      latitude: parseDouble(json['latitude']) ?? 0.0,
      longitude: parseDouble(json['longitude']) ?? 0.0,
      startDate: parseDate(json['startDate']) ?? DateTime.now(),
      endDate: parseDate(json['endDate']) ?? DateTime.now(),
      imageUrl: json['imageUrl'],
      bloodGroupsNeeded:
          List<String>.from(json['bloodGroupsNeeded'] ?? ['O+', 'O-', 'A+']),
      targetDonations: parseInt(json['targetDonations'], 100),
      currentDonations: parseInt(json['currentDonations']),
    );
  }

  /// Convert BloodDriveModel to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'title': title,
      'description': description,
      'organizerName': organizerName,
      'organizerPhone': organizerPhone,
      'location': location,
      'latitude': latitude,
      'longitude': longitude,
      'startDate': startDate,
      'endDate': endDate,
      'imageUrl': imageUrl,
      'bloodGroupsNeeded': bloodGroupsNeeded,
      'targetDonations': targetDonations,
      'currentDonations': currentDonations,
    };
  }
}
