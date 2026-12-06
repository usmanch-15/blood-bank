import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/model_utils.dart';
import '../utils/geo_utils.dart';
import 'functions_service.dart';

/// `live_locations/{requestId}_{donorId}` (DATA_CONTRACT v4).
@immutable
class LiveLocation {
  const LiveLocation({
    required this.requestId,
    required this.donorId,
    required this.requesterId,
    required this.lat,
    required this.lng,
    this.accuracy,
    this.heading,
    this.speed,
    this.updatedAt,
    this.active = false,
    this.stoppedReason,
  });

  final String requestId;
  final String donorId;
  final String requesterId;
  final double lat;
  final double lng;
  final double? accuracy;
  final double? heading;
  final double? speed;
  final DateTime? updatedAt;
  final bool active;
  final String? stoppedReason;

  LatLng get point => LatLng(lat, lng);

  static String idFor(String requestId, String donorId) =>
      '${requestId}_$donorId';

  /// Null when the map has no usable coordinates.
  static LiveLocation? fromMap(Map<String, dynamic>? m) {
    if (m == null) return null;
    final lat = parseDouble(m['lat']);
    final lng = parseDouble(m['lng']);
    if (!GeoUtils.isValidLatLng(lat, lng)) return null;
    return LiveLocation(
      requestId: parseString(m['requestId']),
      donorId: parseString(m['donorId']),
      requesterId: parseString(m['requesterId']),
      lat: lat!,
      lng: lng!,
      accuracy: parseDouble(m['accuracy']),
      heading: parseDouble(m['heading']),
      speed: parseDouble(m['speed']),
      updatedAt: parseDate(m['updatedAt']),
      active: m['active'] == true,
      stoppedReason: m['stoppedReason'] is String ? m['stoppedReason'] as String : null,
    );
  }
}

/// Decides which GPS fixes are written to Firestore (pure, unit-tested).
///
/// A fix is written when it is the first one, or when at least [minInterval]
/// (10 s) passed since the last write AND the donor moved at least
/// [minDistanceM] (25 m). While stationary a heartbeat is written every
/// [heartbeat] (30 s) so the requester can tell the share is still alive.
class LocationThrottle {
  LocationThrottle({
    this.minInterval = const Duration(seconds: 10),
    this.minDistanceM = 25,
    this.heartbeat = const Duration(seconds: 30),
  });

  final Duration minInterval;
  final double minDistanceM;
  final Duration heartbeat;

  LatLng? _lastPoint;
  DateTime? _lastAt;

  DateTime? get lastSentAt => _lastAt;

  bool shouldSend(LatLng p, DateTime now) {
    final lastAt = _lastAt;
    final lastPoint = _lastPoint;
    if (lastAt == null || lastPoint == null) return true;
    final elapsed = now.difference(lastAt);
    if (elapsed >= heartbeat) return true;
    if (elapsed < minInterval) return false;
    final moved = GeoUtils.haversineKm(lastPoint.latitude,
            lastPoint.longitude, p.latitude, p.longitude) *
        1000;
    return moved >= minDistanceM;
  }

  void markSent(LatLng p, DateTime now) {
    _lastPoint = p;
    _lastAt = now;
  }

  void reset() {
    _lastPoint = null;
    _lastAt = null;
  }
}

/// Result of [LiveLocationService.startSharing].
enum ShareStartResult { started, serviceDisabled, permissionDenied, permissionDeniedForever }

/// Travel status + live location sharing for the donor, and the live stream
/// for the requester. One share at a time (a donor has ≤1 active commitment).
///
/// Sharing stops automatically when: the donor taps "I've arrived" or
/// "Stop sharing", the commitment leaves agreed/awaiting_confirmation or
/// travelStatus leaves on_the_way (withdrawn, released, completed), the
/// server deactivates the doc (request closed), or a write is refused by the
/// rules. On Android a foreground-service notification keeps GPS running
/// while the app is in the background (no background-location permission).
class LiveLocationService {
  LiveLocationService._({FirebaseFirestore? db, FirebaseFunctions? functions})
      : _dbOverride = db,
        _fnOverride = functions;

  static final LiveLocationService instance = LiveLocationService._();

  final FirebaseFirestore? _dbOverride;
  final FirebaseFunctions? _fnOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  FirebaseFunctions get _fn =>
      _fnOverride ?? FirebaseFunctions.instanceFor(region: FunctionsService.region);

  /// `{requestId}_{donorId}` currently being shared, or null.
  final ValueNotifier<String?> sharingId = ValueNotifier<String?>(null);

  /// Last GPS fix while sharing (also used for the donor's own route).
  final ValueNotifier<Position?> lastFix = ValueNotifier<Position?>(null);

  /// Human-readable reason of the last automatic stop (for a snackbar).
  final ValueNotifier<String?> lastStopMessage = ValueNotifier<String?>(null);

  final LocationThrottle _throttle = LocationThrottle();
  StreamSubscription<Position>? _positions;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _commitmentSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _liveSub;
  Timer? _heartbeat;
  String? _requestId;
  String? _donorId;
  String? _requesterId;
  bool _writing = false;

  bool isSharing(String requestId, String donorId) =>
      sharingId.value == LiveLocation.idFor(requestId, donorId);

  DocumentReference<Map<String, dynamic>> _ref(String requestId, String donorId) =>
      _db.collection('live_locations').doc(LiveLocation.idFor(requestId, donorId));

  // ------------------------------------------------------------ server calls

  /// `updateTravelStatus({requestId, status})`, status `on_the_way`|`arrived`.
  Future<void> updateTravelStatus(String requestId, String status) async {
    try {
      await _fn
          .httpsCallable('updateTravelStatus')
          .call<Object?>({'requestId': requestId, 'status': status});
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
          e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  // --------------------------------------------------------------- requester

  /// Live position of [donorId] for [requestId] (null until the first fix).
  Stream<LiveLocation?> stream(String requestId, String donorId) =>
      _ref(requestId, donorId)
          .snapshots()
          .map((s) => s.exists ? LiveLocation.fromMap(s.data()) : null);

  // ------------------------------------------------------------------- donor

  /// One-off fix for the donor's own route preview (no sharing).
  static Future<Position?> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) {
        return null;
      }
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 20));
    } catch (_) {
      return null;
    }
  }

  static LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0, // regular fixes; LocationThrottle limits writes
        intervalDuration: const Duration(seconds: 10),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Sharing your live location',
          notificationText:
              'Blood Connect is showing the requester where you are until you arrive. '
              'Open the app and tap "Stop sharing" to stop.',
          notificationChannelName: 'Live location sharing',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      // No UIBackgroundModes=location configured: iOS shares while the app
      // is open only.
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10);
  }

  /// Starts sharing for the donor's commitment on [requestId]. The caller must
  /// have shown the consent dialog. Safe to call again (restarts).
  Future<ShareStartResult> startSharing({
    required String requestId,
    required String donorId,
    required String requesterId,
  }) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return ShareStartResult.serviceDisabled;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) {
      return ShareStartResult.permissionDeniedForever;
    }
    if (perm == LocationPermission.denied) return ShareStartResult.permissionDenied;

    await stopSharing(writeInactive: false);
    _requestId = requestId;
    _donorId = donorId;
    _requesterId = requesterId;
    _throttle.reset();
    lastStopMessage.value = null;
    sharingId.value = LiveLocation.idFor(requestId, donorId);

    _positions = Geolocator.getPositionStream(locationSettings: _settings()).listen(
      _onFix,
      onError: (Object _) =>
          _autoStop('Location became unavailable, so sharing stopped.'),
    );
    _heartbeat = Timer.periodic(const Duration(seconds: 10), (_) {
      final fix = lastFix.value;
      if (fix != null) _onFix(fix, fromTimer: true);
    });

    // Stop when the commitment no longer allows travelling.
    _commitmentSub = _db
        .doc('blood_requests/$requestId/commitments/$donorId')
        .snapshots()
        .listen((s) {
      // A cached snapshot may predate updateTravelStatus; wait for the server.
      if (s.metadata.isFromCache) return;
      final d = s.data();
      final status = d?['status'];
      final travel = d?['travelStatus'];
      if (!s.exists ||
          !(status == 'agreed' || status == 'awaiting_confirmation') ||
          travel != 'on_the_way') {
        _autoStop(travel == 'arrived'
            ? 'You arrived, so live location sharing stopped.'
            : 'Your donation is no longer active, so live location sharing stopped.');
      }
    }, onError: (Object _) {});

    // Stop when the server switched the share off (e.g. request closed).
    var sawActive = false;
    _liveSub = _ref(requestId, donorId).snapshots().listen((s) {
      final active = s.data()?['active'] == true;
      if (active) sawActive = true;
      if (sawActive && s.exists && !active && !s.metadata.hasPendingWrites) {
        _autoStop('Live location sharing was stopped.');
      }
    }, onError: (Object _) {});
    return ShareStartResult.started;
  }

  Future<void> _onFix(Position p, {bool fromTimer = false}) async {
    final requestId = _requestId, donorId = _donorId, requesterId = _requesterId;
    if (requestId == null || donorId == null || requesterId == null) return;
    if (!fromTimer) lastFix.value = p;
    // Heartbeats only re-send a reasonably fresh fix.
    if (fromTimer && DateTime.now().difference(p.timestamp) > const Duration(minutes: 2)) {
      return;
    }
    final point = LatLng(p.latitude, p.longitude);
    final now = DateTime.now();
    if (_writing || !_throttle.shouldSend(point, now)) return;
    _writing = true;
    _throttle.markSent(point, now);
    try {
      // Full set (no merge): the doc holds only the fields the rules allow.
      await _ref(requestId, donorId).set({
        'requestId': requestId,
        'donorId': donorId,
        'requesterId': requesterId,
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy.isFinite ? p.accuracy : null,
        'heading': p.heading.isFinite && p.heading >= 0 ? p.heading : null,
        'speed': p.speed.isFinite && p.speed >= 0 ? p.speed : null,
        'updatedAt': FieldValue.serverTimestamp(),
        'active': true,
      });
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        await _autoStop('Live location sharing is no longer allowed for this request.');
      }
    } catch (_) {
      // Offline: Firestore queues the write; nothing else to do.
    } finally {
      _writing = false;
    }
  }

  Future<void> _autoStop(String message) async {
    if (sharingId.value == null) return;
    lastStopMessage.value = message;
    await stopSharing(writeInactive: true);
  }

  /// Stops GPS + listeners. With [writeInactive] the doc is marked
  /// active=false ("Stop sharing"); errors are ignored (the server trigger
  /// also deactivates it when the commitment ends).
  Future<void> stopSharing({bool writeInactive = true}) async {
    final requestId = _requestId, donorId = _donorId;
    await _positions?.cancel();
    await _commitmentSub?.cancel();
    await _liveSub?.cancel();
    _heartbeat?.cancel();
    _positions = null;
    _commitmentSub = null;
    _liveSub = null;
    _heartbeat = null;
    _requestId = null;
    _donorId = null;
    _requesterId = null;
    sharingId.value = null;
    if (writeInactive && requestId != null && donorId != null) {
      try {
        await _ref(requestId, donorId)
            .update({'active': false, 'updatedAt': FieldValue.serverTimestamp()});
      } catch (_) {
        // Doc missing (no fix yet) or already stopped by the server.
      }
    }
  }
}
