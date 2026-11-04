import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../services/auth_service.dart';
import '../../services/push_navigation_service.dart';
import '../../widgets/dashboard_components.dart'; // ✅ light-touch polish
import '../../utils/account_policy.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';
import 'signup_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/feedback.dart';
import '../../utils/app_animations.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  bool _isLoading = false;
  bool _obscurePassword = true;

  String? _localizedValidator(String? message) {
    if (message == null) return null;
    if (message == 'Email required') {
      return dashboardText(context, 'Email required', 'ای میل درکار ہے');
    }
    if (message == 'Enter a valid email') {
      return AppLocalizations.of(context).enterValidEmail;
    }
    if (message == 'Password required') {
      return dashboardText(context, 'Password required', 'پاس ورڈ درکار ہے');
    }
    return message;
  }

  String _localizedAuthError(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return dashboardText(
            context,
            'Email or password is incorrect.',
            'ای میل یا پاس ورڈ درست نہیں۔',
          );
        case 'invalid-email':
          return AppLocalizations.of(context).enterValidEmail;
        case 'network-request-failed':
        case 'too-many-requests':
          return dashboardText(
            context,
            'Connection or authentication is temporarily unavailable. Try again.',
            'کنکشن یا تصدیق عارضی طور پر دستیاب نہیں۔ دوبارہ کوشش کریں۔',
          );
      }
    }
    if (error is FirebaseException &&
        (error.code == 'unavailable' ||
            error.code == 'network-request-failed')) {
      return dashboardText(
        context,
        'Connection unavailable. Check your internet and try again.',
        'انٹرنیٹ دستیاب نہیں۔ کنکشن چیک کر کے دوبارہ کوشش کریں۔',
      );
    }
    final raw = error.toString().replaceFirst('Exception: ', '');
    if (raw == 'email-not-verified' || raw == 'rejected') return raw;
    if (raw.contains('Koi account') ||
        raw.contains('Password galat') ||
        raw.contains('Email ya password')) {
      return dashboardText(
        context,
        'Email or password is incorrect.',
        'ای میل یا پاس ورڈ درست نہیں۔',
      );
    }
    if (raw.contains('Internet connection')) {
      return dashboardText(
        context,
        'Connection unavailable. Check your internet and try again.',
        'انٹرنیٹ دستیاب نہیں۔ کنکشن چیک کر کے دوبارہ کوشش کریں۔',
      );
    }
    return dashboardText(
      context,
      'We could not sign you in. Check your details and retry.',
      'سائن اِن نہیں ہو سکا۔ اپنی معلومات چیک کر کے دوبارہ کوشش کریں۔',
    );
  }

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      final userCredential = await _authService.signInWithEmailPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;

      // ✅ FIX (Issue #8): admin access used to be granted purely by
      // matching a hardcoded email list (AdminConfig.adminEmails). If that
      // list ever leaked, anyone using one of those emails became admin.
      // Authorization comes from the protected Firestore role, never from a
      // client-side email or password allowlist.
      final userData = await _authService.getUserData(userCredential.user!.uid);
      if (!mounted) return;

      Navigator.pushNamedAndRemoveUntil(
        context,
        AccountPolicy.route(userData!),
        (route) => false,
      );
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => PushNavigationService.instance.sessionLanded(),
      );
    } catch (e) {
      final message = _localizedAuthError(e);
      if (!mounted) return;

      if (message == 'email-not-verified') {
        _showStatusDialog(
          icon: Icons.mark_email_unread_rounded,
          iconColor: const Color(0xFF42A5F5),
          title: AppLocalizations.of(context).verifyEmail,
          message: AppLocalizations.of(context).verifyEmailMessage,
        );
      } else if (message == 'rejected') {
        _showStatusDialog(
          icon: Icons.cancel_rounded,
          iconColor: const Color(0xFFEF5350),
          title: AppLocalizations.of(context).accountRejected,
          message: AppLocalizations.of(context).accountRejectedMessage,
        );
      } else {
        _showErrorSnack(message, onRetry: _handleLogin);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnack(String msg, {VoidCallback? onRetry}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(msg, style: const TextStyle(fontSize: 13))),
          ],
        ),
        backgroundColor: const Color(0xFFC62828),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(AppSpacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
        action:
            onRetry == null
                ? null
                : SnackBarAction(
                  label: AppLocalizations.of(context).retry,
                  onPressed: onRetry,
                ),
      ),
    );
  }

  void _showStatusDialog({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String message,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black87,
      builder:
          (ctx) => Dialog(
            backgroundColor: const Color(0xFF1A1A1A),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: iconColor.withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                    child: Icon(icon, size: 36, color: iconColor),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Color(0xFF9E9E9E),
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: iconColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        AppLocalizations.of(context).understood,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(dashboardText(context, 'Blood Connect', 'بلڈ کنیکٹ')),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: AutofillGroup(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(24),
                child: FadeInAnimation(
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Icon(
                            Icons.bloodtype_outlined,
                            size: 40,
                            color: c.primary,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          l.welcomeBack,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          dashboardText(
                            context,
                            'Sign in to manage your requests and donations.',
                            'اپنی درخواستیں اور عطیات دیکھنے کے لیے سائن ان کریں۔',
                          ),
                          style: TextStyle(color: c.onSurfaceVariant),
                        ),
                        const SizedBox(height: 28),
                        _buildField(
                          controller: _emailController,
                          hint: l.emailHint,
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          inputFormatters: AppInputFormatters.email,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          validator:
                              (value) => _localizedValidator(
                                AppValidators.validateEmail(value),
                              ),
                        ),
                        const SizedBox(height: 20),
                        _buildField(
                          controller: _passwordController,
                          hint: dashboardText(context, 'Password', 'پاس ورڈ'),
                          icon: Icons.lock_outline,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => _handleLogin(),
                          suffix: IconButton(
                            tooltip: dashboardText(
                              context,
                              'Show or hide password',
                              'پاس ورڈ دکھائیں یا چھپائیں',
                            ),
                            onPressed:
                                () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                          ),
                          validator:
                              (value) => _localizedValidator(
                                AppValidators.validateLoginPassword(value),
                              ),
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            onPressed: _showForgotPassword,
                            child: Text(l.resetPassword),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _buildLoginButton(),
                        const SizedBox(height: 20),
                        TextButton(
                          onPressed:
                              _isLoading
                                  ? null
                                  : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const SignUpScreen(),
                                    ),
                                  ),
                          child: Text(
                            dashboardText(
                              context,
                              'Create an account',
                              'اکاؤنٹ بنائیں',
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
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    Widget? suffix,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    List<TextInputFormatter>? inputFormatters,
    TextInputAction? textInputAction, // ✅ NEW
    Iterable<String>? autofillHints, // ✅ NEW
    void Function(String)? onSubmitted, // ✅ NEW
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      validator: validator,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      onFieldSubmitted: onSubmitted,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: InputDecoration(
        labelText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
      ),
    );
  }

  Widget _buildLoginButton() => FilledButton(
    onPressed: _isLoading ? null : _handleLogin,
    child:
        _isLoading
            ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
            : Text(dashboardText(context, 'Login', 'لاگ ان')),
  );

  Future<void> _showForgotPassword({String initialEmail = ''}) async {
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    final emailCtrl = TextEditingController();
    emailCtrl.text = initialEmail;
    final emailFieldKey = GlobalKey<FormFieldState<String>>();
    final l = AppLocalizations.of(context);
    showDialog<void>(
      context: context,
      builder:
          (ctx) => Dialog(
            backgroundColor: Theme.of(context).colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.lock_reset_outlined,
                      color: AppColors.primaryRed,
                      size: 40,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      l.resetPassword,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(l.resetPasswordHint, textAlign: TextAlign.center),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      key: emailFieldKey,
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      inputFormatters: AppInputFormatters.email,
                      validator:
                          (value) => _localizedValidator(
                            AppValidators.validateEmail(value),
                          ),
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      decoration: InputDecoration(hintText: l.emailHint),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(l.cancelAction),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () async {
                              if (!emailFieldKey.currentState!.validate()) {
                                return;
                              }
                              final email = emailCtrl.text.trim();
                              Navigator.pop(ctx);
                              try {
                                await _authService.resetPassword(email);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(l.resetLinkSent)),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  _showErrorSnack(
                                    _localizedAuthError(e),
                                    onRetry:
                                        () => _showForgotPassword(
                                          initialEmail: email,
                                        ),
                                  );
                                }
                              }
                            },
                            child: Text(l.sendLink),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
    ).whenComplete(emailCtrl.dispose);
  }
}
