import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../../utils/feedback.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';
import '../../widgets/dashboard_components.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cnicController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _authService = AuthService();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _selectedBloodGroup;
  String _selectedRole = 'donor';

  late AnimationController _fadeCtrl;
  late AnimationController _slideCtrl;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
    Future.delayed(const Duration(milliseconds: 80), () {
      if (mounted) _slideCtrl.forward();
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _cnicController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      await _authService.signupWithEmail(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        name: _nameController.text.trim(),
        role: _selectedRole,
        phoneNumber: _phoneController.text.trim(),
        bloodGroup: _selectedBloodGroup,
        cnic: _cnicController.text.trim(),
      );
      if (mounted) _showSuccessDialog();
    } catch (e) {
      if (mounted) {
        final c = Theme.of(context).colorScheme;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: c.onError, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    AppFeedback.message(e),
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
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final c = Theme.of(ctx).colorScheme;
        final l = AppLocalizations.of(ctx);
        final okColor = AppColors.adaptiveSuccess(ctx);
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
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: okColor.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 38,
                    color: okColor,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  l.registrationSuccessful,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                Text(
                  l.accountReady,
                  textAlign: TextAlign.center,
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: c.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      dashboardText(ctx, 'Go to Login', 'لاگ ان پر جائیں'),
                    ),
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
    final c = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(dashboardText(context, 'Create Account', 'اکاؤنٹ بنائیں')),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: AutofillGroup(
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              _buildMiniLogo(),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      dashboardText(
                                        context,
                                        'Join Blood Connect',
                                        'بلڈ کنیکٹ میں شامل ہوں',
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      dashboardText(
                                        context,
                                        'Save lives across Pakistan with verified donor matching.',
                                        'پاکستان بھر میں تصدیق شدہ عطیہ نیٹ ورک کا حصہ بنیں۔',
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
                          const SizedBox(height: 20),

                          DashboardPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sectionLabel(
                                  context,
                                  dashboardText(
                                    context,
                                    'Personal details',
                                    'ذاتی تفصیلات',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                _buildField(
                                  controller: _nameController,
                                  label: dashboardText(
                                    context,
                                    'Full Name',
                                    'پورا نام',
                                  ),
                                  hint: 'Muhammad Ali',
                                  icon: Icons.person_outline,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.name],
                                  inputFormatters: AppInputFormatters.name,
                                  validator: AppValidators.validateName,
                                ),
                                const SizedBox(height: 16),
                                _buildField(
                                  controller: _emailController,
                                  label: dashboardText(
                                    context,
                                    'Email Address',
                                    'ای میل پتہ',
                                  ),
                                  hint: l.emailHint,
                                  icon: Icons.email_outlined,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  inputFormatters: AppInputFormatters.email,
                                  validator: AppValidators.validateEmail,
                                ),
                                const SizedBox(height: 16),
                                _buildField(
                                  controller: _phoneController,
                                  label: dashboardText(
                                    context,
                                    'Phone Number',
                                    'فون نمبر',
                                  ),
                                  hint: '03XX-XXXXXXX',
                                  icon: Icons.phone_outlined,
                                  keyboardType: TextInputType.phone,
                                  inputFormatters: AppInputFormatters.phone,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [
                                    AutofillHints.telephoneNumber,
                                  ],
                                  validator: AppValidators.validatePhone,
                                ),
                                const SizedBox(height: 16),
                                _buildField(
                                  controller: _cnicController,
                                  label: dashboardText(
                                    context,
                                    'CNIC (National ID)',
                                    'شناختی کارڈ نمبر',
                                  ),
                                  hint: '12345-1234567-1',
                                  icon: Icons.badge_outlined,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.next,
                                  inputFormatters: AppInputFormatters.cnic,
                                  validator: AppValidators.validateCnic,
                                  helperText: dashboardText(
                                    context,
                                    'Used only for identity verification — kept private.',
                                    'صرف شناخت کی تصدیق کے لیے — مکمل طور پر نجی رکھا جاتا ہے۔',
                                  ),
                                ),
                              ],
                            ),
                          ),

                          DashboardPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sectionLabel(
                                  context,
                                  dashboardText(
                                    context,
                                    'Role & Blood profile',
                                    'کردار اور خون کا گروپ',
                                  ),
                                ),
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedRole,
                                  decoration: InputDecoration(
                                    labelText: l.accountType,
                                    prefixIcon: const Icon(
                                      Icons.manage_accounts_outlined,
                                    ),
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: 'donor',
                                      child: Text(l.donor),
                                    ),
                                    DropdownMenuItem(
                                      value: 'receiver',
                                      child: Text(l.receiver),
                                    ),
                                  ],
                                  onChanged:
                                      _isLoading
                                          ? null
                                          : (v) => setState(
                                            () => _selectedRole = v ?? 'donor',
                                          ),
                                ),
                                const SizedBox(height: 16),
                                _buildDropdown(),
                              ],
                            ),
                          ),

                          DashboardPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _sectionLabel(
                                  context,
                                  dashboardText(context, 'Security', 'سیکیورٹی'),
                                ),
                                const SizedBox(height: 12),
                                _buildField(
                                  controller: _passwordController,
                                  label: l.password,
                                  hint:
                                      '10+ chars, upper, lower, number & symbol',
                                  icon: Icons.lock_outline,
                                  obscureText: _obscurePassword,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [
                                    AutofillHints.newPassword,
                                  ],
                                  suffix: IconButton(
                                    tooltip:
                                        _obscurePassword
                                            ? l.showPassword
                                            : l.hidePassword,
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
                                  validator: AppValidators.validatePassword,
                                ),
                                const SizedBox(height: 16),
                                _buildField(
                                  controller: _confirmPasswordController,
                                  label: dashboardText(
                                    context,
                                    'Confirm Password',
                                    'پاس ورڈ کی تصدیق کریں',
                                  ),
                                  hint: dashboardText(
                                    context,
                                    'Re-enter password',
                                    'پاس ورڈ دوبارہ درج کریں',
                                  ),
                                  icon: Icons.lock_outline,
                                  obscureText: _obscureConfirmPassword,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [
                                    AutofillHints.newPassword,
                                  ],
                                  suffix: IconButton(
                                    tooltip:
                                        _obscureConfirmPassword
                                            ? l.showPassword
                                            : l.hidePassword,
                                    onPressed:
                                        () => setState(
                                          () =>
                                              _obscureConfirmPassword =
                                                  !_obscureConfirmPassword,
                                        ),
                                    icon: Icon(
                                      _obscureConfirmPassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                  ),
                                  validator:
                                      (v) =>
                                          AppValidators.validateConfirmPassword(
                                            v,
                                            _passwordController.text,
                                          ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 8),
                          _buildSignUpButton(),
                          const SizedBox(height: 16),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                dashboardText(
                                  context,
                                  'Already have an account? ',
                                  'پہلے سے اکاؤنٹ موجود ہے؟ ',
                                ),
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: c.onSurfaceVariant),
                              ),
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(
                                  dashboardText(context, 'Sign In', 'سائن ان'),
                                ),
                              ),
                            ],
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
    );
  }

  Widget _buildMiniLogo() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: AppColors.primaryGradient,
      ),
      child: const Icon(Icons.bloodtype_rounded, color: Colors.white, size: 24),
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    final c = Theme.of(context).colorScheme;
    return Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: c.primary,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    bool obscureText = false,
    Widget? suffix,
    TextInputType? keyboardType,
    String? helperText,
    String? Function(String?)? validator,
    List<TextInputFormatter>? inputFormatters,
    TextInputAction? textInputAction,
    Iterable<String>? autofillHints,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      validator: validator,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      autofillHints: autofillHints,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        helperMaxLines: 2,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
      ),
    );
  }

  Widget _buildDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedBloodGroup,
      decoration: InputDecoration(
        labelText: dashboardText(context, 'Blood Group', 'خون کا گروپ'),
        hintText: dashboardText(
          context,
          'Select blood group',
          'خون کا گروپ منتخب کریں',
        ),
        prefixIcon: const Icon(Icons.bloodtype_outlined),
      ),
      items:
          AppConstants.bloodGroups
              .map(
                (group) => DropdownMenuItem(
                  value: group,
                  child: Text(group, textDirection: TextDirection.ltr),
                ),
              )
              .toList(),
      onChanged:
          _isLoading
              ? null
              : (value) => setState(() => _selectedBloodGroup = value),
      validator:
          (v) =>
              (v == null || v.isEmpty)
                  ? dashboardText(
                    context,
                    'Select blood group',
                    'خون کا گروپ منتخب کریں',
                  )
                  : null,
    );
  }

  Widget _buildSignUpButton() {
    return SizedBox(
      height: 52,
      child: FilledButton.icon(
        onPressed: _isLoading ? null : _handleSignUp,
        icon:
            _isLoading
                ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
                : const Icon(Icons.favorite_rounded, size: 18),
        label: Text(
          dashboardText(context, 'Create Account', 'اکاؤنٹ بنائیں'),
        ),
      ),
    );
  }
}
