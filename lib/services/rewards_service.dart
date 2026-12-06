import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../models/reward_item_model.dart';
import 'functions_service.dart' show ServerActionException;

export 'functions_service.dart' show ServerActionException;

/// Public result of verifyCertificate (never contains private data).
class CertificateVerification {
  const CertificateVerification({
    required this.valid,
    this.reason,
    this.status,
    this.bloodGroup = '',
    this.donationDate,
    this.hospitalName = '',
    this.donorFirstName = '',
  });

  final bool valid;

  /// not_found | cancelled | disputed | invalid (when [valid] is false).
  final String? reason;
  final String? status;
  final String bloodGroup;
  final DateTime? donationDate;
  final String hospitalName;
  final String donorFirstName;

  factory CertificateVerification.fromMap(Map<String, dynamic> m) =>
      CertificateVerification(
        valid: m['valid'] == true,
        reason: m['reason'] as String?,
        status: m['status'] as String?,
        bloodGroup: (m['bloodGroup'] as String?) ?? '',
        donationDate: m['donationDate'] is String
            ? DateTime.tryParse(m['donationDate'] as String)
            : null,
        hospitalName: (m['hospitalName'] as String?) ?? '',
        donorFirstName: (m['donorFirstName'] as String?) ?? '',
      );

  String get message {
    if (valid) return 'Valid donation certificate';
    switch (reason) {
      case 'not_found':
        return 'No donation found for this code';
      case 'cancelled':
        return 'This donation was cancelled — the certificate is not valid';
      case 'disputed':
        return 'This donation is under review — the certificate is on hold';
      default:
        return 'This is not a valid certificate code';
    }
  }
}

/// Dispute reasons accepted by disputeDonation (contract v4).
const Map<String, String> kDisputeReasons = {
  'did_not_happen': 'The donation did not happen',
  'wrong_details': 'The details are wrong',
  'blood_not_received': 'The blood was not received',
  'other': 'Other',
};

/// Client for certificates, disputes and rewards
/// (docs/DATA_CONTRACT.md "v4 — Certificates, disputes, rewards").
class RewardsService {
  RewardsService({FirebaseFunctions? functions, FirebaseFirestore? db})
      : _fnOverride = functions,
        _dbOverride = db;

  static const String region = 'asia-south1';

  final FirebaseFunctions? _fnOverride;
  final FirebaseFirestore? _dbOverride;
  FirebaseFunctions get _fn =>
      _fnOverride ?? FirebaseFunctions.instanceFor(region: region);
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final res = await _fn.httpsCallable(name).call<Object?>(data);
      final out = res.data;
      return out is Map
          ? out.map((k, v) => MapEntry(k.toString(), v))
          : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
          e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  // ------------------------------------------------------------ donations

  Future<CertificateVerification> verifyCertificate(String code) async =>
      CertificateVerification.fromMap(
          await _call('verifyCertificate', {'donationId': code.trim()}));

  Future<void> acknowledgeDonation(String donationId) =>
      _call('acknowledgeDonation', {'donationId': donationId});

  Future<String> disputeDonation(String donationId,
      {required String reason, String details = ''}) async {
    final out = await _call('disputeDonation', {
      'donationId': donationId,
      'reason': reason,
      if (details.trim().isNotEmpty) 'details': details.trim(),
    });
    return (out['reportId'] as String?) ?? '';
  }

  /// Admin: outcome completed | cancelled (cancel reverses points once).
  Future<Map<String, dynamic>> resolveDispute(
          String donationId, String outcome, String note) =>
      _call('adminResolveDispute',
          {'donationId': donationId, 'outcome': outcome, 'note': note});

  // -------------------------------------------------------------- rewards

  Stream<List<RewardItem>> streamActiveCatalog() => _db
      .collection('reward_items')
      .where('active', isEqualTo: true)
      .orderBy('costPoints')
      .snapshots()
      .map((s) =>
          s.docs.map((d) => RewardItem.fromMap(d.data(), d.id)).toList());

  /// Admin: whole catalog.
  Stream<List<RewardItem>> streamCatalog() => _db
      .collection('reward_items')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => RewardItem.fromMap(d.data(), d.id)).toList());

  Stream<List<Redemption>> streamMyRedemptions(String uid, {int limit = 20}) =>
      _db
          .collection('redemptions')
          .where('userId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) =>
              s.docs.map((d) => Redemption.fromMap(d.data(), d.id)).toList());

  Query<Map<String, dynamic>> redemptionsQuery({String? status}) {
    Query<Map<String, dynamic>> q = _db.collection('redemptions');
    if (status != null) q = q.where('status', isEqualTo: status);
    return q.orderBy('createdAt', descending: true);
  }

  Future<String> redeem(String itemId) async {
    final out = await _call('redeemReward', {'itemId': itemId});
    return (out['redemptionId'] as String?) ?? '';
  }

  /// Admin: action create | update | delete.
  Future<String> manageRewardItem(String action,
      {String? itemId, RewardItem? item}) async {
    final out = await _call('manageRewardItem', {
      'action': action,
      if (itemId != null) 'itemId': itemId,
      if (item != null) 'item': item.toPayload(),
    });
    return (out['itemId'] as String?) ?? '';
  }

  /// Admin: status fulfilled | cancelled (cancel refunds points).
  Future<void> updateRedemption(String redemptionId, String status,
          {String note = ''}) =>
      _call('adminUpdateRedemption', {
        'redemptionId': redemptionId,
        'status': status,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      });
}
