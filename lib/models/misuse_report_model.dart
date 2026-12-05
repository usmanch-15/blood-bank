import 'model_utils.dart';

/// `misuse_reports/{id}` per docs/DATA_CONTRACT.md.
/// Created by any signed-in user (status `pending`); handled by admins
/// through Cloud Functions.
class MisuseReportModel {
  static const List<String> reportTypes = [
    'fraud',
    'misuse',
    'fake_profile',
    'harassment',
    'other',
  ];
  static const List<String> statuses = [
    'pending',
    'investigating',
    'resolved',
    'dismissed',
  ];

  final String id;
  final String reporterId;
  final String? reportedUserId;
  final String? requestId;
  final String reportType;
  final String title;
  final String description;
  final String? evidence;
  final DateTime reportedAt;
  final String status;
  final String? adminNotes;
  final String? adminReviewedBy;
  final DateTime? resolvedAt;

  MisuseReportModel({
    required this.id,
    required this.reporterId,
    this.reportedUserId,
    this.requestId,
    String reportType = 'other',
    this.title = '',
    required this.description,
    this.evidence,
    DateTime? reportedAt,
    String status = 'pending',
    this.adminNotes,
    this.adminReviewedBy,
    this.resolvedAt,
  })  : reportType = reportTypes.contains(reportType) ? reportType : 'other',
        status = statuses.contains(status) ? status : 'pending',
        reportedAt = reportedAt ?? DateTime.now();

  factory MisuseReportModel.fromMap(Map<String, dynamic> json, String id) {
    return MisuseReportModel(
      id: id,
      reporterId: parseString(json['reporterId']),
      reportedUserId: parseNullableString(json['reportedUserId']),
      requestId: parseNullableString(json['requestId']),
      reportType: parseString(json['reportType'], 'other'),
      title: parseString(json['title']),
      description: parseString(json['description']),
      evidence: parseNullableString(json['evidence']),
      reportedAt: parseDate(json['createdAt'] ?? json['reportedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      status: parseString(json['status'], 'pending'),
      adminNotes: parseNullableString(json['adminNotes']),
      adminReviewedBy: parseNullableString(json['adminReviewedBy']),
      resolvedAt: parseDate(json['resolvedAt']),
    );
  }

  factory MisuseReportModel.fromFirestore(
          Map<String, dynamic> json, String id) =>
      MisuseReportModel.fromMap(json, id);

  /// Fields a client may write at create time (matches firestore.rules).
  Map<String, dynamic> toCreateMap() => {
        'reporterId': reporterId,
        if (reportedUserId != null) 'reportedUserId': reportedUserId,
        if (requestId != null) 'requestId': requestId,
        'reportType': reportType,
        'title': title,
        'description': description,
        if (evidence != null) 'evidence': evidence,
        'status': 'pending',
        'createdAt': toTimestamp(reportedAt),
      };

  Map<String, dynamic> toMap() => {
        ...toCreateMap(),
        'status': status,
        'adminNotes': adminNotes,
        'adminReviewedBy': adminReviewedBy,
        'resolvedAt': toTimestamp(resolvedAt),
      };

  Map<String, dynamic> toFirestore() => toMap();

  MisuseReportModel copyWith({
    String? status,
    String? adminNotes,
    String? adminReviewedBy,
    DateTime? resolvedAt,
  }) {
    return MisuseReportModel(
      id: id,
      reporterId: reporterId,
      reportedUserId: reportedUserId,
      requestId: requestId,
      reportType: reportType,
      title: title,
      description: description,
      evidence: evidence,
      reportedAt: reportedAt,
      status: status ?? this.status,
      adminNotes: adminNotes ?? this.adminNotes,
      adminReviewedBy: adminReviewedBy ?? this.adminReviewedBy,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }
}
