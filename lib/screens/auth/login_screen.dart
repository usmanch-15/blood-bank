import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/push_navigation_service.dart';
import '../../widgets/dashboard_components.dart'; // ✅ light-touch polish
import '../../utils/account_policy.dart';
import '../../utils/feedback.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';
import 'signup_screen.dart';
import '../../l10n/app_localizations.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authService = AuthService();
  bool _isLoading = false;
  bool _obscurePassword = true;

  late AnimationController _fadeCtrl;
  late AnimationController _slideCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) _slideCtrl.forward();
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;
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
      final raw = e.toString().replaceFirst('Exception: ', '');
      if (!mounted) return;

      if (raw == 'email-not-verified') {
        _showStatusDialog(
          icon: Icons.mark_email_unread_rounded,
          iconColor: const Color(0xFF42A5F5),
          title: AppLocalizations.of(context).verifyEmail,
          message: AppLocalizations.of(context).verifyEmailMessage,
        );
      } else if (raw == 'rejected') {
        _showStatusDialog(
          icon: Icons.cancel_rounded,
          iconColor: const Color(0xFFEF5350),
          title: AppLocalizations.of(context).accountRejected,
          message: AppLocalizations.of(context).accountRejectedMessage,
        );
      } else {
        _showErrorSnack(AppFeedback.message(e));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnack(String msg) {
    final c = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: c.onError, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                msg,
                style: TextStyle(fontSize: 13.5, color: c.onError),
              ),
            ),
          ],
        ),
        backgroundColor: c.error,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(AppSpacing.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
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
      builder: (ctx) {
        final c = Theme.of(ctx).colorScheme;
        return Dialog(
          backgroundColor: c.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
            side: BorderSide(color: c.outlineVariant.withValues(alpha: 0.65)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xxl + 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 34, color: iconColor),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: c.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: AppSpacing.xxl),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(AppLocalizations.of(ctx).understood),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      body: AmbientBackdrop(
        alignment: AlignmentDirectional.topCenter,
        radius: 1.4,
        child: SafeArea(
          child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSpacing.maxAuthWidth),
            child: AutofillGroup(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFC81E32),
                                      Color(0xFF9E1324),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.water_drop_rounded,
                                  color: Colors.white,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Blood Connect',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    Text(
                                      dashboardText(
                                        context,
                                        'Donor & Patient Network',
                                        'عطیہ دہندگان اور مریضوں کا نیٹ ورک',
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: c.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                          Text(
                            l.welcomeBack,
                            style: AppTypography.display(context),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            dashboardText(
                              context,
                              'Sign in to manage your requests and donations.',
                              'اپنی درخواستیں اور عطیات دیکھنے کے لیے سائن ان کریں۔',
                            ),
                            style: AppTypography.body(
                              context,
                              color: c.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xxl),
                          DashboardPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildField(
                                  controller: _emailController,
                                  hint: l.emailHint,
                                  icon: Icons.email_outlined,
                                  keyboardType: TextInputType.emailAddress,
                                  inputFormatters: AppInputFormatters.email,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  validator: AppValidators.validateEmail,
                                ),
                                const SizedBox(height: 16),
                                _buildField(
                                  controller: _passwordController,
                                  hint: dashboardText(
                                    context,
                                    'Password',
                                    'پاس ورڈ',
                                  ),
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
                                          () =>
                                              _obscurePassword =
                                                  !_obscurePassword,
                                        ),
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                  ),
                                  validator:
                                      AppValidators.validateLoginPassword,
                                ),
                                const SizedBox(height: 6),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton(
                                    onPressed: _showForgotPassword,
                                    child: Text(l.resetPassword),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                _buildLoginButton(),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton(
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
    TextInputAction? textInputAction,
    Iterable<String>? autofillHints,
    void Function(String)? onSubmitted,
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

  Widget _buildLoginButton() => SizedBox(
    height: 50,
    child: FilledButton(
      onPressed: _isLoading ? null : _handleLogin,
      child:
          _isLoading
              ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
              : Text(dashboardText(context, 'Login', 'لاگ ان')),
    ),
  );

  void _showForgotPassword() {
    final emailCtrl = TextEditingController();
    final emailFieldKey = GlobalKey<FormFieldState<String>>();
    showDialog(
      context: context,
      builder: (ctx) {
        final c = Theme.of(ctx).colorScheme;
        final l = AppLocalizations.of(ctx);
        return Dialog(
          backgroundColor: c.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
            side: BorderSide(color: c.outlineVariant.withValues(alpha: 0.65)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_reset_rounded,
                      color: c.onPrimaryContainer,
                      size: 28,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    l.resetPassword,
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    l.resetPasswordHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: c.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: emailFieldKey,
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    inputFormatters: AppInputFormatters.email,
                    validator: AppValidators.validateEmail,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    style: Theme.of(ctx).textTheme.bodyLarge,
                    decoration: InputDecoration(
                      labelText: l.emailHint,
                      prefixIcon: const Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(l.cancelAction),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () async {
                            if (!emailFieldKey.currentState!.validate()) {
                              return;
                            }
                            Navigator.pop(ctx);
                            try {
                              await _authService.resetPassword(
                                emailCtrl.text.trim(),
                              );
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(l.resetLinkSent),
                                    backgroundColor: Colors.green.shade700,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                _showErrorSnack(AppFeedback.message(e));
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
        );
      },
    );
  }
}
