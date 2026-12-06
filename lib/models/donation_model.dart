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

  /// v4: donor acknowledged the record (acknowledgeDonation).
  final DateTime? acknowledgedAt;

  /// v4 dispute fields (disputeDonation / adminResolveDispute).
  final DateTime? disputedAt;
  final String? disputedBy;
  final String? disputedByRole;
  final String? disputeReason;
  final String? disputeDetails;
  final String? disputeReportId;
  final String? disputeOutcome;
  final DateTime? disputeResolvedAt;
  final String? disputeResolutionNote;
  final bool pointsReversed;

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
    this.acknowledgedAt,
    this.disputedAt,
    this.disputedBy,
    this.disputedByRole,
    this.disputeReason,
    this.disputeDetails,
    this.disputeReportId,
    this.disputeOutcome,
    this.disputeResolvedAt,
    this.disputeResolutionNote,
    this.pointsReversed = false,
    @Deprecated('Use hospitalName') String? location,
  })  : hospitalName = hospitalName ?? location ?? '',
        status = DonationStatus.parse(status).value;

  /// Fixed document id that prevents double credit.
  static String docIdFor(String requestId, String donorId) =>
      '${requestId}_$donorId';

  DonationStatus get donationStatus => DonationStatus.parse(status);

  bool get isCompleted => donationStatus == DonationStatus.completed;
  bool get isAcknowledged => acknowledgedAt != null;

  /// A certificate exists only for a completed (confirmed, undisputed) donation.
  bool get hasCertificate => isCompleted;

  /// Mirrors the server's disputeBlocker: completed, never admin-reviewed,
  /// and [uid] is the donor or the requester.
  bool canDispute(String uid) =>
      isCompleted &&
      disputeResolvedAt == null &&
      (uid == donorId || uid == requesterId);

  bool canAcknowledge(String uid) =>
      isCompleted && !isAcknowledged && uid == donorId;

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
      acknowledgedAt: parseDate(json['acknowledgedAt']),
      disputedAt: parseDate(json['disputedAt']),
      disputedBy: parseNullableString(json['disputedBy']),
      disputedByRole: parseNullableString(json['disputedByRole']),
      disputeReason: parseNullableString(json['disputeReason']),
      disputeDetails: parseNullableString(json['disputeDetails']),
      disputeReportId: parseNullableString(json['disputeReportId']),
      disputeOutcome: parseNullableString(json['disputeOutcome']),
      disputeResolvedAt: parseDate(json['disputeResolvedAt']),
      disputeResolutionNote:
          parseNullableString(json['disputeResolutionNote']),
      pointsReversed: json['pointsReversed'] == true,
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
