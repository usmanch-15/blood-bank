import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../l10n/app_localizations.dart';
import '../legal/legal_screens.dart';
import '../../services/auth_service.dart';
import '../../utils/validators.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/custom_text_field.dart';
import 'auth_gate.dart';
import 'otp_verification_screen.dart';

enum _AccountType { donor, receiver }

/// Account creation: profile, contact, account type and password.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cnicController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _authService = AuthService();

  String? _bloodGroup;
  Set<_AccountType> _accountTypes = {_AccountType.donor};
  bool _acceptedTerms = false;
  bool _showTermsError = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _passwordController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _cnicController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    setState(() {
      _error = null;
      _showTermsError = !_acceptedTerms;
    });
    final valid = _formKey.currentState!.validate();
    if (!valid || !_acceptedTerms) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    final phone = Validators.normalizePhone(_phoneController.text)!;
    final cnicText = _cnicController.text.trim();
    try {
      await _authService.signUp(
        name: _nameController.text.trim(),
        email: Validators.normalizeEmail(_emailController.text),
        password: _passwordController.text,
        phone: phone,
        cnic: cnicText.isEmpty ? null : Validators.normalizeCnic(cnicText),
        bloodGroup: _bloodGroup!,
        isDonor: _accountTypes.contains(_AccountType.donor),
        isReceiver: _accountTypes.contains(_AccountType.receiver),
      );
      if (!mounted) return;
      await _askToVerifyPhone(phone);
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = context.l10n.msg(e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.t('common.error'));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _askToVerifyPhone(String phone) async {
    final navigator = Navigator.of(context);
    final l = context.l10n;
    final verifyNow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('signup.createdTitle')),
        content: Text(l.t('signup.createdBody', {'phone': phone})),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('signup.later')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('signup.verifyNow')),
          ),
        ],
      ),
    );
    if (verifyNow == true) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => OtpVerificationScreen(phone: phone)),
        (_) => false,
      );
    } else {
      navigator.pushNamedAndRemoveUntil(AppRoutes.role, (_) => false);
    }
  }

  void _showTerms() {
    final l = context.l10n;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('signup.termsTitle')),
        content: SingleChildScrollView(child: Text(l.t('signup.termsSummary'))),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const TermsScreen()));
            },
            child: Text(l.t('legal.terms')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const PrivacyPolicyScreen()));
            },
            child: Text(l.t('legal.privacy')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.t('common.close')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.t('auth.createAccount'))),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _buildFields(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFields() {
    const gap = SizedBox(height: 16);
    final l = context.l10n;
    final password = _passwordController.text;
    return [
      if (_error != null) ...[_ErrorText(message: l.msg(_error)!), gap],
      _SectionLabel(l.t('signup.aboutYou')),
      CustomTextField(
        controller: _nameController,
        label: l.t('signup.fullName'),
        prefixIcon: Icons.person_outline,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.name],
        validator: (v) => l.msg(Validators.validateName(v)),
        enabled: !_isLoading,
      ),
      gap,
      CustomTextField(
        controller: _emailController,
        label: l.t('auth.email'),
        hint: 'you@example.com',
        prefixIcon: Icons.email_outlined,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.email],
        validator: (v) => l.msg(Validators.validateEmail(v)),
        enabled: !_isLoading,
      ),
      gap,
      CustomTextField(
        controller: _phoneController,
        label: l.t('signup.phone'),
        hint: '03XXXXXXXXX',
        prefixIcon: Icons.phone_outlined,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.telephoneNumber],
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s-]')),
        ],
        maxLength: 16,
        validator: (v) => l.msg(Validators.validatePhone(v)),
        enabled: !_isLoading,
      ),
      gap,
      CustomTextField(
        controller: _cnicController,
        label: l.t('signup.cnic'),
        hint: '35202-1234567-1',
        helperText: l.t('signup.cnicHelper'),
        prefixIcon: Icons.badge_outlined,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9-]'))],
        maxLength: 15,
        validator: (v) => l.msg(Validators.validateCnic(v)),
        enabled: !_isLoading,
      ),
      gap,
      DropdownButtonFormField<String>(
        initialValue: _bloodGroup,
        decoration: InputDecoration(
          labelText: l.t('signup.bloodGroup'),
          prefixIcon: const Icon(Icons.bloodtype_outlined),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        items: [
          for (final g in AppConstants.bloodGroups)
            DropdownMenuItem(value: g, child: Text(g)),
        ],
        onChanged: _isLoading ? null : (v) => setState(() => _bloodGroup = v),
        validator: (v) => v == null ? l.t('signup.bloodGroupRequired') : null,
      ),
      const SizedBox(height: 24),
      _SectionLabel(l.t('signup.iWantTo')),
      SegmentedButton<_AccountType>(
        segments: [
          ButtonSegment(
            value: _AccountType.donor,
            label: Text(l.t('signup.donate')),
            icon: const Icon(Icons.volunteer_activism_outlined),
          ),
          ButtonSegment(
            value: _AccountType.receiver,
            label: Text(l.t('signup.request')),
            icon: const Icon(Icons.local_hospital_outlined),
          ),
        ],
        selected: _accountTypes,
        multiSelectionEnabled: true,
        emptySelectionAllowed: false,
        onSelectionChanged: _isLoading
            ? null
            : (s) => setState(() => _accountTypes = s),
      ),
      const SizedBox(height: 6),
      Text(
        l.t('signup.pickHint'),
        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 24),
      _SectionLabel(l.t('auth.password')),
      CustomTextField(
        controller: _passwordController,
        label: l.t('auth.password'),
        prefixIcon: Icons.lock_outline,
        obscureText: _obscurePassword,
        textInputAction: TextInputAction.next,
        autofillHints: const [AutofillHints.newPassword],
        validator: (v) => l.msg(Validators.validatePassword(v)),
        enabled: !_isLoading,
        suffixIcon: IconButton(
          tooltip: l.t(
              _obscurePassword ? 'auth.showPassword' : 'auth.hidePassword'),
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
        ),
      ),
      const SizedBox(height: 8),
      _PasswordChecklist(rules: Validators.passwordRules(password)),
      gap,
      CustomTextField(
        controller: _confirmController,
        label: l.t('auth.confirmPassword'),
        prefixIcon: Icons.lock_outline,
        obscureText: _obscureConfirm,
        textInputAction: TextInputAction.done,
        autofillHints: const [AutofillHints.newPassword],
        validator: (v) =>
            l.msg(Validators.validateConfirmPassword(v, password)),
        enabled: !_isLoading,
        suffixIcon: IconButton(
          tooltip: l.t(
              _obscureConfirm ? 'auth.showPassword' : 'auth.hidePassword'),
          icon: Icon(
            _obscureConfirm
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
        ),
      ),
      const SizedBox(height: 16),
      _buildTermsRow(),
      const SizedBox(height: 24),
      CustomButton(
        text: l.t('auth.createAccount'),
        isLoading: _isLoading,
        onPressed: _handleSignUp,
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              l.t('signup.haveAccount'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: _isLoading ? null : _goToLogin,
            child: Text(
              l.t('auth.signIn'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    ];
  }

  void _goToLogin() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed(AppRoutes.login);
    }
  }

  Widget _buildTermsRow() {
    final l = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Checkbox(
              value: _acceptedTerms,
              onChanged: _isLoading
                  ? null
                  : (v) => setState(() {
                      _acceptedTerms = v ?? false;
                      if (_acceptedTerms) _showTermsError = false;
                    }),
            ),
            Text(l.t('signup.agree')),
            Flexible(
              child: InkWell(
                onTap: _showTerms,
                child: Text(
                  l.t('signup.termsLink'),
                  style: const TextStyle(
                    color: AppColors.primaryRed,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (_showTermsError)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: Text(
              l.t('signup.acceptTerms'),
              style: const TextStyle(color: AppColors.error, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _PasswordChecklist extends StatelessWidget {
  const _PasswordChecklist({required this.rules});
  final List<PasswordRule> rules;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final rule in rules)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                rule.satisfied ? Icons.check_circle : Icons.circle_outlined,
                size: 16,
                color: rule.satisfied
                    ? AppColors.success
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                context.l10n.msg(rule.label)!,
                style: TextStyle(
                  fontSize: 12,
                  color: rule.satisfied
                      ? AppColors.success
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: AppColors.error, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
