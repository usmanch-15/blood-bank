import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import '../../models/call_session_model.dart';
import '../../services/call_service.dart';
import 'voice_call_screen.dart';

bool get _callKitSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Shows the system full-screen incoming-call UI (ringtone) for an
/// `incoming_call` push. Safe in the FCM background isolate.
Future<void> showIncomingCallKit(Map<String, dynamic> data) async {
  if (!_callKitSupported) return;
  final call = IncomingCallData.fromPush(data);
  if (call == null) return;
  final remaining = call.remainingRingMs(DateTime.now());
  if (remaining <= 0) return;
  try {
    await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
      id: call.callId,
      nameCaller: call.callerName,
      appName: 'Blood Connect',
      handle: call.requestBloodGroup.isEmpty
          ? 'Blood Connect voice call'
          : '${call.requestBloodGroup} blood request',
      type: 0, // audio
      duration: remaining,
      missedCallNotification: const NotificationParams(
        showNotification: true,
        isShowCallback: false,
        subtitle: 'Missed call',
      ),
      extra: <String, dynamic>{
        'callId': call.callId,
        'callerName': call.callerName,
        'requestId': call.requestId,
      },
      android: const AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#B71C1C',
        actionColor: '#4CAF50',
        textColor: '#ffffff',
        incomingCallNotificationChannelName: 'Incoming calls',
        missedCallNotificationChannelName: 'Missed calls',
        isShowCallID: false,
        isShowFullLockedScreen: true,
        textAccept: 'Accept',
        textDecline: 'Decline',
      ),
      ios: const IOSParams(
        handleType: 'generic',
        supportsVideo: false,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'voiceChat',
        supportsDTMF: false,
        supportsHolding: false,
        supportsGrouping: false,
        supportsUngrouping: false,
        ringtonePath: 'system_ringtone_default',
      ),
    ));
  } catch (e) {
    debugPrint('showIncomingCallKit failed: $e');
  }
}

/// Glue between incoming-call pushes, the system call UI
/// (flutter_callkit_incoming) and [VoiceCallScreen].
class IncomingCallHandler {
  IncomingCallHandler._();
  static final IncomingCallHandler instance = IncomingCallHandler._();

  /// The call currently shown in a [VoiceCallScreen] (avoids duplicates).
  String? activeCallId;

  /// Call ids accepted from the system UI while a screen was already open.
  final ValueNotifier<String?> acceptedFromSystem = ValueNotifier(null);

  GlobalKey<NavigatorState>? _nav;
  StreamSubscription<CallEvent?>? _events;
  CallService? _service;
  CallService get _svc => _service ??= CallService();

  /// Starts listening to system call events. Call once after sign-in.
  void attach(GlobalKey<NavigatorState> navigatorKey) {
    _nav = navigatorKey;
    if (!_callKitSupported || _events != null) return;
    try {
      _events = FlutterCallkitIncoming.onEvent.listen(_onEvent);
    } catch (e) {
      debugPrint('IncomingCallHandler: events unavailable ($e)');
    }
    unawaited(_openAcceptedOnLaunch());
  }

  void _onEvent(CallEvent? event) {
    switch (event) {
      case CallEventActionCallAccept(:final callKitParams):
        _openCall(callKitParams.id, callKitParams.nameCaller ?? '', autoAccept: true);
      case CallEventActionCallDecline(:final callKitParams):
        unawaited(_svc.reject(callKitParams.id).catchError((Object _) {}));
      default:
        break;
    }
  }

  /// App launched by tapping Accept on the system UI while it was killed.
  Future<void> _openAcceptedOnLaunch() async {
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      for (final c in calls) {
        if (c.isAccepted) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          _openCall(c.id, c.nameCaller ?? '', autoAccept: true);
          return;
        }
      }
    } catch (e) {
      debugPrint('IncomingCallHandler: activeCalls failed ($e)');
    }
  }

  /// Foreground `incoming_call` push: ring with the system UI and open the
  /// in-app incoming call screen.
  Future<void> onForegroundPush(Map<String, dynamic> data) async {
    final call = IncomingCallData.fromPush(data);
    if (call == null || call.remainingRingMs(DateTime.now()) <= 0) return;
    await showIncomingCallKit(data);
    _openCall(call.callId, call.callerName, autoAccept: false);
  }

  void _openCall(String callId, String name, {required bool autoAccept}) {
    if (callId.isEmpty) return;
    if (activeCallId == callId) {
      if (autoAccept) acceptedFromSystem.value = callId;
      return;
    }
    final nav = _nav?.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute<void>(
      builder: (_) => VoiceCallScreen(
          callId: callId, otherName: name, autoAccept: autoAccept),
    ));
  }

  /// Stops the system ringing / ongoing-call notification.
  Future<void> endSystemCall(String callId) async {
    if (!_callKitSupported) return;
    try {
      await FlutterCallkitIncoming.endCall(callId);
    } catch (_) {}
  }

  Future<void> markConnected(String callId) async {
    if (!_callKitSupported) return;
    try {
      await FlutterCallkitIncoming.setCallConnected(callId);
    } catch (_) {}
  }
}
