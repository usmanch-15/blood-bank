import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import 'functions_service.dart' show ServerActionException;

export 'functions_service.dart' show ServerActionException;

/// Client for the admin panel (docs/DATA_CONTRACT.md "v3 — Admin").
///
/// Every state change is a callable in functions/src/callables/adminPanel.ts
/// that re-checks `users/{uid}.role == 'admin'` on the server and writes an
/// audit_logs entry. Reads are plain Firestore queries allowed by the rules.
class AdminService {
  AdminService({FirebaseFunctions? functions, FirebaseFirestore? db})
      : _fnOverride = functions,
        _dbOverride = db;

  static const String region = 'asia-south1';

  final FirebaseFunctions? _fnOverride;
  final FirebaseFirestore? _dbOverride;
  FirebaseFunctions get _fn =>
      _fnOverride ?? FirebaseFunctions.instanceFor(region: region);
  FirebaseFirestore get db => _dbOverride ?? FirebaseFirestore.instance;

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final res = await _fn
          .httpsCallable(name,
              options: HttpsCallableOptions(timeout: const Duration(minutes: 5)))
          .call<Object?>(data);
      final out = res.data;
      return out is Map ? _deepMap(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
          e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  static Map<String, dynamic> _deepMap(Map m) =>
      m.map((k, v) => MapEntry(k.toString(), _deep(v)));
  static Object? _deep(Object? v) {
    if (v is Map) return _deepMap(v);
    if (v is List) return v.map(_deep).toList();
    return v;
  }

  // ---------------------------------------------------------------- analytics

  Future<Map<String, dynamic>> analytics({
    DateTime? from,
    DateTime? to,
    String? bloodGroup,
    bool refresh = false,
  }) =>
      _call('adminAnalytics', {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
        if (bloodGroup != null) 'bloodGroup': bloodGroup,
        if (refresh) 'refresh': true,
      });

  // -------------------------------------------------------------------- users

  Future<void> setUserStatus(String uid, String status, {String note = ''}) =>
      _call('adminSetUserStatus', {
        'uid': uid,
        'status': status,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      });

  Future<Map<String, dynamic>> deleteUser(String uid, String note) =>
      _call('adminDeleteUser', {'uid': uid, 'note': note});

  // ----------------------------------------------------------------- requests

  /// decision: approve | reject | flag | clarification (existing callable).
  Future<void> reviewEmergencyRequest(String requestId, String decision, String note) =>
      _call('reviewEmergencyRequest',
          {'requestId': requestId, 'decision': decision, 'note': note});

  /// Requester side: answer an admin's clarification question.
  Future<void> replyEmergencyClarification(String requestId, String note) =>
      _call('replyEmergencyClarification', {'requestId': requestId, 'note': note});

  /// action: close (fulfilled outside the app) | cancel.
  Future<void> requestAction(String requestId, String action, String note) =>
      _call('adminRequestAction',
          {'requestId': requestId, 'action': action, 'note': note});

  // ------------------------------------------------------------- verification

  /// Donor: submit evidence already uploaded to `verification/{uid}/...`.
  Future<String> submitVerification({
    required String documentType,
    required List<String> filePaths,
    String note = '',
  }) async {
    final out = await _call('submitVerification', {
      'documentType': documentType,
      'filePaths': filePaths,
      if (note.trim().isNotEmpty) 'note': note.trim(),
    });
    return (out['verificationId'] as String?) ?? '';
  }

  /// decision: approve | reject | more_info_needed.
  Future<void> reviewVerification(String verificationId, String decision, String note) =>
      _call('reviewVerification',
          {'verificationId': verificationId, 'decision': decision, 'note': note});

  Future<void> revokeVerification(String uid, String note) =>
      _call('revokeVerification', {'uid': uid, 'note': note});

  // ------------------------------------------------------------------ reports

  Future<void> updateReport(String reportId, String status, String note) =>
      _call('adminUpdateReport', {'reportId': reportId, 'status': status, 'note': note});

  // ------------------------------------------------------- broadcasts/banners

  Future<Map<String, dynamic>> sendBroadcast(
          {required String title, required String body, required String audience}) =>
      _call('sendBroadcast', {'title': title, 'body': body, 'audience': audience});

  /// action: create | update | delete. [banner] keys: titleEn, titleUr,
  /// bodyEn, bodyUr, imageUrl, priority, startAt, endAt (ISO), active.
  Future<String> manageBanner(String action,
      {String? bannerId, Map<String, dynamic>? banner}) async {
    final out = await _call('manageAwarenessBanner', {
      'action': action,
      if (bannerId != null) 'bannerId': bannerId,
      if (banner != null) 'banner': banner,
    });
    return (out['bannerId'] as String?) ?? '';
  }

  /// Any signed-in user: counts a banner view / click (once per day).
  Future<void> recordBannerEvent(String bannerId, String event) =>
      _call('recordBannerEvent', {'bannerId': bannerId, 'event': event});

  // ------------------------------------------------------------------- export

  Future<ExportPage> exportPage(String collection, {String? cursor}) async {
    final out = await _call('exportPage', {
      'collection': collection,
      if (cursor != null) 'cursor': cursor,
    });
    final rows = ((out['rows'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return ExportPage(rows, out['nextCursor'] as String?);
  }

  // -------------------------------------------------------------------- reads

  CollectionReference<Map<String, dynamic>> col(String name) => db.collection(name);

  Future<Map<String, dynamic>?> contactOf(String uid) async {
    final d = await db.collection('users').doc(uid).collection('private').doc('contact').get();
    return d.data();
  }
}

class ExportPage {
  ExportPage(this.rows, this.nextCursor);
  final List<Map<String, dynamic>> rows;
  final String? nextCursor;
}
