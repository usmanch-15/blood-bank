import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LiveLocationService {
  LiveLocationService._();

  static final instance = LiveLocationService._();

  final isSharing = ValueNotifier(false);
  final lastError = ValueNotifier<String?>(null);
  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _locationSubscription;
  DocumentReference<Map<String, dynamic>>? _locationRef;
  String? _requestId;
  DateTime? _lastPublishedAt;
  bool _publishing = false;

  Future<void> startSharing({
    required String requestId,
    required String donorId,
    required String requesterId,
  }) async {
    if (kIsWeb) {
      throw StateError('Live location sharing is supported on mobile only.');
    }
    if (FirebaseAuth.instance.currentUser?.uid != donorId) {
      throw StateError('Sign in as the assigned donor to share your location.');
    }
    if (_requestId == requestId && isSharing.value) return;

    await _ensurePermission();
    await _stopLocalTracking();
    lastError.value = null;
    _requestId = requestId;
    _lastPublishedAt = null;
    final ref = FirebaseFirestore.instance.doc(
      'live_locations/${requestId}_$donorId',
    );
    _locationRef = ref;
    _locationSubscription = ref.snapshots().listen(
      (snapshot) {
        if (snapshot.exists && snapshot.data()?['active'] != true) {
          unawaited(_stopLocalTracking());
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        lastError.value = 'Live location status could not be read: $error';
        unawaited(_stopLocalTracking());
      },
    );

    final settings =
        defaultTargetPlatform == TargetPlatform.android
            ? AndroidSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 15,
              intervalDuration: const Duration(seconds: 10),
              foregroundNotificationConfig: const ForegroundNotificationConfig(
                notificationTitle: 'Blood Connect location sharing',
                notificationText:
                    'Sharing your trip location with the requester',
                enableWakeLock: true,
              ),
            )
            : const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 15,
            );
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: settings,
    ).listen(
      (position) =>
          unawaited(_publishPosition(position, requesterId: requesterId)),
      onError: (Object error, StackTrace stackTrace) {
        lastError.value = 'Location updates stopped: $error';
        unawaited(_stopLocalTracking());
      },
    );
    isSharing.value = true;
  }

  Future<void> stopSharing() async {
    final ref = _locationRef;
    await _stopLocalTracking();
    if (ref == null) return;

    final snapshot = await ref.get();
    if (snapshot.exists && snapshot.data()?['active'] == true) {
      await ref.update({
        'active': false,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> stopLocalTracking() => _stopLocalTracking();

  Future<void> _publishPosition(
    Position position, {
    required String requesterId,
  }) async {
    if (position.latitude < 23.5 ||
        position.latitude > 37.1 ||
        position.longitude < 60.8 ||
        position.longitude > 77.9) {
      lastError.value = 'Live location sharing is limited to Pakistan.';
      await _stopLocalTracking();
      return;
    }

    final now = DateTime.now();
    if (_publishing ||
        (_lastPublishedAt != null &&
            now.difference(_lastPublishedAt!) < const Duration(seconds: 10))) {
      return;
    }

    final ref = _locationRef;
    final requestId = _requestId;
    if (ref == null || requestId == null) return;

    _publishing = true;
    _lastPublishedAt = now;
    final data = <String, dynamic>{
      'requestId': requestId,
      'donorId': FirebaseAuth.instance.currentUser!.uid,
      'requesterId': requesterId,
      'lat': position.latitude,
      'lng': position.longitude,
      'updatedAt': FieldValue.serverTimestamp(),
      'active': true,
    };
    if (position.accuracy.isFinite) data['accuracy'] = position.accuracy;
    if (position.heading.isFinite) data['heading'] = position.heading;
    if (position.speed.isFinite) data['speed'] = position.speed;

    try {
      await ref.set(data);
    } on FirebaseException catch (error) {
      lastError.value =
          'Location update failed (${error.code}): ${error.message}';
      await _stopLocalTracking();
    } finally {
      _publishing = false;
    }
  }

  Future<void> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Enable location services to share your trip.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw StateError(
        'Location permission is required to share your trip location.',
      );
    }
  }

  Future<void> _stopLocalTracking() async {
    await _positionSubscription?.cancel();
    await _locationSubscription?.cancel();
    _positionSubscription = null;
    _locationSubscription = null;
    _locationRef = null;
    _requestId = null;
    isSharing.value = false;
  }
}
