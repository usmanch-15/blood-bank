import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../services/voice_call_service.dart';
import '../../utils/app_animations.dart';
import '../../utils/feedback.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';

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
  Timer? _durationTimer;
  int _elapsedSec = 0;
  StreamSubscription<String?>? _callStatusSubscription;
  bool get _incoming => widget.incomingSessionId != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    try {
      if (!_incoming && !await _microphone()) return;
      final session =
          widget.incomingSessionId == null
              ? await VoiceCallService.create(
                requestId: widget.requestId,
                calleeId: widget.calleeId,
              )
              : await VoiceCallService.token(widget.incomingSessionId!);
      _session = session;
      if (!mounted) return;
      _callStatusSubscription = VoiceCallService.watchStatus(
        session.sessionId,
      ).listen(
        _onCallStatus,
        onError: (Object error) {
          if (mounted) setState(() => _error = AppFeedback.message(error));
        },
      );
      if (_incoming && session.status == 'ringing') {
        setState(() => _state = 'ringing');
        _ringTimer = Timer(
          const Duration(seconds: 45),
          _incomingRingExpired,
        );
        return;
      }
      if (!_incoming && session.status == 'ringing') {
        _ringTimer = Timer(const Duration(seconds: 45), _end);
      }
      await _join(session);
    } catch (e) {
      if (mounted) setState(() => _error = AppFeedback.message(e));
    }
  }

  void _onCallStatus(String? status) {
    if (!mounted || _ending || status == null) return;
    if (['rejected', 'missed', 'cancelled', 'ended'].contains(status)) {
      _ringTimer?.cancel();
      unawaited(_rtc.leave());
      setState(() => _state = status);
      return;
    }
    if (status == 'accepted') _ringTimer?.cancel();
    if (status == 'accepted' && _state == 'ringing') {
      setState(() => _state = 'connecting');
    }
  }

  Future<void> _incomingRingExpired() async {
    if (_ending) return;
    _ending = true;
    await _rtc.leave();
    if (mounted) Navigator.pop(context, false);
  }

  Future<void> _join(VoiceCallSession session) async {
    if (_incoming && !await _microphone()) return;
    if (_incoming && session.status == 'ringing') {
      await VoiceCallService.update(session.sessionId, 'accepted');
      _answered = true;
    }
    if (!mounted) return;
    await _rtc.join(
      session,
        onState: (value) {
        if (!mounted) return;
        if (value.startsWith('error:')) {
          setState(() {
            _state = 'failed';
            _error = AppLocalizations.of(context).callConnectionLost;
          });
          return;
        }
        if (value == 'connected' && _durationTimer == null) {
          _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() => _elapsedSec++);
          });
        }
        setState(
          () =>
              _state =
                  value == 'connected'
                      ? 'connected'
                      : (value.contains('failed') ||
                          value.contains('disconnected') ||
                          value.contains('reconnecting'))
                      ? 'failed'
                      : value,
        );
      },
      onTokenExpiring: () async {
        final current = _session;
        if (current == null) return;
        try {
          final refreshed = await VoiceCallService.token(current.sessionId);
          await _rtc.renewToken(refreshed.token);
          _session = refreshed;
        } catch (_) {
          if (mounted) setState(() => _error = AppLocalizations.of(context).callConnectionLost);
        }
      },
    );
    // Joining the local channel is not evidence that the peer answered.
  }

  Future<bool> _microphone() async {
    if (kIsWeb) return true;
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
    setState(() => _answering = true);
    try {
      await _join(session);
    } catch (e) {
      if (mounted) setState(() => _error = AppFeedback.message(e));
    } finally {
      if (mounted) setState(() => _answering = false);
    }
  }

  Future<void> _end() async {
    if (_ending) return;
    _ending = true;
    _ringTimer?.cancel();
    _durationTimer?.cancel();
    final session = _session;
    if (session != null) {
      final status =
          session.status == 'ringing' && !_answered && _state != 'connected'
              ? 'missed'
              : 'ended';
      try {
        await VoiceCallService.update(session.sessionId, status);
      } catch (error) {
        final msg = error.toString();
        if (!msg.contains('This call has ended') && mounted) {
          setState(() => _error = AppFeedback.message(error));
        }
      }
    }
    try {
      await _rtc.leave().timeout(const Duration(seconds: 2));
    } catch (_) {}
    if (mounted) Navigator.pop(context, _state == 'connected');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ringTimer?.cancel();
    _durationTimer?.cancel();
    _callStatusSubscription?.cancel();
    _rtc.leave();
    super.dispose();
  }

  String _formatElapsed(int seconds) {
    final mins = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached && !_ending) _end();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    final hasError = _error != null;
    final statusText =
        _error ??
        (_state == 'failed'
            ? l.callConnectionLost
            : ['rejected', 'missed', 'cancelled', 'ended'].contains(_state)
            ? l.callEnded
            : _state == 'ringing'
            ? l.callRinging
            : _state == 'connected'
            ? dashboardText(context, 'Connected', 'منسلک')
            : l.callConnecting);
    final avatar = Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color:
            hasError
                ? c.errorContainer
                : _state == 'connected'
                ? c.primaryContainer
                : c.surfaceContainerHigh,
        border: Border.all(
          color:
              hasError
                  ? c.error.withValues(alpha: 0.4)
                  : c.primary.withValues(alpha: 0.28),
          width: 2,
        ),
      ),
      child: Icon(
        hasError
            ? Icons.error_outline_rounded
            : Icons.phone_in_talk_rounded,
        size: 48,
        color:
            hasError
                ? c.onErrorContainer
                : _state == 'connected'
                ? c.onPrimaryContainer
                : c.primary,
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(l.callInApp)),
      body: AmbientBackdrop(
        glowColor:
            hasError ? AppTheme.ambientEmergency(context) : null,
        alignment: AlignmentDirectional.center,
        radius: 1.0,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    !hasError && (_state == 'ringing' || _state == 'connecting')
                        ? PulseAnimation(child: avatar)
                        : avatar,
                    const SizedBox(height: AppSpacing.xxl),
                    Text(
                      statusText,
                      textAlign: TextAlign.center,
                      style: AppTypography.display(context).copyWith(
                        fontSize: 22,
                        color: hasError ? c.error : c.onSurface,
                      ),
                    ),
                    if (_state == 'connected' && !hasError) ...[
                      const SizedBox(height: AppSpacing.sm + 4),
                      GlassSurface(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusPill,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.xs + 2,
                        ),
                        child: Text(
                          _formatElapsed(_elapsedSec),
                          style: AppTypography.title(context).copyWith(
                            fontSize: 15,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xxxl),
                    GlassSurface(
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_incoming && _state == 'ringing') ...[
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(double.infinity, 52),
                                ),
                                onPressed:
                                    _ending || _answering ? null : _answer,
                                icon: const Icon(Icons.call_rounded),
                                label: Text(l.answerCall),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          if (_state == 'connected') ...[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Column(
                                  children: [
                                    SizedBox(
                                      width: 56,
                                      height: 56,
                                      child: IconButton.filledTonal(
                                        onPressed:
                                            _ending
                                                ? null
                                                : () async {
                                                  setState(
                                                    () => _muted = !_muted,
                                                  );
                                                  await _rtc.setMuted(_muted);
                                                },
                                        icon: Icon(
                                          _muted
                                              ? Icons.mic_off_rounded
                                              : Icons.mic_rounded,
                                        ),
                                        tooltip:
                                            _muted ? l.unmuteCall : l.muteCall,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs + 2),
                                    Text(
                                      _muted ? l.unmuteCall : l.muteCall,
                                      style: AppTypography.caption(context),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: AppSpacing.xxxl),
                                Column(
                                  children: [
                                    SizedBox(
                                      width: 56,
                                      height: 56,
                                      child: IconButton.filledTonal(
                                        onPressed:
                                            _ending
                                                ? null
                                                : () async {
                                                  setState(
                                                    () => _speaker = !_speaker,
                                                  );
                                                  await _rtc.setSpeaker(
                                                    _speaker,
                                                  );
                                                },
                                        icon: Icon(
                                          _speaker
                                              ? Icons.volume_up_rounded
                                              : Icons.volume_down_rounded,
                                        ),
                                        tooltip:
                                            _speaker
                                                ? l.speakerOff
                                                : l.speakerOn,
                                      ),
                                    ),
                                    const SizedBox(height: AppSpacing.xs + 2),
                                    Text(
                                      _speaker ? l.speakerOff : l.speakerOn,
                                      style: AppTypography.caption(context),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.xxl),
                          ],
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: c.error,
                                foregroundColor: c.onError,
                                minimumSize: const Size(double.infinity, 52),
                              ),
                              onPressed: _ending ? null : _end,
                              icon: const Icon(Icons.call_end_rounded),
                              label: Text(
                                _incoming && _state == 'ringing'
                                    ? l.rejectCall
                                    : l.endCall,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
