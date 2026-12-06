import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../constants/app_constants.dart';
import '../models/blood_request_model.dart';
import '../models/commitment_model.dart';
import '../models/donation_model.dart';
import '../models/enums.dart';
import '../models/misuse_report_model.dart';
import '../models/notification_model.dart';
import '../models/user_model.dart';
import '../utils/blood_compatibility.dart';

/// Thrown when a client tries to do something the data contract reserves for
/// the server (Cloud Functions), or passes invalid input.
class FirestoreServiceException implements Exception {
  final String message;
  final String? code;
  const FirestoreServiceException(this.message, {this.code});
  @override
  String toString() => message;
}

/// Client-side Firestore access, limited to what docs/DATA_CONTRACT.md and
/// firestore.rules allow a signed-in user to do.
///
/// Anything that awards points, changes eligibility, or moves a request or
/// commitment beyond "owner cancels" is server-only and marked
/// `TODO(wave2-functions)`.
class FirestoreService {
  FirestoreService({FirebaseFirestore? firestore, FirebaseFunctions? functions})
      : _injected = firestore,
        _injectedFunctions = functions;

  final FirebaseFirestore? _injected;
  FirebaseFirestore get _db => _injected ?? FirebaseFirestore.instance;
  final FirebaseFunctions? _injectedFunctions;
  FirebaseFunctions get _fn =>
      _injectedFunctions ?? FirebaseFunctions.instanceFor(region: 'asia-south1');

  /// Fields on `users/{uid}` that only the server may change.
  static const Set<String> protectedUserFields = {
    'uid',
    'email',
    'role',
    'lastDonationDate',
    'totalDonations',
    'rewardPoints',
    'lifetimePoints',
    'accountStatus',
    'verificationStatus',
    'createdAt',
  };

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection(AppConstants.usersCollection);
  CollectionReference<Map<String, dynamic>> get _requests =>
      _db.collection(AppConstants.bloodRequestsCollection);
  CollectionReference<Map<String, dynamic>> get _donations =>
      _db.collection(AppConstants.donationsCollection);
  CollectionReference<Map<String, dynamic>> get _notifications =>
      _db.collection(AppConstants.notificationsCollection);

  DocumentReference<Map<String, dynamic>> _requestDetails(String requestId) =>
      _requests
          .doc(requestId)
          .collection(AppConstants.requestPrivateCollection)
          .doc(AppConstants.requestDetailsDoc);

  // ============================== USERS ==============================

  Future<UserModel?> getUser(String uid) async {
    final doc = await _users.doc(uid).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;
    return UserModel.fromFirestore(data, uid);
  }

  /// Live user profile (use for eligibility / points so they refresh after a
  /// server-side donation confirmation).
  Stream<UserModel?> streamUser(String uid) {
    return _users.doc(uid).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : UserModel.fromFirestore(data, uid);
    });
  }

  /// Updates client-editable profile fields. Throws if [data] touches a
  /// server-only field (the rules would reject it anyway).
  Future<void> updateUser(String uid, Map<String, dynamic> data) async {
    final forbidden = data.keys.where(protectedUserFields.contains).toList();
    if (forbidden.isNotEmpty) {
      throw FirestoreServiceException(
        'These fields can only be changed by the server: ${forbidden.join(', ')}',
        code: 'protected-field',
      );
    }
    await _users.doc(uid).update(data);
  }

  // ========================== BLOOD REQUESTS ==========================

  /// A fresh request id. Generate it ONCE when the form opens and reuse it
  /// for retries so submission is idempotent.
  String newRequestId() => _requests.doc().id;

  /// Creates the request through the `createBloodRequest` callable (v4): the
  /// server validates it, applies the 20-per-hour limit and writes
  /// `blood_requests/{id}` + `private/details` (clients can no longer write
  /// requests directly).
  ///
  /// Uses [request.id] (or [requestId]) as the document id; generates one if
  /// both are empty. Status, unitsFulfilled, reviewStatus, isSos and
  /// timestamps are set by the server.
  ///
  /// Idempotent: retrying with the same id after a lost response returns the
  /// id without creating a duplicate or counting against the limit again.
  /// Refusals (validation, rate limit) throw [FirestoreServiceException].
  Future<String> createBloodRequest(BloodRequestModel request,
      {String? requestId}) async {
    final id = (requestId?.isNotEmpty ?? false)
        ? requestId!
        : (request.id.isNotEmpty ? request.id : newRequestId());

    validateNewRequest(request);

    final phone = request.contactPhone;
    final notes = request.notes;
    try {
      await _fn.httpsCallable('createBloodRequest').call<Object?>({
        'requestId': id,
        'requesterName': request.requesterName,
        'patientName': request.patientName,
        'patientAge': request.patientAge,
        if (request.patientGender.isNotEmpty) 'patientGender': request.patientGender,
        'bloodGroup': request.bloodGroup,
        'urgency': request.urgency,
        'unitsNeeded': request.unitsNeeded,
        'hospitalName': request.hospitalName,
        'hospitalAddress': request.hospitalAddress,
        if (request.hospitalLat != null && request.hospitalLng != null) ...{
          'hospitalLat': request.hospitalLat,
          'hospitalLng': request.hospitalLng,
        },
        if (notes != null && notes.isNotEmpty) 'notes': notes,
        'requiredBy': request.requiredBy.millisecondsSinceEpoch,
        if (phone != null && phone.isNotEmpty) 'contactPhone': phone,
      });
    } on FirebaseFunctionsException catch (e) {
      const refusals = {
        'invalid-argument',
        'resource-exhausted',
        'already-exists',
        'failed-precondition',
        'permission-denied',
        'unauthenticated',
      };
      if (refusals.contains(e.code)) {
        throw FirestoreServiceException(
            e.message ?? 'The request was refused.',
            code: e.code);
      }
      rethrow; // network etc.: the form offers a safe retry
    }
    // onRequestCreated notifies compatible donors (or queues admin review).
    return id;
  }

  /// Client-side validation mirroring firestore.rules. Throws
  /// [FirestoreServiceException] on invalid input.
  static void validateNewRequest(BloodRequestModel r, {DateTime? now}) {
    if (r.requesterId.isEmpty) {
      throw const FirestoreServiceException('You must be signed in.');
    }
    if (!BloodCompatibility.isValid(r.bloodGroup)) {
      throw const FirestoreServiceException('Choose a valid blood group.');
    }
    if (r.unitsNeeded < AppConstants.minUnitsPerRequest ||
        r.unitsNeeded > AppConstants.maxUnitsPerRequest) {
      throw const FirestoreServiceException(
          'Units needed must be between 1 and 10.');
    }
    if (r.patientName.trim().isEmpty || r.hospitalName.trim().isEmpty) {
      throw const FirestoreServiceException(
          'Patient name and hospital name are required.');
    }
    if (!r.requiredBy.isAfter(now ?? DateTime.now())) {
      throw const FirestoreServiceException(
          'The required-by date must be in the future.');
    }
  }

  /// Owner cancels their own request. The only status change a client may
  /// make (see firestore.rules).
  Future<void> cancelRequest(String requestId) async {
    // TODO(wave2-functions): an onRequestCancelled trigger releases active
    // commitments and notifies committed donors.
    await _requests.doc(requestId).update({
      'status': RequestStatus.cancelled.value,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// The signed-in user's own requests, newest first.
  /// Index: blood_requests(requesterId ASC, createdAt DESC).
  Stream<List<BloodRequestModel>> streamMyRequests(String uid) {
    return _requests
        .where('requesterId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(_toRequests);
  }

  Stream<BloodRequestModel?> streamRequest(String requestId) {
    return _requests.doc(requestId).snapshots().map((d) {
      final data = d.data();
      return data == null ? null : BloodRequestModel.fromMap(data, d.id);
    });
  }

  /// Contact phone from `private/details`. Readable by the requester, admins
  /// and donors holding an active commitment; returns null when not allowed.
  Future<String?> getRequestContactPhone(String requestId) async {
    try {
      final d = await _requestDetails(requestId).get();
      return d.data()?['contactPhone'] as String?;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') return null;
      rethrow;
    }
  }

  /// Open requests for donor discovery, newest first, filtered client-side to
  /// those visible to donors (review gate, deadline) and, if
  /// [donorBloodGroup] is given, compatible with it.
  ///
  /// Rank the result with `DonorRanking.rankRequestsForDonor`.
  /// Index: blood_requests(status ASC, createdAt DESC).
  ///
  /// TODO(wave2-functions): replace with the `discoverRequests` callable,
  /// which can filter by radius/eligibility server-side and page results.
  Stream<List<BloodRequestModel>> streamOpenRequests({
    String? donorBloodGroup,
    int limit = 100,
  }) {
    return _requests
        .where('status', whereIn: AppConstants.openRequestStatuses)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      return _toRequests(snap)
          .where((r) => r.isDiscoverable(now: now))
          .where((r) =>
              donorBloodGroup == null ||
              BloodCompatibility.isCompatible(
                  donorGroup: donorBloodGroup, patientGroup: r.bloodGroup))
          .toList();
    });
  }

  /// Every request, newest first (admin screens). Donors should use
  /// [streamOpenRequests].
  Stream<List<BloodRequestModel>> getAllBloodRequests() {
    return _requests
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(_toRequests);
  }

  // ====================== COMMITMENTS (read-only) ======================

  /// All commitments on a request (requester / admin view).
  Stream<List<CommitmentModel>> streamCommitments(String requestId) {
    return _requests
        .doc(requestId)
        .collection(AppConstants.commitmentsCollection)
        .snapshots()
        .map((s) => s.docs
            .map((d) => CommitmentModel.fromMap(d.data(),
                requestId: requestId, donorId: d.id))
            .toList());
  }

  /// The donor's own commitment on a request, or null.
  Stream<CommitmentModel?> streamMyCommitment(
      String requestId, String donorId) {
    return _requests
        .doc(requestId)
        .collection(AppConstants.commitmentsCollection)
        .doc(donorId)
        .snapshots()
        .map((d) {
      final data = d.data();
      return data == null
          ? null
          : CommitmentModel.fromMap(data,
              requestId: requestId, donorId: donorId);
    });
  }

  // TODO(wave2-functions): the donor/receiver lifecycle actions below are
  // Cloud Function callables. They are declared here so screens can be wired
  // now; they throw until the functions exist.

  /// Donor commits one unit to a request (callable `acceptRequest`).
  Future<void> acceptRequest(String requestId) => _serverOnly('acceptRequest');

  /// Donor declines / withdraws (callable `withdrawCommitment`).
  Future<void> withdrawCommitment(String requestId) =>
      _serverOnly('withdrawCommitment');

  /// Donor marks "ready / donated" (callable `markDonationReady`).
  Future<void> markDonationReady(String requestId) =>
      _serverOnly('markDonationReady');

  /// Receiver confirms "blood received" for a donor (callable
  /// `confirmDonation`) — creates `donations/{requestId}_{donorId}`, awards
  /// points and sets lastDonationDate server-side.
  Future<void> confirmDonationReceived(String requestId, String donorId) =>
      _serverOnly('confirmDonation');

  Future<void> _serverOnly(String fn) async {
    throw FirestoreServiceException(
      'This action is not available yet (server function "$fn").',
      code: 'unimplemented',
    );
  }

  // ===================== DONATIONS (read-only) =====================

  /// Donation history, newest first.
  /// Index: donations(donorId ASC, donationDate DESC).
  Stream<List<DonationModel>> streamDonationHistory(String donorId) {
    return _donations
        .where('donorId', isEqualTo: donorId)
        .orderBy('donationDate', descending: true)
        .snapshots()
        .map((s) =>
            s.docs.map((d) => DonationModel.fromMap(d.data(), d.id)).toList());
  }

  /// Legacy name.
  Stream<List<DonationModel>> getDonationHistory(String donorId) =>
      streamDonationHistory(donorId);

  // ========================= NOTIFICATIONS =========================

  /// Index: notifications(userId ASC, createdAt DESC).
  Stream<List<NotificationModel>> streamNotifications(String uid,
      {int limit = 50}) {
    return _notifications
        .where('userId', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs
            .map((d) => NotificationModel.fromMap(d.data(), d.id))
            .toList());
  }

  /// The only notification write a client may make.
  Future<void> markNotificationRead(String notificationId) =>
      _notifications.doc(notificationId).update({'read': true});

  // ========================= MISUSE REPORTS =========================

  Future<String> createMisuseReport(MisuseReportModel report) async {
    final ref = report.id.isNotEmpty
        ? _db.collection(AppConstants.misuseReportsCollection).doc(report.id)
        : _db.collection(AppConstants.misuseReportsCollection).doc();
    final data = report.toCreateMap()
      ..['createdAt'] = FieldValue.serverTimestamp();
    await ref.set(data);
    return ref.id;
  }

  // ========================== BLOOD DRIVES ==========================

  Stream<List<BloodDriveModel>> getAllBloodDrives() {
    return _db
        .collection(AppConstants.bloodDrivesCollection)
        .orderBy('startDate')
        .snapshots()
        .map((s) => s.docs
            .map((d) => BloodDriveModel.fromFirestore(d.data(), d.id))
            .toList());
  }

  // =========================== ANALYTICS ===========================

  /// Admin-only (rules deny non-admins reading all donations).
  /// TODO(wave2-functions): replace with an aggregated `getAdminStats`.
  Future<Map<String, dynamic>> getDonationStatistics() async {
    final donations = await _donations.count().get();
    final requests = await _requests.count().get();
    final d = donations.count ?? 0;
    final r = requests.count ?? 0;
    return {
      'totalDonations': d,
      'totalRequests': r,
      'fulfillmentRate': r == 0 ? '0.00' : (d / r * 100).toStringAsFixed(2),
    };
  }

  // ============================ HELPERS ============================

  static List<BloodRequestModel> _toRequests(
          QuerySnapshot<Map<String, dynamic>> snap) =>
      snap.docs.map((d) => BloodRequestModel.fromMap(d.data(), d.id)).toList();
}
