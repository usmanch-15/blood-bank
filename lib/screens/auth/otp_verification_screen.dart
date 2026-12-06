import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_button.dart';
import 'auth_gate.dart';

/// Verifies the signed-in user's phone number with an SMS code and links it
/// to their account (sets `phoneVerified` in users/{uid}/private/contact).
class OtpVerificationScreen extends StatefulWidget {
  const OtpVerificationScreen({
    super.key,
    required this.phone,
    this.onFinished,
  });

  /// Normalized phone number (+923XXXXXXXXX).
  final String phone;

  /// Called after success or "Skip". Defaults to opening role selection.
  final void Function(BuildContext context)? onFinished;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  static const int _resendSeconds = 60;

  final _codeController = TextEditingController();
  final _authService = AuthService();

  String? _verificationId;
  int? _resendToken;
  bool _sending = false;
  bool _verifying = false;
  bool _done = false;
  String? _error;
  int _secondsLeft = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sendCode();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_secondsLeft <= 1) {
        t.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  Future<void> _sendCode() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _authService.verifyPhone(
        phone: widget.phone,
        forceResendingToken: _resendToken,
        onCodeSent: (id, token) {
          if (!mounted) return;
          setState(() {
            _verificationId = id;
            _resendToken = token;
            _sending = false;
          });
          _startTimer();
        },
        onFailed: (message) {
          if (!mounted) return;
          setState(() {
            _error = message;
            _sending = false;
          });
        },
        onAutoVerified: _onVerified,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = context.l10n.t('otp.sendFailed');
          _sending = false;
        });
      }
    }
  }

  Future<void> _verify() async {
    final codeError = Validators.validateOtp(_codeController.text);
    if (codeError != null) {
      setState(() => _error = context.l10n.msg(codeError));
      return;
    }
    if (_verificationId == null) {
      setState(() => _error = context.l10n.t('otp.wait'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await _authService.confirmPhoneCode(
        verificationId: _verificationId!,
        smsCode: _codeController.text.trim(),
      );
      _onVerified();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = context.l10n.msg(e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.t('otp.failed'));
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _onVerified() {
    if (!mounted || _done) return;
    _done = true;
    _timer?.cancel();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.t('otp.verified'))));
    _finish();
  }

  void _finish() {
    final onFinished = widget.onFinished;
    if (onFinished != null) {
      onFinished(context);
    } else {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(AppRoutes.role, (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _sending || _verifying;
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('otp.title')),
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: busy ? null : _finish,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(l.t('otp.skip')),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.sms_outlined,
                size: 56,
                color: AppColors.primaryRed,
              ),
              const SizedBox(height: 16),
              Text(
                l.t(_verificationId == null ? 'otp.sending' : 'otp.enterCode',
                    {'phone': widget.phone}),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _codeController,
                enabled: !busy,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: const TextStyle(
                  fontSize: 28,
                  letterSpacing: 12,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  labelText: l.t('otp.code'),
                  counterText: '',
                  errorText: l.msg(_error),
                  errorMaxLines: 3,
                ),
                onSubmitted: (_) => _verify(),
              ),
              const SizedBox(height: 24),
              CustomButton(
                text: l.t('otp.verify'),
                isLoading: _verifying,
                onPressed: _sending ? null : _verify,
              ),
              const SizedBox(height: 16),
              Center(
                child: _secondsLeft > 0
                    ? Text(
                        l.t('otp.resendIn', {'seconds': _secondsLeft}),
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      )
                    : TextButton(
                        onPressed: busy ? null : _sendCode,
                        child: Text(
                            l.t(_sending ? 'otp.sendingShort' : 'otp.resend')),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
