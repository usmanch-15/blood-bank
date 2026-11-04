import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart'; // ✅ light-touch polish
import '../../constants/app_constants.dart';
import '../../services/auth_service.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/feedback.dart';
import '../../utils/app_animations.dart';
import '../../widgets/responsive_page_content.dart';
import '../../widgets/dashboard_components.dart';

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
  final _cnicController = TextEditingController(); // ✅ NEW
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _authService = AuthService();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _selectedBloodGroup;
  String _selectedRole = 'donor';

  String? _localizedValidator(String? error) {
    if (error == null) return null;
    const translations = <String, String>{
      'Name required': 'نام درج کریں',
      'Name must be at most 100 characters': 'نام زیادہ سے زیادہ 100 حروف کا ہو سکتا ہے',
      'Enter a valid name using letters and spaces': 'درست نام درج کریں',
      'Email required': 'ای میل درج کریں',
      'Enter a valid email': 'درست ای میل درج کریں',
      'Phone number required': 'فون نمبر درج کریں',
      'Enter a Pakistani mobile number (03xx xxxxxxx)': 'پاکستانی موبائل نمبر درج کریں',
      'CNIC must be 13 digits (e.g. 12345-1234567-1)': 'شناختی کارڈ نمبر 13 ہندسوں کا ہونا چاہیے',
      'Password required': 'پاس ورڈ درج کریں',
      'Password must be at least 10 characters': 'پاس ورڈ کم از کم 10 حروف کا ہونا چاہیے',
      'Include an uppercase letter': 'ایک بڑا انگریزی حرف شامل کریں',
      'Include a lowercase letter': 'ایک چھوٹا انگریزی حرف شامل کریں',
      'Include a number': 'ایک عدد شامل کریں',
      'Include a special character': 'ایک خاص علامت شامل کریں',
      'Confirm your password': 'پاس ورڈ کی تصدیق کریں',
      'Passwords do not match': 'پاس ورڈ ایک جیسے نہیں ہیں',
    };
    final translation = translations[error];
    return translation == null
        ? dashboardText(context, error, 'درج کی گئی معلومات درست کریں')
        : dashboardText(context, error, translation);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _cnicController.dispose(); // ✅ NEW
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignUp() async {
    if (!_formKey.currentState!.validate()) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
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
        cnic: _cnicController.text.trim(), // ✅ NEW
      );
      if (mounted) _showSuccessDialog();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    dashboardText(
                      context,
                      e.toString().replaceFirst('Exception: ', ''),
                      'اکاؤنٹ نہیں بن سکا۔ معلومات چیک کر کے دوبارہ کوشش کریں۔',
                    ),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.primaryRed,
            behavior: SnackBarBehavior.floating,
            action: SnackBarAction(
              label: AppLocalizations.of(context).retry,
              onPressed: _handleSignUp,
            ),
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
      builder:
          (ctx) => AlertDialog(
            icon: const Icon(
              Icons.check_circle_outline_rounded,
              size: 52,
              color: AppColors.success,
            ),
            contentPadding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.sm,
              AppSpacing.xl,
              AppSpacing.md,
            ),
            titlePadding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.lg,
              AppSpacing.xl,
              0,
            ),
            actionsPadding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.lg,
            ),
            title: Text(
              AppLocalizations.of(context).registrationSuccessful,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            content: Text(
              AppLocalizations.of(context).accountReady,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            actions: [
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.of(context).pop();
                  },
                  child: Text(
                    dashboardText(context, 'Go to Login', 'لاگ ان پر جائیں'),
                  ),
                ),
              ),
            ],
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
      ),
    );

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          // Background glow blobs
          Positioned(
            top: -60,
            left: -60,
            child: _glowBlob(220, AppColors.primaryRed, 0.25),
          ),
          Positioned(
            bottom: 0,
            right: -80,
            child: _glowBlob(200, AppColors.primaryDarkRed, 0.18),
          ),

          // Content
          SafeArea(
            child: FadeInAnimation(
              child: Column(
                children: [
                  // ── Top bar ──────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: Row(
                      children: [
                        _backButton(),
                        const Spacer(),
                        // Step indicator dots
                        Row(
                          children: [
                            _dot(true),
                            const SizedBox(width: 5),
                            _dot(false),
                          ],
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.xxl),
                      child: ResponsivePageContent(
                        maxWidth: 504,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const SizedBox(height: 24),

                            // Header
                            Row(
                              children: [
                                _buildMiniLogo(),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dashboardText(
                                          context,
                                          'Create Account',
                                          'اکاؤنٹ بنائیں',
                                        ),
                                        style: Theme.of(context).textTheme.headlineSmall,
                                      ),
                                      SizedBox(height: 4),
                                      Text(
                                        dashboardText(
                                          context,
                                          'Join the lifesaving community',
                                          'زندگی بچانے والی کمیونٹی میں شامل ہوں',
                                        ),
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 32),

                            // Form
                            Form(
                              key: _formKey,
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Full Name
                                  _buildLabel(
                                    dashboardText(context, 'Full Name', 'پورا نام'),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildField(
                                    controller: _nameController,
                                    hint: 'Muhammad Ali',
                                    icon: Icons.person_outline,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.name],
                                    inputFormatters: AppInputFormatters.name,
                                    validator: (value) => _localizedValidator(
                                      AppValidators.validateName(value),
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // Email
                                  _buildLabel(
                                    dashboardText(context, 'Email Address', 'ای میل پتہ'),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildField(
                                    controller: _emailController,
                                    hint: 'your@email.com',
                                    icon: Icons.email_outlined,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    inputFormatters: AppInputFormatters.email,
                                    validator: (value) => _localizedValidator(
                                      AppValidators.validateEmail(value),
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // Phone
                                  _buildLabel(
                                    dashboardText(context, 'Phone Number', 'فون نمبر'),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildField(
                                    controller: _phoneController,
                                    hint: '03XX-XXXXXXX',
                                    icon: Icons.phone_outlined,
                                    keyboardType: TextInputType.phone,
                                    inputFormatters: AppInputFormatters.phone,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber,
                                    ],
                                    validator: (value) => _localizedValidator(
                                      AppValidators.validatePhone(value),
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // ✅ NEW — CNIC (National ID)
                                  _buildLabel(
                                    dashboardText(
                                      context,
                                      'CNIC (National ID)',
                                      'شناختی کارڈ نمبر',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildField(
                                    controller: _cnicController,
                                    hint: '12345-1234567-1',
                                    icon: Icons.badge_outlined,
                                    keyboardType: TextInputType.number,
                                    textInputAction: TextInputAction.next,
                                    inputFormatters: AppInputFormatters.cnic,
                                    validator: (value) => _localizedValidator(
                                      AppValidators.validateCnic(value),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.lock_outline,
                                          size: 13,
                                          color: Colors.grey[600],
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          dashboardText(
                                            context,
                                            'Used only to verify identity — kept private.',
                                            'صرف شناخت کی تصدیق کے لیے استعمال ہوگا اور نجی رکھا جائے گا۔',
                                          ),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Colors.grey[600],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // Blood Group
                                  _buildLabel(
                                    AppLocalizations.of(context).accountType,
                                  ),
                                  const SizedBox(height: 8),
                                  DropdownButtonFormField<String>(
                                    initialValue: _selectedRole,
                                    items: [
                                      DropdownMenuItem(
                                        value: 'donor',
                                        child: Text(
                                          AppLocalizations.of(context).donor,
                                        ),
                                      ),
                                      DropdownMenuItem(
                                        value: 'receiver',
                                        child: Text(
                                          AppLocalizations.of(context).receiver,
                                        ),
                                      ),
                                    ],
                                    onChanged:
                                        _isLoading
                                            ? null
                                            : (v) => setState(
                                              () =>
                                                  _selectedRole = v ?? 'donor',
                                            ),
                                  ),
                                  const SizedBox(height: 18),
                                  _buildLabel(
                                    dashboardText(context, 'Blood Group', 'خون کا گروپ'),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildDropdown(),
                                  const SizedBox(height: 18),

                                  // Password
                                  _buildLabel(
                                    dashboardText(context, 'Password', 'پاس ورڈ'),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildField(
                                    controller: _passwordController,
                                    hint:
                                        dashboardText(
                                          context,
                                          '10+ characters, uppercase, lowercase, number and symbol',
                                          'کم از کم 10 حروف، بڑے اور چھوٹے حروف، عدد اور علامت',
                                        ),
                                    icon: Icons.lock_outline,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [
                                      AutofillHints.newPassword,
                                    ],
                                    suffix: GestureDetector(
                                      onTap:
                                          () => setState(
                                            () =>
                                                _obscurePassword =
                                                    !_obscurePassword,
                                          ),
                                      child: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        color: const Color(0xFFBFC6CC),
                                        size: 20,
                                      ),
                                    ),
                                    validator: (value) => _localizedValidator(
                                      AppValidators.validatePassword(value),
                                    ),
                                  ),
                                  const SizedBox(height: 18),

                                  // Confirm Password
                                  _buildLabel(
                                    dashboardText(
                                      context,
                                      'Confirm Password',
                                      'پاس ورڈ کی تصدیق',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  _buildField(
                                    controller: _confirmPasswordController,
                                    hint: dashboardText(context, 'Re-enter password', 'پاس ورڈ دوبارہ درج کریں'),
                                    icon: Icons.lock_outline,
                                    obscureText: _obscureConfirmPassword,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [
                                      AutofillHints.newPassword,
                                    ],
                                    suffix: GestureDetector(
                                      onTap:
                                          () => setState(
                                            () =>
                                                _obscureConfirmPassword =
                                                    !_obscureConfirmPassword,
                                          ),
                                      child: Icon(
                                        _obscureConfirmPassword
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        color: const Color(0xFFBFC6CC),
                                        size: 20,
                                      ),
                                    ),
                                    validator: (value) => _localizedValidator(
                                      AppValidators.validateConfirmPassword(
                                        value,
                                        _passwordController.text,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 28),

                                  // Info strip
                                  const SizedBox(height: 24),

                                  // Submit button
                                  _buildSignUpButton(),
                                  const SizedBox(height: 24),

                                  // Already have account
                                  // Centered on wide screens; on very narrow
                                  // phones "Sign In" wraps to the next line
                                  // instead of overflowing the row.
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        dashboardText(
                                          context,
                                          'Already have an account? ',
                                          'پہلے سے اکاؤنٹ ہے؟ ',
                                        ),
                                        style: const TextStyle(
                                          color: Color(0xFFBFC6CC),
                                          fontSize: 14,
                                        ),
                                      ),
                                      GestureDetector(
                                        onTap:
                                            () => Navigator.of(context).pop(),
                                        child: Text(
                                          dashboardText(context, 'Sign In', 'سائن ان'),
                                          style: TextStyle(
                                            color: Color(0xFFEF5350),
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 40),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glowBlob(double size, Color color, double opacity) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: opacity), Colors.transparent],
        ),
      ),
    );
  }

  Widget _backButton() {
    return IconButton(
      onPressed: () => Navigator.of(context).pop(),
      icon: const Icon(
        Icons.arrow_back_ios_rounded,
        color: Colors.white70,
        size: 16,
      ),
    );
  }

  Widget _dot(bool active) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: active ? 20 : 8,
      height: 8,
      decoration: BoxDecoration(
        color: active ? AppColors.primaryRed : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
      ),
    );
  }

  Widget _buildMiniLogo() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        gradient: AppColors.primaryGradient,
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryRed.withValues(alpha: 0.45),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: const Icon(Icons.bloodtype_rounded, color: Colors.white, size: 26),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: Theme.of(context).textTheme.labelLarge,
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
    List<TextInputFormatter>? inputFormatters, // ✅ NEW
    TextInputAction? textInputAction, // ✅ NEW
    Iterable<String>? autofillHints, // ✅ NEW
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
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
      ),
    );
  }

  Widget _buildDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedBloodGroup,
      dropdownColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      style: Theme.of(context).textTheme.bodyLarge,
      icon: const Icon(Icons.keyboard_arrow_down_rounded),
      decoration: InputDecoration(
        hintText: dashboardText(context, 'Select blood group', 'خون کا گروپ منتخب کریں'),
        prefixIcon: const Icon(Icons.bloodtype_outlined),
      ),
      items:
          AppConstants.bloodGroups
              .map(
                (group) => DropdownMenuItem(
                  value: group,
                  child: Text(
                    group,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              )
              .toList(),
      onChanged: (value) => setState(() => _selectedBloodGroup = value),
      validator:
          (v) =>
              (v == null || v.isEmpty)
                  ? dashboardText(context, 'Select blood group', 'خون کا گروپ منتخب کریں')
                  : null,
    );
  }

  Widget _buildSignUpButton() {
    return SizedBox(
      height: 54,
      child: FilledButton.icon(
        onPressed: _isLoading ? null : _handleSignUp,
        icon:
            _isLoading
                ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                : const Icon(Icons.favorite),
        label: Text(dashboardText(context, 'Create Account', 'اکاؤنٹ بنائیں')),
      ),
    );
  }
}
