import 'enums.dart';
import 'model_utils.dart';

/// `blood_requests/{requestId}` per docs/DATA_CONTRACT.md.
///
/// [contactPhone] is NOT part of the public document: it lives in
/// `blood_requests/{id}/private/details` and is written separately by
/// `FirestoreService.createBloodRequest`.
class BloodRequestModel {
  /// Firestore field names written by [toMap]. Must match firestore.rules.
  static const List<String> firestoreFields = [
    'requesterId',
    'requesterName',
    'patientName',
    'patientAge',
    'patientGender',
    'bloodGroup',
    'urgency',
    'unitsNeeded',
    'unitsFulfilled',
    'hospitalName',
    'hospitalAddress',
    'hospitalLat',
    'hospitalLng',
    'notes',
    'requiredBy',
    'status',
    'reviewStatus',
    'isSos',
    'createdAt',
    'updatedAt',
  ];

  final String id;
  final String requesterId;
  final String requesterName;

  final String patientName;
  final int patientAge;
  final String patientGender;

  final String bloodGroup;

  /// Normalised contract value (`critical|urgent|normal|low`).
  final String urgency;
  final int unitsNeeded;

  /// Server-maintained.
  final int unitsFulfilled;

  final String hospitalName;
  final String hospitalAddress;
  final double? hospitalLat;
  final double? hospitalLng;

  final String? notes;
  final DateTime requiredBy;

  /// Normalised contract value (see [RequestStatus]).
  final String status;

  /// Normalised contract value (see [ReviewStatus]).
  final String reviewStatus;
  final bool isSos;

  final DateTime createdAt;
  final DateTime? updatedAt;

  /// Private contact phone (stored in the `private/details` sub-document).
  final String? contactPhone;

  BloodRequestModel({
    required this.id,
    required this.requesterId,
    this.requesterName = '',
    this.patientName = '',
    this.patientAge = 0,
    this.patientGender = '',
    required this.bloodGroup,
    String urgency = 'normal',
    int? unitsNeeded,
    this.unitsFulfilled = 0,
    this.hospitalName = '',
    this.hospitalAddress = '',
    double? hospitalLat,
    double? hospitalLng,
    String? notes,
    required this.requiredBy,
    String status = 'pending',
    String? reviewStatus,
    this.isSos = false,
    DateTime? createdAt,
    this.updatedAt,
    String? contactPhone,
    // ---- Legacy parameters kept so older screens still compile. ----
    @Deprecated('Use unitsNeeded') int? unitsRequired,
    @Deprecated('Use hospitalLat') double? latitude,
    @Deprecated('Use hospitalLng') double? longitude,
    @Deprecated('Use contactPhone') String? contactNumber,
    @Deprecated('Use contactPhone') String? requesterPhone,
    @Deprecated('Use notes') String? reason,
    @Deprecated('Use hospitalAddress') String? location,
    @Deprecated('Server-side only; ignored') DateTime? fulfilledAt,
    @Deprecated('Server-side only; ignored') List<String>? notifiedDonors,
  })  : urgency = Urgency.parse(urgency).value,
        status = RequestStatus.parse(status).value,
        reviewStatus = reviewStatus != null
            ? ReviewStatus.parse(reviewStatus).value
            : ReviewStatus.initialFor(Urgency.parse(urgency)).value,
        unitsNeeded = unitsNeeded ?? unitsRequired ?? 1,
        hospitalLat = hospitalLat ?? latitude,
        hospitalLng = hospitalLng ?? longitude,
        notes = _firstNonEmpty(notes, reason),
        contactPhone = _firstNonEmpty(contactPhone, contactNumber) ??
            _firstNonEmpty(requesterPhone, null),
        createdAt = createdAt ?? DateTime.now();

  static String? _firstNonEmpty(String? a, String? b) {
    if (a != null && a.trim().isNotEmpty) return a.trim();
    if (b != null && b.trim().isNotEmpty) return b.trim();
    return null;
  }

  // ---------------- Typed views ----------------

  Urgency get urgencyLevel => Urgency.parse(urgency);
  RequestStatus get requestStatus => RequestStatus.parse(status);
  ReviewStatus get review => ReviewStatus.parse(reviewStatus);

  int get unitsRemaining =>
      (unitsNeeded - unitsFulfilled).clamp(0, unitsNeeded).toInt();

  bool get hasHospitalLocation => hospitalLat != null && hospitalLng != null;

  /// Open (status) and past its review gate, and not past its deadline.
  bool isDiscoverable({DateTime? now}) =>
      requestStatus.isOpen &&
      review.isVisibleToDonors &&
      !isPastDeadline(now: now);

  bool isPastDeadline({DateTime? now}) =>
      (now ?? DateTime.now()).toUtc().isAfter(requiredBy.toUtc());

  // ---------------- Legacy getters ----------------

  @Deprecated('Use unitsNeeded')
  int get unitsRequired => unitsNeeded;
  @Deprecated('Use hospitalLat')
  double? get latitude => hospitalLat;
  @Deprecated('Use hospitalLng')
  double? get longitude => hospitalLng;
  @Deprecated('Use contactPhone')
  String get contactNumber => contactPhone ?? '';
  @Deprecated('Use contactPhone')
  String get requesterPhone => contactPhone ?? '';
  @Deprecated('Use notes')
  String get reason => notes ?? '';
  @Deprecated('Use hospitalAddress')
  String get location => hospitalAddress;

  // ---------------- Serialisation ----------------

  factory BloodRequestModel.fromMap(Map<String, dynamic> json, String id) {
    final createdAt = parseDate(json['createdAt']);
    return BloodRequestModel(
      id: id,
      requesterId: parseString(json['requesterId']),
      requesterName: parseString(json['requesterName']),
      patientName: parseString(json['patientName']),
      patientAge: parseInt(json['patientAge']),
      patientGender: parseString(json['patientGender']),
      bloodGroup: parseString(json['bloodGroup']),
      urgency: parseString(json['urgency'], 'normal'),
      unitsNeeded: parseInt(json['unitsNeeded'] ?? json['unitsRequired'], 1),
      unitsFulfilled: parseInt(json['unitsFulfilled']),
      hospitalName: parseString(json['hospitalName']),
      hospitalAddress:
          parseString(json['hospitalAddress'] ?? json['location']),
      hospitalLat: parseDouble(json['hospitalLat'] ?? json['latitude']),
      hospitalLng: parseDouble(json['hospitalLng'] ?? json['longitude']),
      notes: parseNullableString(json['notes'] ?? json['reason']),
      requiredBy: parseDate(json['requiredBy']) ??
          createdAt ??
          DateTime.fromMillisecondsSinceEpoch(0),
      status: parseString(json['status'], 'pending'),
      // Legacy docs have no reviewStatus: treat them as already visible.
      reviewStatus: parseString(json['reviewStatus'], 'not_required'),
      isSos: parseBool(json['isSos']),
      createdAt: createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: parseDate(json['updatedAt']),
      contactPhone: parseNullableString(
          json['contactPhone'] ?? json['contactNumber'] ?? json['requesterPhone']),
    );
  }

  /// Legacy alias.
  factory BloodRequestModel.fromFirestore(
          Map<String, dynamic> json, String id) =>
      BloodRequestModel.fromMap(json, id);

  /// Public document fields only (no contact phone). Optional fields that are
  /// null are omitted. Timestamps are written as `Timestamp`.
  Map<String, dynamic> toMap() {
    return {
      'requesterId': requesterId,
      'requesterName': requesterName,
      'patientName': patientName,
      'patientAge': patientAge,
      'patientGender': patientGender,
      'bloodGroup': bloodGroup,
      'urgency': urgency,
      'unitsNeeded': unitsNeeded,
      'unitsFulfilled': unitsFulfilled,
      'hospitalName': hospitalName,
      'hospitalAddress': hospitalAddress,
      if (hospitalLat != null) 'hospitalLat': hospitalLat,
      if (hospitalLng != null) 'hospitalLng': hospitalLng,
      if (notes != null) 'notes': notes,
      'requiredBy': toTimestamp(requiredBy),
      'status': status,
      'reviewStatus': reviewStatus,
      'isSos': isSos,
      'createdAt': toTimestamp(createdAt),
      'updatedAt': toTimestamp(updatedAt ?? createdAt),
    };
  }

  /// Legacy alias.
  Map<String, dynamic> toFirestore() => toMap();

  BloodRequestModel copyWith({
    String? id,
    String? requesterId,
    String? requesterName,
    String? patientName,
    int? patientAge,
    String? patientGender,
    String? bloodGroup,
    String? urgency,
    int? unitsNeeded,
    int? unitsFulfilled,
    String? hospitalName,
    String? hospitalAddress,
    double? hospitalLat,
    double? hospitalLng,
    String? notes,
    DateTime? requiredBy,
    String? status,
    String? reviewStatus,
    bool? isSos,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? contactPhone,
  }) {
    return BloodRequestModel(
      id: id ?? this.id,
      requesterId: requesterId ?? this.requesterId,
      requesterName: requesterName ?? this.requesterName,
      patientName: patientName ?? this.patientName,
      patientAge: patientAge ?? this.patientAge,
      patientGender: patientGender ?? this.patientGender,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      urgency: urgency ?? this.urgency,
      unitsNeeded: unitsNeeded ?? this.unitsNeeded,
      unitsFulfilled: unitsFulfilled ?? this.unitsFulfilled,
      hospitalName: hospitalName ?? this.hospitalName,
      hospitalAddress: hospitalAddress ?? this.hospitalAddress,
      hospitalLat: hospitalLat ?? this.hospitalLat,
      hospitalLng: hospitalLng ?? this.hospitalLng,
      notes: notes ?? this.notes,
      requiredBy: requiredBy ?? this.requiredBy,
      status: status ?? this.status,
      // Re-derive only if urgency changed and caller did not pass one.
      reviewStatus: reviewStatus ??
          (urgency != null ? null : this.reviewStatus),
      isSos: isSos ?? this.isSos,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      contactPhone: contactPhone ?? this.contactPhone,
    );
  }
}
