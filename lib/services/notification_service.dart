import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'workflow_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../utils/firestore_diagnostics.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._();
  factory NotificationService() => _instance;
  NotificationService._();
  StreamSubscription<String>? _refresh;
  String? _initializedUid;

  Future<bool> hasGrantedPermission() async {
    if (kIsWeb || const bool.fromEnvironment('USE_FIREBASE_EMULATORS')) {
      return true;
    }
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  Future<void> init() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null ||
        uid == _initializedUid ||
        const bool.fromEnvironment('USE_FIREBASE_EMULATORS')) {
      return;
    }
    if (kIsWeb) {
      if (kDebugMode) debugPrint('[fcm] registration skipped platform=web');
      return;
    }
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        if (kDebugMode) {
          debugPrint('[fcm] registration skipped permission=denied');
        }
        return;
      }
      final token = await messaging.getToken().timeout(
        const Duration(seconds: 8),
      );
      if (FirebaseAuth.instance.currentUser?.uid != uid) return;
      if (token != null) await _save(uid, token);
      if (token == null && kDebugMode) {
        debugPrint('[fcm] registration skipped reason=token-unavailable');
      }
      await _refresh?.cancel();
      _refresh = messaging.onTokenRefresh.listen((token) async {
        if (FirebaseAuth.instance.currentUser?.uid != uid) return;
        try {
          await _save(uid, token);
          if (kDebugMode) debugPrint('[fcm] refreshed device token saved');
        } on FirebaseException catch (error) {
          if (error.code == 'permission-denied') rethrow;
          if (kDebugMode) {
            debugPrint('[fcm] token refresh failed code=${error.code}');
          }
        } catch (e) {
          if (kDebugMode) {
            debugPrint('[fcm] token refresh failed errorType=${e.runtimeType}');
          }
        }
      });
      _initializedUid = uid;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') rethrow;
      if (kDebugMode) {
        debugPrint('[fcm] registration failed code=${error.code}');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[fcm] registration failed errorType=${e.runtimeType}');
      }
    }
  }

  Future<String> _deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('notification_device_id');
    if (id == null) {
      id = FirebaseFirestore.instance.collection('device_ids').doc().id;
      await prefs.setString('notification_device_id', id);
    }
    return id;
  }

  Future<void> _save(String uid, String token) async {
    final device = await _deviceId();
    final path = 'users/$uid/devices/$device';
    try {
      await FirebaseFirestore.instance.doc(path).set({
        'fcmToken': token,
        'fcmUpdatedAt': FieldValue.serverTimestamp(),
      });
      if (kDebugMode) debugPrint('[fcm] device token registration saved');
    } on FirebaseException catch (error) {
      if (kDebugMode) {
        debugPrint('[fcm] device token registration failed code=${error.code}');
      }
      logFirestorePermissionDenied(
        error,
        operation: 'set',
        path: path,
        fields: const ['fcmToken', 'fcmUpdatedAt'],
      );
      rethrow;
    }
  }

  Future<void> clearDeviceToken() async {
    await _refresh?.cancel();
    _refresh = null;
    _initializedUid = null;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    try {
      if (uid != null) {
        final path = 'users/$uid/devices/${await _deviceId()}';
        try {
          await FirebaseFirestore.instance.doc(path).delete();
        } on FirebaseException catch (error) {
          logFirestorePermissionDenied(error, operation: 'delete', path: path);
          if (error.code == 'permission-denied') rethrow;
          debugPrint('Token cleanup unavailable: $error');
        }
      }
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') rethrow;
      debugPrint('Token cleanup unavailable: $error');
    } catch (e) {
      debugPrint('Token cleanup unavailable: $e');
    }
    try {
      if (!kIsWeb && !const bool.fromEnvironment('USE_FIREBASE_EMULATORS')) {
        await FirebaseMessaging.instance.deleteToken();
      }
    } catch (e) {
      debugPrint('Device token invalidation unavailable: $e');
    }
  }

  Future<void> sendToUser({
    required String userId,
    required String title,
    required String body,
    String type = 'general',
    String? relatedId,
  }) => sendToUsers(
    userIds: [userId],
    title: title,
    body: body,
    type: type,
    relatedId: relatedId,
  );

  Future<void> sendToUsers({
    required List<String> userIds,
    required String title,
    required String body,
    String type = 'general',
    String? relatedId,
  }) async {
    if (relatedId == null) {
      throw StateError('Create a blood request before notifying donors.');
    }
    await WorkflowService.call('notifyRequest', {
      'requestId': relatedId,
      'userIds': userIds,
    });
  }

  Future<void> markAsRead(String id) async {
    const fields = ['isRead'];
    final path = 'notifications/$id';
    try {
      await FirebaseFirestore.instance.doc(path).update({'isRead': true});
    } on FirebaseException catch (error) {
      logFirestorePermissionDenied(
        error,
        operation: 'update',
        path: path,
        fields: fields,
      );
      rethrow;
    }
  }
}
