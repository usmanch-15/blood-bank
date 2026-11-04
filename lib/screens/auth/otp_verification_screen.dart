import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/responsive_page_content.dart';
import '../../constants/app_spacing.dart';

/// Standalone phone-number OTP verification screen.
/// Firebase Console mein Authentication -> Sign-in method -> Phone
/// provider enable hona zaroori hai, warna sendOtp() error dega.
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
          _error = AppLocalizations.of(context).otpVerifyFailed;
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
              _error = AppLocalizations.of(context).otpVerifyFailed;
              _isLoading = false;
            });
          }
        }
      },
    );
  }

  Future<void> _verifyCode() async {
    if (_verificationId == null || _codeController.text.trim().length < 6) {
      setState(() => _error = AppLocalizations.of(context).otpInvalidCode);
      return;
    }
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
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
        _error = AppLocalizations.of(context).otpVerifyFailed;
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
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).verifyPhone)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: ResponsivePageContent(
            maxWidth: 480,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.lg),
                Icon(Icons.sms_outlined, size: AppSpacing.iconXl),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  _codeSent
                      ? AppLocalizations.of(
                        context,
                      ).otpCodeSent(widget.phoneNumber)
                      : AppLocalizations.of(
                        context,
                      ).otpSendingCode(widget.phoneNumber),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: AppSpacing.xxl),
                TextField(
                  controller: _codeController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: AppLocalizations.of(context).verificationCode,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: _isLoading ? null : _verifyCode,
                  child:
                      _isLoading
                          ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                          : Text(AppLocalizations.of(context).verify),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextButton(
                  onPressed:
                      _isLoading || _resendSeconds > 0
                          ? null
                          : () async {
                            await AppFeedback.selectionHaptic();
                            if (mounted) await _sendCode();
                          },
                  child: Text(
                    _resendSeconds > 0
                        ? AppLocalizations.of(context).resendIn(_resendSeconds)
                        : AppLocalizations.of(context).resendCode,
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
