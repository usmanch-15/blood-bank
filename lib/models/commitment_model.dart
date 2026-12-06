import 'enums.dart';
import 'model_utils.dart';

/// `blood_requests/{requestId}/commitments/{donorId}` — server-written.
/// One donor commits one unit. The document id is the donor uid.
class CommitmentModel {
  final String requestId;
  final String donorId;
  final String donorName;
  final String donorBloodGroup;

  /// Normalised contract value (see [CommitmentStatus]).
  final String status;

  final DateTime? acceptedAt;
  final DateTime? agreedAt;
  final DateTime? readyAt;
  final DateTime? completedAt;
  final DateTime? updatedAt;

  /// v4 live location: `none` | `on_the_way` | `arrived` (missing = none).
  /// Server-written by updateTravelStatus.
  final String travelStatus;
  final DateTime? onTheWayAt;
  final DateTime? arrivedAt;

  CommitmentModel({
    required this.requestId,
    required this.donorId,
    this.donorName = '',
    this.donorBloodGroup = '',
    String status = 'accepted',
    this.acceptedAt,
    this.agreedAt,
    this.readyAt,
    this.completedAt,
    this.updatedAt,
    String travelStatus = 'none',
    this.onTheWayAt,
    this.arrivedAt,
  })  : status = CommitmentStatus.parse(status).value,
        travelStatus = (travelStatus == 'on_the_way' || travelStatus == 'arrived')
            ? travelStatus
            : 'none';

  bool get isOnTheWay => travelStatus == 'on_the_way';
  bool get hasArrived => travelStatus == 'arrived';

  CommitmentStatus get commitmentStatus => CommitmentStatus.parse(status);
  bool get isActive => commitmentStatus.isActive;

  factory CommitmentModel.fromMap(
    Map<String, dynamic> json, {
    required String requestId,
    required String donorId,
  }) {
    return CommitmentModel(
      requestId: parseString(json['requestId'], requestId),
      donorId: parseString(json['donorId'], donorId),
      donorName: parseString(json['donorName']),
      donorBloodGroup: parseString(json['donorBloodGroup']),
      status: parseString(json['status'], 'accepted'),
      acceptedAt: parseDate(json['acceptedAt']),
      agreedAt: parseDate(json['agreedAt']),
      readyAt: parseDate(json['readyAt']),
      completedAt: parseDate(json['completedAt']),
      updatedAt: parseDate(json['updatedAt']),
      travelStatus: parseString(json['travelStatus'], 'none'),
      onTheWayAt: parseDate(json['onTheWayAt']),
      arrivedAt: parseDate(json['arrivedAt']),
    );
  }

  Map<String, dynamic> toMap() => {
        'requestId': requestId,
        'donorId': donorId,
        'donorName': donorName,
        'donorBloodGroup': donorBloodGroup,
        'status': status,
        'acceptedAt': toTimestamp(acceptedAt),
        'agreedAt': toTimestamp(agreedAt),
        'readyAt': toTimestamp(readyAt),
        'completedAt': toTimestamp(completedAt),
        'updatedAt': toTimestamp(updatedAt),
        'travelStatus': travelStatus,
        'onTheWayAt': toTimestamp(onTheWayAt),
        'arrivedAt': toTimestamp(arrivedAt),
      };
}
