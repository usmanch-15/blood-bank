import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../models/commitment_model.dart';

/// Thin client for the trusted server workflows (Firebase Cloud Functions).
///
/// Every sensitive state change — accepting a request, confirming a donation,
/// awarding points, SOS — goes through here so a modified app cannot cheat.
/// Callable names and payloads are defined in docs/DATA_CONTRACT.md (v2).
class FunctionsService {
  FunctionsService({FirebaseFunctions? functions, FirebaseFirestore? db})
      : _fn = functions ?? FirebaseFunctions.instanceFor(region: region),
        _db = db ?? FirebaseFirestore.instance;

  /// All callables are deployed to this region (closest to Pakistan).
  static const String region = 'asia-south1';

  final FirebaseFunctions _fn;
  final FirebaseFirestore _db;

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final res = await _fn.httpsCallable(name).call<Object?>(data);
      final out = res.data;
      return out is Map ? Map<String, dynamic>.from(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  // ---------------------------------------------------------------- donor side

  /// Donor commits ONE unit to a request. Fails if the donor already holds an
  /// active commitment, is not eligible (90-day rule) or not compatible.
  Future<void> acceptRequest(String requestId) =>
      _call('acceptRequest', {'requestId': requestId});

  /// Donor hides a request from their discovery list.
  Future<void> declineRequest(String requestId) =>
      _call('declineRequest', {'requestId': requestId});

  /// accepted → agreed
  Future<void> agreeToDonate(String requestId) =>
      _call('updateCommitment', {'requestId': requestId, 'action': 'agree'});

  /// agreed → awaiting_confirmation (asks the receiver to confirm)
  Future<void> markReady(String requestId) =>
      _call('updateCommitment', {'requestId': requestId, 'action': 'ready'});

  /// Donor withdraws before completion.
  Future<void> withdraw(String requestId) =>
      _call('updateCommitment', {'requestId': requestId, 'action': 'withdraw'});

  /// Compatible, eligible open requests near the donor, ranked server-side.
  Future<PagedResult> discoverRequests({
    required double lat,
    required double lng,
    double radiusKm = 5,
    String? urgency,
    String? cursor,
    int limit = 20,
  }) async {
    final out = await _call('discoverRequests', {
      'lat': lat,
      'lng': lng,
      'radiusKm': radiusKm,
      if (urgency != null) 'urgency': urgency,
      if (cursor != null) 'cursor': cursor,
      'limit': limit,
    });
    return PagedResult.fromMap(out, 'requests');
  }

  // ------------------------------------------------------------- receiver side

  /// Compatible, available, eligible donors near a point. Locations returned
  /// are already privacy-rounded; `distanceKm` is approximate.
  Future<PagedResult> findDonors({
    required double lat,
    required double lng,
    required String bloodGroup,
    double radiusKm = 5,
    String urgency = 'normal',
    String? requestId,
    String? cursor,
    int limit = 20,
  }) async {
    final out = await _call('findDonors', {
      'lat': lat,
      'lng': lng,
      'bloodGroup': bloodGroup,
      'radiusKm': radiusKm,
      'urgency': urgency,
      if (requestId != null) 'requestId': requestId,
      if (cursor != null) 'cursor': cursor,
      'limit': limit,
    });
    return PagedResult.fromMap(out, 'donors');
  }

  /// Receiver invites a specific donor to one of their requests.
  Future<void> inviteDonor({required String requestId, required String donorId}) =>
      _call('inviteDonor', {'requestId': requestId, 'donorId': donorId});

  /// Receiver releases a committed donor (frees the unit).
  Future<void> releaseDonor({required String requestId, required String donorId}) =>
      _call('releaseDonor', {'requestId': requestId, 'donorId': donorId});

  /// Receiver marks a donor "not ready" for a request (spec 6.4): the donor is
  /// hidden from findDonors for this request and any active commitment is
  /// released. One mark every 5 seconds. Returns true if a commitment was
  /// released.
  Future<bool> markDonorNotReady({
    required String requestId,
    required String donorId,
    String? reason,
  }) async {
    final out = await _call('markDonorNotReady', {
      'requestId': requestId,
      'donorId': donorId,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    });
    return out['released'] == true;
  }

  /// Receiver (or admin) confirms "Blood received". Only valid after the donor
  /// marked ready. Creates donations/{requestId}_{donorId}, +50 points, and
  /// starts the donor's 90-day interval. Returns the donation id.
  Future<String> confirmDonation({required String requestId, required String donorId}) async {
    final out = await _call('confirmDonation', {'requestId': requestId, 'donorId': donorId});
    return (out['donationId'] as String?) ?? '${requestId}_$donorId';
  }

  /// Starts an SOS: server creates sosRequests/{id} + a linked critical request
  /// and alerts donors in widening circles (5, 10, 25, 50 km). Max 3/hour.
  Future<SosResult> createSosAlert({
    required double lat,
    required double lng,
    required String bloodGroup,
    required String hospitalName,
    String hospitalAddress = '',
    int unitsNeeded = 1,
    String patientName = '',
    required String contactPhone,
    String? sosId,
  }) async {
    // [sosId] is generated once per SOS attempt by the caller so a retry
    // after a lost response returns the same SOS instead of a second one.
    final out = await _call('createSosAlert', {
      if (sosId != null) 'sosId': sosId,
      'lat': lat,
      'lng': lng,
      'bloodGroup': bloodGroup,
      'hospitalName': hospitalName,
      'hospitalAddress': hospitalAddress,
      'unitsNeeded': unitsNeeded,
      'patientName': patientName,
      'contactPhone': contactPhone,
    });
    return SosResult(out['sosId'] as String, out['requestId'] as String);
  }

  /// Cancels / resolves an SOS (and cancels its linked request if unfulfilled).
  Future<void> resolveSos(String sosId) => _call('resolveSos', {'sosId': sosId});

  /// Owner closes an open request (spec 5.2 step 7), e.g. "got blood
  /// elsewhere": fulfilled if at least one unit was received, otherwise
  /// cancelled. Active donors are released and chats closed.
  Future<void> closeRequest(String requestId, {String reason = ''}) =>
      _call('closeRequest', {
        'requestId': requestId,
        if (reason.trim().isNotEmpty) 'reason': reason.trim(),
      });

  /// Copies the verified Firebase Auth email into users/{uid}.email after an
  /// email change (verifyBeforeUpdateEmail). Returns true when it changed.
  Future<bool> syncMyEmail() async {
    final out = await _call('syncMyEmail', {});
    return out['updated'] == true;
  }

  // --------------------------------------------------------------------- admin

  /// decision: approve | reject | flag | clarification. Note required.
  Future<void> reviewEmergencyRequest({
    required String requestId,
    required String decision,
    required String note,
  }) =>
      _call('reviewEmergencyRequest', {'requestId': requestId, 'decision': decision, 'note': note});

  // ------------------------------------------------------- reads (no function)

  /// All of this donor's commitments across requests (collection group).
  Stream<List<CommitmentModel>> streamMyCommitments(String donorId) {
    return _db
        .collectionGroup('commitments')
        .where('donorId', isEqualTo: donorId)
        .orderBy('updatedAt', descending: true)
        .limit(50)
        .snapshots()
        .map((s) => s.docs
            .map((d) => CommitmentModel.fromMap(d.data(),
                requestId: d.reference.parent.parent!.id, donorId: d.id))
            .toList());
  }

  /// Direct invitations sent to this donor (collection group `invites`).
  Stream<List<InviteInfo>> streamMyInvites(String donorId) {
    return _db
        .collectionGroup('invites')
        .where('donorId', isEqualTo: donorId)
        .where('status', isEqualTo: 'pending')
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map((s) => s.docs
            .map((d) => InviteInfo(
                  requestId: d.reference.parent.parent!.id,
                  donorId: d.id,
                  requesterName: (d.data()['requesterName'] as String?) ?? '',
                  createdAt: (d.data()['createdAt'] as Timestamp?)?.toDate(),
                ))
            .toList());
  }

  /// One SOS document (status screen).
  Stream<Map<String, dynamic>?> streamSos(String sosId) =>
      _db.collection('sosRequests').doc(sosId).snapshots().map((d) => d.data());
}

class ServerActionException implements Exception {
  ServerActionException(this.code, this.message);
  final String code;
  final String message;
  @override
  String toString() => message;
}

class PagedResult {
  PagedResult(this.items, this.nextCursor);
  final List<Map<String, dynamic>> items;
  final String? nextCursor;

  factory PagedResult.fromMap(Map<String, dynamic> m, String key) {
    final raw = (m[key] as List?) ?? const [];
    return PagedResult(
      raw.map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      m['nextCursor'] as String?,
    );
  }
}

class SosResult {
  SosResult(this.sosId, this.requestId);
  final String sosId;
  final String requestId;
}

class InviteInfo {
  InviteInfo({required this.requestId, required this.donorId, this.requesterName = '', this.createdAt});
  final String requestId;
  final String donorId;
  final String requesterName;
  final DateTime? createdAt;
}
