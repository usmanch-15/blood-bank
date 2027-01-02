import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../services/settings_service.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/dashboard_components.dart';
import '../auth/otp_verification_screen.dart';

class PhoneSettingsScreen extends StatefulWidget {
  const PhoneSettingsScreen({super.key});
  @override
  State<PhoneSettingsScreen> createState() => _PhoneSettingsScreenState();
}

class _PhoneSettingsScreenState extends State<PhoneSettingsScreen> {
  final _phone = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final number = await SettingsService().getPhoneOnce();
      if (mounted) _phone.text = number ?? '';
    } catch (_) {}
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).verifyChangePhone),
      ),
      body: AmbientBackdrop(
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: KeyboardSafeScrollView(
            padding: dashboardInsets(
              context,
              bottom: AppSpacing.xxxl + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: DashboardPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    FirebaseAuth.instance.currentUser?.phoneNumber == null
                        ? AppLocalizations.of(context).phoneNotVerified
                        : AppLocalizations.of(context).verifiedPhone(
                          FirebaseAuth.instance.currentUser!.phoneNumber!,
                        ),
                    style: AppTypography.body(
                      context,
                      color: c.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    inputFormatters: AppInputFormatters.phone,
                    validator: AppValidators.validatePhone,
                    decoration: InputDecoration(
                      labelText: AppLocalizations.of(context).mobileNumber,
                      prefixIcon: const Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    height: AppSpacing.touchTargetMin,
                    child: FilledButton(
                      onPressed:
                          _busy
                              ? null
                              : () async {
                                if (!_form.currentState!.validate()) return;
                                setState(() => _busy = true);
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder:
                                        (_) => OtpVerificationScreen(
                                          phoneNumber:
                                              AppValidators.normalizePhone(
                                                _phone.text,
                                              ),
                                        ),
                                  ),
                                );
                                if (mounted) {
                                  setState(() => _busy = false);
                                  await _load();
                                }
                              },
                      child: Text(
                        AppLocalizations.of(context).sendVerificationCode,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
