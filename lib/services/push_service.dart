import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../firebase_options.dart';
import '../l10n/app_localizations.dart';
import '../screens/communication/incoming_call_handler.dart';
import '../screens/notification/notification_navigation.dart';
import '../screens/notification/notification_routing.dart';

/// Background/terminated message handler. Notification payloads are shown by
/// the system tray automatically; tapping one is handled by
/// [PushService] via `getInitialMessage` / `onMessageOpenedApp`.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  // v4 voice calls: data-only push → full-screen incoming-call UI + ringtone.
  if (message.data['type'] == 'incoming_call') {
    await showIncomingCallKit(Map<String, dynamic>.from(message.data));
  }
}

/// Firebase Cloud Messaging glue:
/// - asks for notification permission (Android 13+ / iOS),
/// - stores this device's token in `devices/{uid}.tokens` (server fans out
///   `notifications` docs to these tokens),
/// - shows a SnackBar for foreground messages,
/// - routes notification taps like the in-app inbox.
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  /// Attached to MaterialApp so taps can navigate without a BuildContext.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Attached to MaterialApp for foreground message banners.
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static const String devicesCollection = 'devices';

  /// Registers the background handler. Call once in main() before runApp.
  static void registerBackgroundHandler() {
    if (kIsWeb) return;
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  DocumentReference<Map<String, dynamic>> _deviceDoc(String uid) =>
      FirebaseFirestore.instance.collection(devicesCollection).doc(uid);

  String? _uid;
  String? _token;
  bool _listening = false;
  bool _initialHandled = false;
  StreamSubscription<String>? _refreshSub;

  /// Starts push for the signed-in [uid]. Safe to call repeatedly.
  Future<void> startForUser(String uid) async {
    if (kIsWeb || _uid == uid) return;
    _uid = uid;
    _listenForTaps();
    try {
      final settings = await _messaging.requestPermission();
      final allowed = settings.authorizationStatus ==
              AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (allowed) {
        final token = await _messaging.getToken();
        if (token != null) await _saveToken(uid, token);
        await _refreshSub?.cancel();
        _refreshSub = _messaging.onTokenRefresh.listen((t) {
          final current = _uid;
          if (current != null) unawaited(_saveToken(current, t));
        });
        // After the notification permission (Android 13+): full-screen
        // incoming calls need a separate special access on Android 14+.
        // Short delay so the dialog appears over the dashboard, not the splash.
        unawaited(Future<void>.delayed(const Duration(seconds: 2),
            IncomingCallHandler.instance.ensureFullScreenIntent));
      }
    } catch (e) {
      debugPrint('PushService: token registration failed ($e)');
    }
    await _handleInitialMessage();
  }

  /// Removes this device's token from the user's device list. Call while
  /// still signed in (rules only let the owner write devices/{uid}).
  Future<void> stopForCurrentUser() async {
    final uid = _uid;
    final token = _token;
    _uid = null;
    _token = null;
    await _refreshSub?.cancel();
    _refreshSub = null;
    if (kIsWeb || uid == null) return;
    try {
      if (token != null) {
        await _deviceDoc(uid).set({
          'tokens': FieldValue.arrayRemove([token]),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 5));
      }
      // A fresh token is issued for the next account on this device.
      await _messaging.deleteToken().timeout(const Duration(seconds: 5));
    } catch (e) {
      debugPrint('PushService: token removal failed ($e)');
    }
  }

  Future<void> _saveToken(String uid, String token) async {
    _token = token;
    try {
      await _deviceDoc(uid).set({
        'tokens': FieldValue.arrayUnion([token]),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('PushService: saving token failed ($e)');
    }
  }

  void _listenForTaps() {
    if (_listening) return;
    _listening = true;
    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_openMessage);
    IncomingCallHandler.instance.attach(navigatorKey);
  }

  Future<void> _handleInitialMessage() async {
    if (_initialHandled) return;
    _initialHandled = true;
    try {
      final initial = await _messaging.getInitialMessage();
      if (initial == null) return;
      // Let the dashboard settle before pushing on top of it.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      _openMessage(initial);
    } catch (e) {
      debugPrint('PushService: initial message failed ($e)');
    }
  }

  static NotificationTarget targetFor(RemoteMessage message) {
    final data = Map<String, dynamic>.from(message.data);
    return notificationTargetFor((data['type'] ?? '').toString(), data);
  }

  void _openMessage(RemoteMessage message) {
    final nav = navigatorKey.currentState;
    if (nav == null || _uid == null) return;
    _markRead(message);
    openNotificationTarget(nav, targetFor(message));
  }

  void _markRead(RemoteMessage message) {
    final id = message.data['notificationId']?.toString();
    if (id == null || id.isEmpty) return;
    FirebaseFirestore.instance
        .collection('notifications')
        .doc(id)
        .update({'read': true}).catchError((Object _) {});
  }

  void _showForeground(RemoteMessage message) {
    if (message.data['type'] == 'incoming_call') {
      // Ringtone + system UI, and the in-app incoming call screen.
      unawaited(IncomingCallHandler.instance
          .onForegroundPush(Map<String, dynamic>.from(message.data)));
      return;
    }
    final messenger = messengerKey.currentState;
    if (messenger == null) return;
    final ctx = navigatorKey.currentContext;
    final l = ctx == null
        ? const AppLocalizations(Locale('en'))
        : AppLocalizations.of(ctx);
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        l.t('app.name');
    final body =
        message.notification?.body ?? message.data['body']?.toString() ?? '';
    final target = targetFor(message);
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            if (body.isNotEmpty) Text(body, maxLines: 3),
          ],
        ),
        action: target.destination == NotificationDestination.none
            ? null
            : SnackBarAction(
                label: l.t('push.view'),
                onPressed: () => _openMessage(message),
              ),
      ),
    );
  }
}
