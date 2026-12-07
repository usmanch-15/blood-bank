import 'dart:async';

import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/call_session_model.dart';
import 'functions_service.dart';

/// RTC credentials from `getVoiceCallToken` (1 h token).
class CallToken {
  const CallToken({
    required this.appId,
    required this.token,
    required this.channel,
    required this.uid,
  });
  final String appId;
  final String token;
  final String channel;
  final int uid;

  factory CallToken.fromMap(Map<String, dynamic> m) => CallToken(
        appId: m['appId']?.toString() ?? '',
        token: m['token']?.toString() ?? '',
        channel: m['channel']?.toString() ?? '',
        uid: (m['uid'] as num?)?.toInt() ?? 0,
      );
}

/// Voice calls (docs/DATA_CONTRACT.md v4): callables for the session
/// lifecycle + Firestore streams. Audio itself is [CallEngine].
class CallService {
  CallService({FirebaseFirestore? db, FirebaseFunctions? functions})
      : _db = db ?? FirebaseFirestore.instance,
        _fn = functions ??
            FirebaseFunctions.instanceFor(region: FunctionsService.region);

  final FirebaseFirestore _db;
  final FirebaseFunctions _fn;

  CollectionReference<Map<String, dynamic>> get _sessions =>
      _db.collection('callSessions');

  Future<Map<String, dynamic>> _call(
      String name, Map<String, dynamic> data) async {
    try {
      final res = await _fn.httpsCallable(name).call<Object?>(data);
      final out = res.data;
      return out is Map ? Map<String, dynamic>.from(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
          e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  /// Rings [calleeId]. Returns the new call id.
  Future<String> startCall(
      {required String requestId, required String calleeId}) async {
    final out = await _call('createVoiceCallSession',
        {'requestId': requestId, 'calleeId': calleeId});
    return out['callId']?.toString() ?? '';
  }

  Future<CallToken> token(String callId) async =>
      CallToken.fromMap(await _call('getVoiceCallToken', {'callId': callId}));

  Future<void> accept(String callId) =>
      _call('updateVoiceCallSession', {'callId': callId, 'action': 'accept'});

  Future<void> reject(String callId) =>
      _call('updateVoiceCallSession', {'callId': callId, 'action': 'reject'});

  Future<void> end(String callId) =>
      _call('updateVoiceCallSession', {'callId': callId, 'action': 'end'});

  Stream<CallSessionModel?> streamSession(String callId) =>
      _sessions.doc(callId).snapshots().map((d) =>
          d.exists ? CallSessionModel.fromMap(d.data()!, d.id) : null);

  /// My calls (made + received), newest first. Two queries merged
  /// (rules allow `callerId == uid` and `calleeId == uid`).
  Stream<List<CallSessionModel>> streamHistory(String uid, {int limit = 100}) {
    Stream<List<CallSessionModel>> q(String field) => _sessions
        .where(field, isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((s) => s.docs
            .map((d) => CallSessionModel.fromMap(d.data(), d.id))
            .toList());
    return combineCallHistory(q('callerId'), q('calleeId'), limit: limit);
  }
}

/// Combines the two history streams: emits once both have delivered, then on
/// every change of either. Errors are forwarded.
Stream<List<CallSessionModel>> combineCallHistory(
  Stream<List<CallSessionModel>> asCaller,
  Stream<List<CallSessionModel>> asCallee, {
  int limit = 100,
}) {
  late StreamController<List<CallSessionModel>> controller;
  StreamSubscription<List<CallSessionModel>>? a;
  StreamSubscription<List<CallSessionModel>>? b;
  List<CallSessionModel>? la;
  List<CallSessionModel>? lb;
  void emit() {
    if (la != null && lb != null) {
      controller.add(mergeCallHistory(la!, lb!, limit: limit));
    }
  }

  controller = StreamController<List<CallSessionModel>>(
    onListen: () {
      a = asCaller.listen((l) {
        la = l;
        emit();
      }, onError: controller.addError);
      b = asCallee.listen((l) {
        lb = l;
        emit();
      }, onError: controller.addError);
    },
    onCancel: () async {
      await a?.cancel();
      await b?.cancel();
    },
  );
  return controller.stream;
}

/// The audio commands the engine must run for the user's current mute /
/// speaker choice. Pure (unit-tested): [CallEngine] applies it right before
/// `joinChannel` and again on join success, so a choice made while the call
/// was still ringing or connecting is never lost (B1: the UI must never say
/// "muted" while the microphone is live).
@immutable
class CallAudioPlan {
  const CallAudioPlan({required this.muteLocalAudio, required this.speakerphone});

  /// `muteLocalAudioStream(muteLocalAudio)`.
  final bool muteLocalAudio;

  /// `setDefaultAudioRouteToSpeakerphone` before join,
  /// `setEnableSpeakerphone` once joined.
  final bool speakerphone;

  factory CallAudioPlan.of({required bool muted, required bool speaker}) =>
      CallAudioPlan(muteLocalAudio: muted, speakerphone: speaker);

  @override
  bool operator ==(Object other) =>
      other is CallAudioPlan &&
      other.muteLocalAudio == muteLocalAudio &&
      other.speakerphone == speakerphone;

  @override
  int get hashCode => Object.hash(muteLocalAudio, speakerphone);
}

/// Thin wrapper around the Agora RTC engine for one audio call: mic
/// permission, join with a server token, mute / speaker, token renewal and
/// leave. Not unit-testable (native SDK); exercised on real devices only.
class CallEngine extends ChangeNotifier {
  CallEngine({required this.callId, CallService? service})
      : _serviceOverride = service;

  final String callId;
  final CallService? _serviceOverride;
  // Lazy so the engine's pure state (mute / speaker) works without Firebase.
  late final CallService _service = _serviceOverride ?? CallService();
  RtcEngine? _engine;

  bool joined = false;
  bool remoteJoined = false;
  bool remoteLeft = false;
  bool muted = false;
  bool speaker = false;
  String? error;
  bool _disposed = false;

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Asks for the microphone. False when denied.
  static Future<bool> ensureMicPermission() async {
    if (!supported) return false;
    final status = await Permission.microphone.request();
    return status.isGranted;
  }

  /// Gets a token and joins the call's channel (audio only).
  Future<void> join() async {
    if (_engine != null) return;
    if (!supported) {
      error = 'Voice calls work in the Android and iOS app.';
      _notify();
      return;
    }
    if (!await ensureMicPermission()) {
      error = 'Microphone permission is needed for calls.';
      _notify();
      return;
    }
    try {
      final t = await _service.token(callId);
      if (_disposed) return;
      final engine = createAgoraRtcEngine();
      _engine = engine;
      await engine.initialize(RtcEngineContext(
        appId: t.appId,
        channelProfile: ChannelProfileType.channelProfileCommunication,
        audioScenario: AudioScenarioType.audioScenarioChatroom,
      ));
      engine.registerEventHandler(RtcEngineEventHandler(
        onJoinChannelSuccess: (_, _) {
          joined = true;
          _notify();
          // Re-apply whatever the user chose while connecting.
          unawaited(_applyAudio(joined: true));
        },
        onUserJoined: (_, _, _) {
          remoteJoined = true;
          remoteLeft = false;
          _notify();
        },
        onUserOffline: (_, _, _) {
          remoteJoined = false;
          remoteLeft = true;
          _notify();
        },
        onTokenPrivilegeWillExpire: (_, _) => _renewToken(),
        onRequestToken: (_) => _renewToken(),
        onError: (err, msg) => debugPrint('Agora error $err $msg'),
      ));
      await engine.enableAudio();
      await _applyAudio(joined: false);
      await engine.joinChannel(
        token: t.token,
        channelId: t.channel,
        uid: t.uid,
        options: const ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          channelProfile: ChannelProfileType.channelProfileCommunication,
          publishMicrophoneTrack: true,
          autoSubscribeAudio: true,
        ),
      );
    } on ServerActionException catch (e) {
      error = e.message;
      _notify();
    } catch (e) {
      debugPrint('CallEngine.join failed: $e');
      error = 'Could not connect the call.';
      _notify();
    }
  }

  Future<void> _renewToken() async {
    try {
      final t = await _service.token(callId);
      await _engine?.renewToken(t.token);
    } catch (e) {
      debugPrint('CallEngine: token renewal failed ($e)');
    }
  }

  CallAudioPlan get audioPlan => CallAudioPlan.of(muted: muted, speaker: speaker);

  /// Applies [audioPlan] to the engine (no-op before the engine exists; the
  /// plan is applied when it is created and again once joined).
  Future<void> _applyAudio({required bool joined}) async {
    final e = _engine;
    if (e == null) return;
    final plan = audioPlan;
    try {
      await e.muteLocalAudioStream(plan.muteLocalAudio);
      if (joined) {
        await e.setEnableSpeakerphone(plan.speakerphone);
      } else {
        await e.setDefaultAudioRouteToSpeakerphone(plan.speakerphone);
      }
    } catch (err) {
      debugPrint('CallEngine: applying audio settings failed ($err)');
    }
  }

  Future<void> toggleMute() async {
    muted = !muted;
    _notify();
    await _applyAudio(joined: joined);
  }

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    _notify();
    await _applyAudio(joined: joined);
  }

  /// Leaves the channel and frees the engine. Safe to call twice.
  Future<void> leave() async {
    final e = _engine;
    _engine = null;
    joined = false;
    if (e == null) return;
    try {
      await e.leaveChannel();
      await e.release();
    } catch (err) {
      debugPrint('CallEngine.leave: $err');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(leave());
    super.dispose();
  }
}
