import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/hospital_model.dart';
import 'workflow_service.dart';

class HospitalSuggestion {
  const HospitalSuggestion({
    required this.id,
    required this.name,
    required this.address,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.status,
    this.createdAt,
  });

  final String id;
  final String name;
  final String address;
  final String city;
  final double latitude;
  final double longitude;
  final String status;
  final DateTime? createdAt;

  factory HospitalSuggestion.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? const <String, dynamic>{};
    final createdAt = data['createdAt'];
    return HospitalSuggestion(
      id: document.id,
      name: data['name'] is String ? data['name'] as String : '',
      address: data['address'] is String ? data['address'] as String : '',
      city: data['city'] is String ? data['city'] as String : '',
      latitude: (data['lat'] as num?)?.toDouble() ?? 0,
      longitude: (data['lng'] as num?)?.toDouble() ?? 0,
      status: data['status'] is String ? data['status'] as String : 'pending',
      createdAt: createdAt is Timestamp ? createdAt.toDate() : null,
    );
  }
}

class HospitalService {
  HospitalService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  Stream<List<HospitalModel>> streamHospitals() => _db
      .collection('hospitals')
      .orderBy('name')
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs
                .map(HospitalModel.fromDocument)
                .whereType<HospitalModel>()
                .toList(),
      );

  Stream<List<HospitalSuggestion>> streamSuggestions() => _db
      .collection('hospital_suggestions')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.docs.map(HospitalSuggestion.fromDocument).toList(),
      );

  Future<String> manageHospital(
    String action, {
    String? hospitalId,
    Map<String, dynamic>? hospital,
    bool? verified,
    String? suggestionId,
  }) async {
    final result = await WorkflowService.call('manageHospital', {
      'action': action,
      if (hospitalId != null) 'hospitalId': hospitalId,
      if (hospital != null) 'hospital': hospital,
      if (verified != null) 'verified': verified,
      if (suggestionId != null) 'suggestionId': suggestionId,
    });
    final id = result['hospitalId'];
    return id is String ? id : '';
  }

  Future<void> suggestHospital({
    required String name,
    required String address,
    required String city,
    required double latitude,
    required double longitude,
  }) async {
    await WorkflowService.call('suggestHospital', {
      'name': name.trim(),
      'address': address.trim(),
      'city': city.trim(),
      'lat': latitude,
      'lng': longitude,
    });
  }

  Future<String> manageBloodDrive(
    String action, {
    String? driveId,
    Map<String, dynamic>? drive,
  }) async {
    final result = await WorkflowService.call('manageBloodDrive', {
      'action': action,
      if (driveId != null) 'driveId': driveId,
      if (drive != null) 'drive': drive,
    });
    final id = result['driveId'];
    return id is String ? id : '';
  }
}

Map<String, dynamic> bloodDrivePayload({
  required String title,
  required String description,
  required String organizerName,
  required String organizerPhone,
  required String location,
  required double latitude,
  required double longitude,
  required DateTime start,
  required DateTime end,
  required List<String> bloodGroups,
  required int target,
  int current = 0,
}) => {
  'title': title.trim(),
  'description': description.trim(),
  if (organizerName.trim().isNotEmpty) 'organizerName': organizerName.trim(),
  if (organizerPhone.trim().isNotEmpty) 'organizerPhone': organizerPhone.trim(),
  'location': location.trim(),
  'latitude': latitude,
  'longitude': longitude,
  'startDate': start.toUtc().toIso8601String(),
  'endDate': end.toUtc().toIso8601String(),
  'bloodGroupsNeeded': bloodGroups,
  'targetDonations': target,
  'currentDonations': current,
};
