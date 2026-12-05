import '../constants/app_constants.dart';
import 'enums.dart';
import 'model_utils.dart';

/// `donations/{requestId}_{donorId}` — server-written only.
class DonationModel {
  final String id;
  final String donorId;
  final String requesterId;
  final String? requestId;
  final String bloodGroup;
  final String hospitalName;
  final DateTime donationDate;
  final int pointsEarned;

  /// Normalised contract value (see [DonationStatus]).
  final String status;

  /// Optional display extras (legacy).
  final String donorName;
  final String? certificateUrl;

  DonationModel({
    required this.id,
    required this.donorId,
    this.requesterId = '',
    this.requestId,
    required this.bloodGroup,
    String? hospitalName,
    required this.donationDate,
    this.pointsEarned = AppConstants.pointsPerDonation,
    String status = 'completed',
    this.donorName = '',
    this.certificateUrl,
    @Deprecated('Use hospitalName') String? location,
  })  : hospitalName = hospitalName ?? location ?? '',
        status = DonationStatus.parse(status).value;

  /// Fixed document id that prevents double credit.
  static String docIdFor(String requestId, String donorId) =>
      '${requestId}_$donorId';

  DonationStatus get donationStatus => DonationStatus.parse(status);

  @Deprecated('Use hospitalName')
  String get location => hospitalName;

  factory DonationModel.fromMap(Map<String, dynamic> json, String id) {
    return DonationModel(
      id: id,
      donorId: parseString(json['donorId']),
      requesterId: parseString(json['requesterId']),
      requestId: parseNullableString(json['requestId']),
      bloodGroup: parseString(json['bloodGroup']),
      hospitalName: parseString(json['hospitalName'] ?? json['location']),
      donationDate: parseDate(json['donationDate']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      pointsEarned:
          parseInt(json['pointsEarned'], AppConstants.pointsPerDonation),
      status: parseString(json['status'], 'completed'),
      donorName: parseString(json['donorName']),
      certificateUrl: parseNullableString(json['certificateUrl']),
    );
  }

  /// Legacy alias.
  factory DonationModel.fromFirestore(Map<String, dynamic> json, String id) =>
      DonationModel.fromMap(json, id);

  /// For tests / Cloud Function parity only — the client never writes donations.
  Map<String, dynamic> toMap() => {
        'donorId': donorId,
        'requesterId': requesterId,
        'requestId': requestId,
        'bloodGroup': bloodGroup,
        'hospitalName': hospitalName,
        'donationDate': toTimestamp(donationDate),
        'pointsEarned': pointsEarned,
        'status': status,
        if (donorName.isNotEmpty) 'donorName': donorName,
        if (certificateUrl != null) 'certificateUrl': certificateUrl,
      };

  /// Legacy alias.
  Map<String, dynamic> toFirestore() => toMap();
}
