import 'package:flutter/material.dart';
import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../services/voice_call_service.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../widgets/premium_states.dart';
import 'dart:async';
import '../../utils/feedback.dart';
import '../../widgets/responsive_page_content.dart';

class VoiceCallScreen extends StatefulWidget {
  final String requestId;
  final String calleeId;
  final String? incomingSessionId;
  const VoiceCallScreen({
    super.key,
    this.requestId = '',
    this.calleeId = '',
    this.incomingSessionId,
  });
  @override
  State<VoiceCallScreen> createState() => _VoiceCallScreenState();
}

class _VoiceCallScreenState extends State<VoiceCallScreen> with WidgetsBindingObserver {
  final _rtc = AgoraVoiceController();
  VoiceCallSession? _session;
  String _state = 'connecting';
  String? _error;
  bool _ending = false;
  bool _answered = false;
  bool _answering = false;
  bool _muted = false, _speaker = false;
  Timer? _ringTimer;
  bool get _incoming => widget.incomingSessionId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    if (mounted) {
      setState(() {
        _error = null;
        _state = 'connecting';
      });
    }
    try {
      if (!_incoming && !await _microphone()) return;
      final existingSession = _session;
      final session =
          existingSession != null
              ? await VoiceCallService.token(existingSession.sessionId)
              : widget.incomingSessionId == null
              ? await VoiceCallService.create(
                requestId: widget.requestId,
                calleeId: widget.calleeId,
              )
              : await VoiceCallService.token(widget.incomingSessionId!);
      _session = session;
      if (!mounted) return;
      if (_incoming && session.status == 'ringing') {
        if (mounted) setState(() => _state = 'ringing');
        _ringTimer?.cancel();
        _ringTimer = Timer(
          const Duration(seconds: 45),
          () => _end(withHaptic: false),
        );
        return;
      }
      await _join(session);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = AppLocalizations.of(context).callConnectionLost;
          _state = 'failed';
        });
      }
    }
  }

  Future<void> _join(VoiceCallSession session) async {
    if (_incoming && !await _microphone()) return;
    if (_incoming && session.status == 'ringing') {
      await VoiceCallService.update(session.sessionId, 'accepted');
      _answered = true;
    }
    if (_incoming && session.status == 'accepted') _answered = true;
    if (!mounted) return;
    await _rtc.join(
      session,
        onState: (value) {
        if (mounted) setState(() => _state = value == 'connected' ? 'connected' : (value.contains('failed') || value.contains('disconnected') || value.contains('reconnecting')) ? 'failed' : value);
      },
      onTokenExpiring: () async {
        final current = _session;
        if (current == null) return;
        try {
          final refreshed = await VoiceCallService.token(current.sessionId);
          await _rtc.renewToken(refreshed.token);
          _session = refreshed;
        } catch (_) {
          if (mounted) {
            setState(() {
              _error = AppLocalizations.of(context).callConnectionLost;
              _state = 'failed';
            });
          }
        }
      },
    );
    // Joining the local channel is not evidence that the peer answered.
  }

  Future<bool> _microphone() async {
    final permission = await Permission.microphone.request();
    if (!mounted) return false;
    if (!permission.isGranted) {
      setState(() => _error = AppLocalizations.of(context).microphoneRequired);
      showPermissionDeniedSheet(context, 'Microphone');
      return false;
    }
    return true;
  }

  Future<void> _answer() async {
    final session = _session;
    if (session == null || _ending || _answering) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
    setState(() => _answering = true);
    try {
      await _join(session);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = AppLocalizations.of(context).callConnectionLost;
          _state = 'failed';
        });
      }
    } finally {
      if (mounted) setState(() => _answering = false);
    }
  }

  Future<void> _end({bool withHaptic = true}) async {
    if (_ending) return;
    _ending = true;
    if (withHaptic) await AppFeedback.confirmationHaptic();
    _ringTimer?.cancel();
    final session = _session;
    if (session != null) {
      final status =
          session.status == 'ringing' && !_answered && _state != 'connected'
              ? (_incoming ? 'rejected' : 'missed')
              : 'ended';
      try {
        await VoiceCallService.update(session.sessionId, status);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context).callConnectionLost),
            ),
          );
        }
      }
    }
    try {
      await _rtc.leave();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).callConnectionLost),
          ),
        );
      }
    }
    if (mounted) Navigator.pop(context, _state == 'connected');
  }

  Future<void> _toggleMute() async {
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    final muted = !_muted;
    try {
      await _rtc.setMuted(muted);
      if (mounted) setState(() => _muted = muted);
    } catch (error) {
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context).callConnectionLost);
      }
    }
  }

  Future<void> _toggleSpeaker() async {
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    final speaker = !_speaker;
    try {
      await _rtc.setSpeaker(speaker);
      if (mounted) setState(() => _speaker = speaker);
    } catch (error) {
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context).callConnectionLost);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ringTimer?.cancel();
    _rtc.leave();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached && !_ending) {
      _end(withHaptic: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.callInApp)),
      body: ResponsivePageContent(
        maxWidth: 480,
        child: Center(
          child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _error == null ? Icons.phone_in_talk : Icons.error_outline,
                size: 72,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                _error ?? (_state == 'failed' ? l.callConnectionLost :
                    (_state == 'ringing'
                        ? l.callRinging
                        : _state == 'connected'
                        ? l.callInApp
                        : l.callConnecting)),
                textAlign: TextAlign.center,
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpacing.md),
                TextButton(
                  onPressed: _ending ? null : _start,
                  child: Text(l.retry),
                ),
              ],
              const SizedBox(height: AppSpacing.xxl),
              if (_incoming && _state == 'ringing') ...[
                FilledButton.icon(
                  onPressed: _ending || _answering ? null : _answer,
                  icon: const Icon(Icons.call),
                  label: Text(l.answerCall),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (_state == 'connected')
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    IconButton(
                      onPressed: _ending ? null : _toggleMute,
                      icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                      tooltip: _muted ? l.unmuteCall : l.muteCall,
                    ),
                    IconButton(
                      onPressed: _ending ? null : _toggleSpeaker,
                      icon: Icon(
                        _speaker ? Icons.volume_up : Icons.volume_down,
                      ),
                      tooltip: _speaker ? l.speakerOff : l.speakerOn,
                    ),
                  ],
                ),
              FilledButton.icon(
                onPressed: _ending ? null : () => _end(),
                icon: const Icon(Icons.call_end),
                label: Text(
                  _incoming && _state == 'ringing' ? l.rejectCall : l.endCall,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
