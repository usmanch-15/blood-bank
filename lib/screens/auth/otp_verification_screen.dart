import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../../widgets/dashboard_components.dart';

/// Standalone phone-number OTP verification screen.
class OtpVerificationScreen extends StatefulWidget {
  final String phoneNumber; // format: +923001234567

  const OtpVerificationScreen({super.key, required this.phoneNumber});

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _authService = AuthService();
  final _codeController = TextEditingController();
  String? _verificationId;
  bool _codeSent = false;
  int _resendSeconds = 0;
  Timer? _resendTimer;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sendCode();
  }

  Future<void> _sendCode() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    await _authService.sendOtp(
      phoneNumber: widget.phoneNumber,
      onCodeSent: (id) {
        if (!mounted) return;
        setState(() {
          _verificationId = id;
          _codeSent = true;
          _resendSeconds = 60;
          _isLoading = false;
        });
        _resendTimer?.cancel();
        _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
          if (!mounted || _resendSeconds <= 1) {
            t.cancel();
            if (mounted) setState(() => _resendSeconds = 0);
          } else {
            setState(() => _resendSeconds--);
          }
        });
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _error = err;
          _isLoading = false;
        });
      },
      onAutoVerified: (credential) async {
        try {
          await _authService.linkVerifiedPhone(credential);
          if (mounted) Navigator.pop(context, true);
        } catch (e) {
          if (mounted) {
            setState(() {
              _error = e.toString();
              _isLoading = false;
            });
          }
        }
      },
    );
  }

  Future<void> _verifyCode() async {
    if (_verificationId == null || _codeController.text.trim().length < 6) {
      setState(
        () =>
            _error = dashboardText(
              context,
              'Please enter the complete 6-digit verification code.',
              'براہ کرم 6 ہندسوں کا مکمل تصدیقی کوڈ درج کریں۔',
            ),
      );
      return;
    }
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      await _authService.verifyOtpAndLink(
        verificationId: _verificationId!,
        smsCode: _codeController.text.trim(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.verifyPhone)),
      body: AmbientBackdrop(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSpacing.maxAuthWidth,
              ),
              child: KeyboardSafeScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: DashboardPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: c.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.sms_outlined,
                            size: AppSpacing.iconLg,
                            color: c.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        _codeSent
                            ? dashboardText(
                              context,
                              'Enter the 6-digit code sent to ${widget.phoneNumber}',
                              '${widget.phoneNumber} پر بھیجا گیا 6 ہندسوں کا کوڈ درج کریں',
                            )
                            : dashboardText(
                              context,
                              'Sending verification code to ${widget.phoneNumber}…',
                              '${widget.phoneNumber} پر تصدیقی کوڈ بھیجا جا رہا ہے…',
                            ),
                        textAlign: TextAlign.center,
                        style: AppTypography.body(context),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      TextField(
                        controller: _codeController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        maxLength: 6,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: AppTypography.display(context).copyWith(
                          letterSpacing: 8,
                        ),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: l.verificationCode,
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: AppTypography.caption(context, color: c.error),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      SizedBox(
                        height: AppSpacing.touchTargetMin,
                        child: FilledButton(
                          onPressed: _isLoading ? null : _verifyCode,
                          child:
                              _isLoading
                                  ? SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      color: c.onPrimary,
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : Text(l.verify),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextButton(
                        onPressed:
                            _isLoading || _resendSeconds > 0
                                ? null
                                : _sendCode,
                        child: Text(
                          _resendSeconds > 0
                              ? dashboardText(
                                context,
                                'Resend in ${_resendSeconds}s',
                                '${_resendSeconds}s میں دوبارہ بھیجیں',
                              )
                              : dashboardText(
                                context,
                                'Resend Code',
                                'کوڈ دوبارہ بھیجیں',
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
