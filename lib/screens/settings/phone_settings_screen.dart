import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../services/settings_service.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';
import '../../l10n/app_localizations.dart';
import '../auth/otp_verification_screen.dart';
import '../../utils/feedback.dart';
import '../../widgets/responsive_page_content.dart';
import '../../widgets/empty_state.dart';
import '../../constants/app_spacing.dart';

class PhoneSettingsScreen extends StatefulWidget {
  const PhoneSettingsScreen({super.key});
  @override
  State<PhoneSettingsScreen> createState() => _PhoneSettingsScreenState();
}

class _PhoneSettingsScreenState extends State<PhoneSettingsScreen> {
  final _phone = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final number = await SettingsService().getPhoneOnce();
      if (mounted) _phone.text = number ?? '';
    } catch (_) {
      if (mounted) {
        setState(() => _error = AppLocalizations.of(context).operationFailed);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).verifyChangePhone)),
    body: ResponsivePageContent(
      maxWidth: 560,
      child:
          _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? AppErrorState(message: _error, onRetry: _load)
              : Form(
                key: _form,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.xxl),
                  children: [
                    Text(
                      FirebaseAuth.instance.currentUser?.phoneNumber == null
                          ? AppLocalizations.of(context).phoneNotVerified
                          : AppLocalizations.of(context).verifiedPhone(
                            FirebaseAuth.instance.currentUser!.phoneNumber!,
                          ),
                    ),
                    TextFormField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      inputFormatters: AppInputFormatters.phone,
                      validator: AppValidators.validatePhone,
                      decoration: InputDecoration(
                        labelText: AppLocalizations.of(context).mobileNumber,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    FilledButton(
                      onPressed:
                          _busy
                              ? null
                              : () async {
                                if (!_form.currentState!.validate()) return;
                                final navigator = Navigator.of(context);
                                final route = MaterialPageRoute(
                                  builder:
                                      (_) => OtpVerificationScreen(
                                        phoneNumber:
                                            AppValidators.normalizePhone(
                                              _phone.text,
                                            ),
                                      ),
                                );
                                await AppFeedback.confirmationHaptic();
                                if (!mounted) return;
                                setState(() => _busy = true);
                                await navigator.push(route);
                                if (mounted) {
                                  setState(() => _busy = false);
                                  await _load();
                                }
                              },
                      child:
                          _busy
                              ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                              : Text(
                                AppLocalizations.of(
                                  context,
                                ).sendVerificationCode,
                              ),
                    ),
                  ],
                ),
              ),
    ),
  );
}
