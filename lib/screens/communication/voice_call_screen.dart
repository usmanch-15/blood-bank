import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../models/call_session_model.dart';
import '../../services/call_service.dart';
import '../../services/functions_service.dart';
import 'incoming_call_handler.dart';

/// Starts an in-app voice call and opens the call screen. Shows a SnackBar
/// with the server's reason when the call cannot be placed (not allowed,
/// busy, voice calling not configured, ...).
Future<void> startVoiceCall(
  BuildContext context, {
  required String requestId,
  required String calleeId,
  required String calleeName,
  CallService? service,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  if (!CallEngine.supported) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Voice calls work in the Android and iOS app.')));
    return;
  }
  if (!await CallEngine.ensureMicPermission()) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Allow microphone access to make calls.')));
    return;
  }
  final svc = service ?? CallService();
  try {
    final callId = await svc.startCall(requestId: requestId, calleeId: calleeId);
    if (callId.isEmpty) return;
    await nav.push(MaterialPageRoute<void>(
      builder: (_) => VoiceCallScreen(
          callId: callId, otherName: calleeName, service: svc),
    ));
  } on ServerActionException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not start the call. Please try again.')));
  }
}

/// Ringing / connecting / connected (timer) / ended call UI (spec 6.6).
///
/// The session doc (`callSessions/{callId}`) drives the state: when the
/// other side hangs up or the call is declined / missed, the screen leaves
/// the channel and closes.
class VoiceCallScreen extends StatefulWidget {
  const VoiceCallScreen({
    super.key,
    required this.callId,
    this.otherName = '',
    this.autoAccept = false,
    this.service,
  });

  final String callId;
  final String otherName;

  /// Accepted from the system incoming-call UI: answer immediately.
  final bool autoAccept;
  final CallService? service;

  @override
  State<VoiceCallScreen> createState() => _VoiceCallScreenState();
}

class _VoiceCallScreenState extends State<VoiceCallScreen> {
  late final CallService _svc = widget.service ?? CallService();
  late final CallEngine _engine = CallEngine(callId: widget.callId, service: _svc);
  late final StreamSubscription<CallSessionModel?> _sub;
  final String _me = FirebaseAuth.instance.currentUser?.uid ?? '';

  CallSessionModel? _session;
  bool _accepting = false;
  bool _localEnded = false;
  bool _closing = false;
  bool _joinStarted = false;
  bool _systemCallActive = false;
  String? _endText;
  Timer? _ticker;
  Timer? _ringTimeout;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    IncomingCallHandler.instance.activeCallId = widget.callId;
    _engine.addListener(_onEngine);
    IncomingCallHandler.instance.acceptedFromSystem.addListener(_onSystemAccept);
    _sub = _svc.streamSession(widget.callId).listen(_onSession,
        onError: (Object _) => _finish('Call ended'));
    if (widget.autoAccept) _accept(fromSystem: true);
  }

  @override
  void dispose() {
    if (IncomingCallHandler.instance.activeCallId == widget.callId) {
      IncomingCallHandler.instance.activeCallId = null;
    }
    IncomingCallHandler.instance.acceptedFromSystem.removeListener(_onSystemAccept);
    _ticker?.cancel();
    _ringTimeout?.cancel();
    _sub.cancel();
    _engine.removeListener(_onEngine);
    // Leaving the screen while live hangs up (best effort).
    if (!_localEnded && (_session?.status.isLive ?? false)) {
      unawaited(_svc.end(widget.callId).catchError((Object _) {}));
    }
    _engine.dispose();
    unawaited(IncomingCallHandler.instance.endSystemCall(widget.callId));
    super.dispose();
  }

  /// Accept tapped on the system call UI while this screen was open.
  void _onSystemAccept() {
    if (IncomingCallHandler.instance.acceptedFromSystem.value != widget.callId) return;
    IncomingCallHandler.instance.acceptedFromSystem.value = null;
    _accept(fromSystem: true);
  }

  void _onEngine() {
    if (!mounted) return;
    if (_engine.error != null && !_localEnded) {
      _snack(_engine.error!);
      _hangUp();
      return;
    }
    if (_engine.remoteJoined) _startTicker();
    setState(() {});
  }

  void _onSession(CallSessionModel? s) {
    if (!mounted) return;
    if (s == null) {
      _finish('Call ended');
      return;
    }
    setState(() => _session = s);
    if (s.status == CallStatus.ringing && s.isOutgoing(_me)) {
      // Caller joins early so audio is ready the moment the callee answers,
      // and hangs up (→ missed) when the 45 s ring window passes.
      _join();
      _ringTimeout ??= Timer(
        (s.expiresAt ?? DateTime.now().add(const Duration(seconds: 45)))
                .difference(DateTime.now()) +
            const Duration(seconds: 1),
        () => _svc.end(widget.callId).catchError((Object _) {}),
      );
    }
    if (s.status == CallStatus.accepted) {
      _ringTimeout?.cancel();
      _join();
      if (_systemCallActive) {
        unawaited(IncomingCallHandler.instance.markConnected(widget.callId));
      }
    }
    if (!s.status.isLive) _finish(callEndedText(s, _me));
  }

  void _join() {
    if (_joinStarted) return;
    _joinStarted = true;
    unawaited(_engine.join());
  }

  void _startTicker() {
    if (_ticker != null) return;
    final start = _session?.acceptedAt ?? DateTime.now();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed = DateTime.now().difference(start));
    });
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _accept({bool fromSystem = false}) async {
    if (_accepting) return;
    setState(() => _accepting = true);
    _systemCallActive = fromSystem;
    // Answered in the app: stop the system ringtone.
    if (!fromSystem) unawaited(IncomingCallHandler.instance.endSystemCall(widget.callId));
    if (!await CallEngine.ensureMicPermission()) {
      _snack('Allow microphone access to answer calls.');
      await _decline();
      return;
    }
    try {
      await _svc.accept(widget.callId);
      _join();
    } on ServerActionException catch (e) {
      _finish(e.message);
    } catch (_) {
      _finish('Could not answer the call.');
    }
  }

  Future<void> _decline() async {
    _localEnded = true;
    unawaited(IncomingCallHandler.instance.endSystemCall(widget.callId));
    try {
      await _svc.reject(widget.callId);
    } catch (_) {}
    _finish('Call declined');
  }

  Future<void> _hangUp() async {
    if (_localEnded) return;
    _localEnded = true;
    try {
      await _svc.end(widget.callId);
    } catch (_) {}
    _finish(_session?.status == CallStatus.accepted
        ? 'Call ended · ${formatCallDuration(_elapsed)}'
        : 'Call ended');
  }

  /// Leaves audio, shows the end text briefly, closes the screen.
  void _finish(String text) {
    if (_closing) return;
    _closing = true;
    _localEnded = true;
    _ticker?.cancel();
    _ringTimeout?.cancel();
    unawaited(_engine.leave());
    unawaited(IncomingCallHandler.instance.endSystemCall(widget.callId));
    if (!mounted) return;
    setState(() => _endText = text);
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  String get _name {
    final s = _session;
    if (s != null) return s.otherName(_me);
    return widget.otherName.isEmpty ? 'Blood Connect user' : widget.otherName;
  }

  @override
  Widget build(BuildContext context) {
    final phase = callPhase(_session, _me,
        accepting: _accepting,
        remoteJoined: _engine.remoteJoined,
        localEnded: _closing);
    final status = switch (phase) {
      CallPhase.outgoingRinging => 'Ringing…',
      CallPhase.incomingRinging => 'Incoming voice call',
      CallPhase.connecting => 'Connecting…',
      CallPhase.connected => formatCallDuration(_elapsed),
      CallPhase.ended => _endText ?? 'Call ended',
    };
    return PopScope(
      canPop: phase == CallPhase.ended,
      child: Scaffold(
        backgroundColor: const Color(0xFF1E1E2C),
        body: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 56),
              CircleAvatar(
                radius: 52,
                backgroundColor: AppColors.primaryRed.withValues(alpha: 0.2),
                child: Text(
                  _name.isEmpty ? '?' : _name.characters.first.toUpperCase(),
                  style: const TextStyle(
                      fontSize: 44,
                      color: Colors.white,
                      fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(height: 20),
              Text(_name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(status,
                  key: const ValueKey('call-status'),
                  style: const TextStyle(color: Colors.white70, fontSize: 16)),
              if ((_session?.requestBloodGroup ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('${_session!.requestBloodGroup} blood request',
                    style: const TextStyle(color: Colors.white54)),
              ],
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(bottom: 48),
                child: _controls(phase),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(CallPhase phase) {
    switch (phase) {
      case CallPhase.incomingRinging:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _RoundButton(
                icon: Icons.call_end,
                label: 'Decline',
                color: AppColors.error,
                onTap: _decline),
            _RoundButton(
                icon: Icons.call,
                label: 'Accept',
                color: AppColors.success,
                onTap: _accept),
          ],
        );
      case CallPhase.ended:
        return const SizedBox(height: 96);
      case CallPhase.outgoingRinging:
      case CallPhase.connecting:
      case CallPhase.connected:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _RoundButton(
              icon: _engine.muted ? Icons.mic_off : Icons.mic,
              label: _engine.muted ? 'Unmute' : 'Mute',
              color: _engine.muted ? Colors.white : Colors.white24,
              iconColor: _engine.muted ? Colors.black87 : Colors.white,
              onTap: _engine.toggleMute,
            ),
            _RoundButton(
                icon: Icons.call_end,
                label: 'End',
                color: AppColors.error,
                onTap: _hangUp),
            _RoundButton(
              icon: _engine.speaker ? Icons.volume_up : Icons.hearing,
              label: _engine.speaker ? 'Speaker on' : 'Speaker',
              color: _engine.speaker ? Colors.white : Colors.white24,
              iconColor: _engine.speaker ? Colors.black87 : Colors.white,
              onTap: _engine.toggleSpeaker,
            ),
          ],
        );
    }
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
                width: 68, height: 68, child: Icon(icon, color: iconColor, size: 30)),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
  }
}
