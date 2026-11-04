import '../../utils/feedback.dart';
import '../../utils/location_helper.dart';
import '../../l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../controllers/donor_controller.dart';
import '../../services/geo_location_service.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../utils/validators.dart';
import '../../utils/input_formatters.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/custom_button.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/responsive_page_content.dart';
import '../../services/storage_service.dart';
import '../auth/otp_verification_screen.dart';

/// ✅ REDESIGNED — the old "view" mode simply rendered every field as a
/// *disabled* CustomTextField (grey box, faint border, no real hierarchy),
/// which is what made the screen look unfinished/unprofessional. Read-only
/// mode now renders clean labeled info rows inside a card (the pattern used
/// by every polished profile screen — Settings apps, banking apps, etc),
/// and the actual TextFormFields only appear once the user taps "Edit".
/// Also adds CNIC (view + edit), stored the same secure way as phone number
/// (users/{uid}/private/contact — never on the public user doc).
class DonorProfileScreen extends StatefulWidget {
  final Map<String, dynamic> userData;

  const DonorProfileScreen({super.key, required this.userData});

  @override
  State<DonorProfileScreen> createState() => _DonorProfileScreenState();
}

class _DonorProfileScreenState extends State<DonorProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cnicController = TextEditingController();
  final _locationController = TextEditingController();

  bool _isEditing = false;
  bool _isLoading = false;
  bool _loadingPrivate = true;
  String? _privateError;
  late String _bloodGroup;
  final _addressController = TextEditingController();
  final _emailController = TextEditingController();

  final StorageService _storageService = StorageService();
  String? _uploadedImageUrl;
  bool _uploadingPhoto = false;

  String _profileText(String value) {
    const translations = <String, String>{
      'Donor': 'عطیہ دہندہ',
      'Profile photo updated!': 'پروفائل تصویر اپ ڈیٹ ہو گئی!',
      'Blood Group:': 'خون کا گروپ:',
      'Personal Information': 'ذاتی معلومات',
      'Full Name': 'پورا نام',
      'Email': 'ای میل',
      'Phone Number': 'فون نمبر',
      'Not added': 'درج نہیں',
      'Verify Now': 'ابھی تصدیق کریں',
      'CNIC': 'شناختی کارڈ نمبر',
      'City / general area': 'شہر / عمومی علاقہ',
      'Update approximate location': 'تقریبی مقام اپ ڈیٹ کریں',
      'Verify a new phone number': 'نئے فون نمبر کی تصدیق کریں',
      'Mobile number': 'موبائل نمبر',
      'Cancel': 'منسوخ کریں',
      'Send verification code': 'تصدیقی کوڈ بھیجیں',
      'Approximate location updated.': 'تقریبی مقام اپ ڈیٹ ہو گیا۔',
      'App settings': 'ایپ کی ترتیبات',
      'CNIC (unverified, optional)':
          'شناختی کارڈ نمبر (غیر تصدیق شدہ، اختیاری)',
      'Change your number using SMS verification below.':
          'نیچے SMS تصدیق کے ذریعے اپنا نمبر تبدیل کریں۔',
      'Change phone with verification': 'تصدیق کے ساتھ فون تبدیل کریں',
      'Address / general area': 'پتہ / عمومی علاقہ',
      'Visible to signed-in users. Avoid a precise home address.':
          'یہ سائن اِن صارفین کو نظر آئے گا۔ گھر کا مکمل پتہ درج نہ کریں۔',
      'Verified': 'تصدیق شدہ',
      'Unverified': 'غیر تصدیق شدہ',
    };
    return dashboardText(context, value, translations[value] ?? value);
  }

  @override
  void initState() {
    super.initState();
    _bloodGroup =
        AppValidators.validateBloodGroup(widget.userData['bloodGroup']) == null
            ? widget.userData['bloodGroup']
            : 'O+';
    _addressController.text = widget.userData['address'] ?? '';
    _emailController.text = widget.userData['email'] ?? '';
    _nameController.text = widget.userData['name'] ?? '';
    _locationController.text = widget.userData['location'] ?? '';
    _loadOwnPrivateInfo();
  }

  Future<void> _loadOwnPrivateInfo() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      setState(() => _loadingPrivate = false);
      return;
    }
    setState(() {
      _privateError = null;
      _loadingPrivate = true;
    });
    try {
      final doc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .collection('private')
              .doc('contact')
              .get();
      if (mounted && doc.exists) {
        setState(() {
          _phoneController.text = doc.data()?['phoneNumber'] ?? '';
          _cnicController.text = doc.data()?['cnic'] ?? '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _privateError = AppFeedback.message(e));
    } finally {
      if (mounted) setState(() => _loadingPrivate = false);
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    _emailController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _cnicController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPhoto() async {
    if (_uploadingPhoto) return;
    setState(() => _uploadingPhoto = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      if (picked == null || !mounted) {
        if (mounted) setState(() => _uploadingPhoto = false);
        return;
      }

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) {
        throw StateError('Please sign in to upload a profile photo.');
      }

      setState(() => _uploadingPhoto = true);
      final url = await _storageService.uploadProfileImage(
        bytes: await picked.readAsBytes(),
        userId: uid,
      );
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'profileImageUrl': url,
      });
      if (!mounted) return;
      setState(() {
        _uploadedImageUrl = url;
        _uploadingPhoto = false;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_profileText('Profile photo updated!')),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingPhoto = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                'Could not upload photo.',
                'تصویر اپ لوڈ نہیں ہو سکی۔',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw Exception('User not logged in');

      await context.read<DonorController>().updateProfile(
        uid: uid,
        name: _nameController.text.trim(),
        bloodGroup: _bloodGroup,
        location: _locationController.text.trim(),
        address: _addressController.text.trim(),
        cnic: _cnicController.text.trim(),
      );

      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isEditing = false;
        widget.userData['bloodGroup'] = _bloodGroup;
        widget.userData['address'] = _addressController.text.trim();
        widget.userData['name'] = _nameController.text.trim();
        widget.userData['location'] = _locationController.text.trim();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Profile updated successfully!',
              'پروفائل کامیابی سے اپ ڈیٹ ہو گیا!',
            ),
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Profile update failed: $e',
              'پروفائل اپ ڈیٹ نہیں ہو سکا۔ دوبارہ کوشش کریں۔',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.userData['email'] ?? '';
    final bloodGroup = widget.userData['bloodGroup'] ?? '—';
    final profileImageUrl =
        _uploadedImageUrl ?? widget.userData['profileImageUrl'];
    final phoneVerified =
        FirebaseAuth.instance.currentUser?.phoneNumber ==
        AppValidators.normalizePhone(_phoneController.text);

    return PopScope(
      canPop: !_isEditing && !_isLoading,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || _isLoading) return;
        final discard = await showDialog<bool>(
          context: context,
          builder:
              (ctx) => AlertDialog(
                title: Text(
                  dashboardText(
                    context,
                    'Discard profile changes?',
                    'پروفائل کی تبدیلیاں مسترد کریں؟',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text(
                      dashboardText(
                        context,
                        'Keep editing',
                        'ترمیم جاری رکھیں',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(
                      dashboardText(context, 'Discard', 'مسترد کریں'),
                    ),
                  ),
                ],
              ),
        );
        if (discard == true && mounted) {
          setState(() => _isEditing = false);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) Navigator.pop(context);
          });
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text(dashboardText(context, 'My Profile', 'میری پروفائل')),
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          centerTitle: true,
          elevation: 0,
          actions: [
            if (!_isEditing)
              IconButton(
                icon: Icon(Icons.edit_rounded),
                onPressed: () => setState(() => _isEditing = true),
                tooltip: dashboardText(
                  context,
                  'Edit Profile',
                  'پروفائل میں ترمیم',
                ),
              )
            else
              TextButton(
                onPressed:
                    _isLoading || _uploadingPhoto
                        ? null
                        : () {
                          setState(() {
                            _isEditing = false;
                            _nameController.text =
                                widget.userData['name'] ?? '';
                            _locationController.text =
                                widget.userData['location'] ?? '';
                            _bloodGroup = widget.userData['bloodGroup'] ?? 'O+';
                            _addressController.text =
                                widget.userData['address'] ?? '';
                          });
                          _loadOwnPrivateInfo();
                        },
                child: Text(
                  dashboardText(context, 'Cancel', 'منسوخ کریں'),
                  style: TextStyle(color: Colors.white),
                ),
              ),
          ],
        ),
        body: ResponsivePageContent(
          maxWidth: 760,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: Column(
              children: [
                // ── Header banner with avatar ──
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.xxl,
                    AppSpacing.xl,
                    AppSpacing.xxxl,
                  ),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(AppSpacing.radiusXl),
                    ),
                  ),
                  child: Column(
                    children: [
                      Stack(
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 112,
                            height: 112,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 53,
                              backgroundColor: Colors.white,
                              child: ClipOval(
                                child:
                                    profileImageUrl != null &&
                                            profileImageUrl
                                                .toString()
                                                .isNotEmpty
                                        ? Image.network(
                                          profileImageUrl,
                                          width: 106,
                                          height: 106,
                                          fit: BoxFit.cover,
                                          errorBuilder:
                                              (_, error, stack) =>
                                                  Icon(Icons.person, size: 54),
                                        )
                                        : Icon(Icons.person, size: 54),
                              ),
                            ),
                          ),
                          if (_isEditing)
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: GestureDetector(
                                onTap:
                                    _uploadingPhoto
                                        ? null
                                        : _pickAndUploadPhoto,
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppColors.primaryRed,
                                      width: 2,
                                    ),
                                  ),
                                  child:
                                      _uploadingPhoto
                                          ? Padding(
                                            padding: EdgeInsets.all(9),
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: AppColors.primaryRed,
                                            ),
                                          )
                                          : Icon(
                                            Icons.camera_alt_rounded,
                                            color: AppColors.primaryRed,
                                            size: 18,
                                          ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        _nameController.text.isEmpty
                            ? _profileText('Donor')
                            : _nameController.text,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusFull,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.water_drop_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_profileText('Blood Group:')} $bloodGroup',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Transform.translate(
                  offset: const Offset(0, -AppSpacing.xxl),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: Form(
                      key: _formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: Column(
                        children: [
                          // ── Personal Info Card ──
                          _SectionCard(
                            title: _profileText('Personal Information'),
                            icon: Icons.badge_outlined,
                            child:
                                _isEditing
                                    ? _buildEditFields()
                                    : _buildReadOnlyFields(
                                      email,
                                      phoneVerified,
                                    ),
                          ),
                          const SizedBox(height: AppSpacing.lg),

                          if (_isEditing)
                            CustomButton(
                              text: 'Save Changes',
                              onPressed:
                                  _isLoading ||
                                          _loadingPrivate ||
                                          _privateError != null ||
                                          _uploadingPhoto
                                      ? null
                                      : _handleSave,
                              isLoading: _isLoading,
                              backgroundColor: AppColors.primaryRed,
                              height: 54,
                              borderRadius: 12,
                              textStyle: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                              loadingColor: Colors.white,
                            ),

                          const SizedBox(height: AppSpacing.xxl),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Read-only info rows (professional, non-disabled look) ──
  Widget _buildReadOnlyFields(String email, bool phoneVerified) {
    if (_privateError != null) {
      return Column(
        children: [
          Text(_privateError!),
          TextButton(
            onPressed: _loadOwnPrivateInfo,
            child: Text(AppLocalizations.of(context).retry),
          ),
        ],
      );
    }
    if (_loadingPrivate) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: AppColors.primaryRed,
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        _InfoRow(
          icon: Icons.person_outline_rounded,
          label: _profileText('Full Name'),
          value: _nameController.text.isEmpty ? '—' : _nameController.text,
        ),
        _InfoRow(
          icon: Icons.email_outlined,
          label: _profileText('Email'),
          value: email,
        ),
        _InfoRow(
          icon: Icons.phone_outlined,
          label: _profileText('Phone Number'),
          value:
              _phoneController.text.isEmpty
                  ? _profileText('Not added')
                  : _phoneController.text,
          trailing: _VerifiedChip(verified: phoneVerified),
        ),
        if (!phoneVerified && _phoneController.text.trim().isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _verifyPhone,
              icon: Icon(Icons.verified_user_outlined, size: 16),
              label: Text(_profileText('Verify Now')),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryRed,
              ),
            ),
          ),
        _InfoRow(
          icon: Icons.badge_outlined,
          label: _profileText('CNIC'),
          value:
              _cnicController.text.isEmpty
                  ? _profileText('Not added')
                  : _cnicController.text,
        ),
        _InfoRow(
          icon: Icons.location_on_outlined,
          label: _profileText('City / general area'),
          trailing: IconButton(
            onPressed: _updateLocation,
            icon: Icon(Icons.my_location),
            tooltip: _profileText('Update approximate location'),
          ),
          value:
              _locationController.text.isEmpty
                  ? _profileText('Not added')
                  : _locationController.text,
          isLast: true,
        ),
      ],
    );
  }

  Future<void> _verifyPhone() async {
    final phone = _phoneController.text.trim();
    final formatted = AppValidators.normalizePhone(phone);
    final verified = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => OtpVerificationScreen(phoneNumber: formatted),
      ),
    );
    if (verified == true && mounted) {
      setState(() {});
      await _loadOwnPrivateInfo();
    }
  }

  Future<void> _changePhone() async {
    final phone = TextEditingController(text: _phoneController.text);
    final form = GlobalKey<FormState>();
    final number = await showDialog<String>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(_profileText('Verify a new phone number')),
            content: Form(
              key: form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                inputFormatters: AppInputFormatters.phone,
                validator: AppValidators.validatePhone,
                decoration: InputDecoration(
                  labelText: _profileText('Mobile number'),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_profileText('Cancel')),
              ),
              TextButton(
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(
                      ctx,
                      AppValidators.normalizePhone(phone.text),
                    );
                  }
                },
                child: Text(_profileText('Send verification code')),
              ),
            ],
          ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => phone.dispose());
    if (number == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OtpVerificationScreen(phoneNumber: number),
      ),
    );
    if (mounted) await _loadOwnPrivateInfo();
  }

  Future<void> _updateLocation() async {
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final data =
          (await FirebaseFirestore.instance.doc('users/$uid').get()).data();
      if (data?['locationSharingEnabled'] != true) {
        throw StateError('Enable location sharing in Settings first.');
      }
      final position = await GeoLocationService().getCurrentLocation();
      if (!mounted) return;
      await context.read<DonorController>().updateProfile(
        uid: uid,
        latitude: position.latitude,
        longitude: position.longitude,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_profileText('Approximate location updated.')),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is LocationOutsidePakistan
                ? AppLocalizations.of(context).locationInsidePakistan
                : e.toString(),
          ),
          action: SnackBarAction(
            label: _profileText('App settings'),
            onPressed: Geolocator.openAppSettings,
          ),
        ),
      );
    }
  }

  // ── Editable form fields ──
  Widget _buildEditFields() {
    return Column(
      children: [
        CustomTextField(
          controller: _nameController,
          label: _profileText('Full Name'),
          prefixIcon: Icons.person_outline_rounded,
          enabled: true,
          validator: AppValidators.validateName,
          inputFormatters: AppInputFormatters.name,
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _emailController,
          label: _profileText('Email'),
          prefixIcon: Icons.email_outlined,
          enabled: false,
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _phoneController,
          label: _profileText('Phone Number'),
          prefixIcon: Icons.phone_outlined,
          enabled: false,
          helperText: _profileText(
            'Change your number using SMS verification below.',
          ),
          keyboardType: TextInputType.phone,
        ),
        TextButton.icon(
          onPressed: _isLoading ? null : _changePhone,
          icon: const Icon(Icons.verified_user_outlined),
          label: Text(_profileText('Change phone with verification')),
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _cnicController,
          label: _profileText('CNIC (unverified, optional)'),
          hint: '12345-1234567-1',
          prefixIcon: Icons.badge_outlined,
          enabled: true,
          keyboardType: TextInputType.number,
          inputFormatters: AppInputFormatters.cnic,
          validator: AppValidators.validateCnic,
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _locationController,
          label: _profileText('City / general area'),
          inputFormatters: AppInputFormatters.address,
          validator:
              (value) => AppValidators.validateAddress(value, required: false),
          suffixIcon: IconButton(
            onPressed: _updateLocation,
            icon: Icon(Icons.my_location),
            tooltip: _profileText('Update approximate location'),
          ),
          prefixIcon: Icons.location_on_outlined,
          enabled: true,
        ),
        const SizedBox(height: AppSpacing.lg),
        DropdownButtonFormField<String>(
          initialValue: _bloodGroup,
          decoration: const InputDecoration(labelText: 'Blood Group'),
          items:
              const [
                'A+',
                'A-',
                'B+',
                'B-',
                'O+',
                'O-',
                'AB+',
                'AB-',
              ].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
          onChanged: (value) {
            if (value != null) setState(() => _bloodGroup = value);
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _addressController,
          label: _profileText('Address / general area'),
          inputFormatters: AppInputFormatters.address,
          validator: AppValidators.validateAddress,
          helperText: _profileText(
            'Visible to signed-in users. Avoid a precise home address.',
          ),
        ),
      ],
    );
  }
}

// ── Reusable section card wrapper ──────────────────────────────
class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: AppColors.primaryRed),
                const SizedBox(width: AppSpacing.sm),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

// ── Read-only info row ───────────────────────────────────────────
class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;
  final bool isLast;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: BoxDecoration(
        border:
            isLast
                ? null
                : Border(
                  bottom: BorderSide(color: Colors.grey.shade100, width: 1),
                ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.primaryRed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm + 2),
            ),
            child: Icon(icon, size: 18, color: AppColors.primaryRed),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

// ── Verified / not-verified chip ─────────────────────────────────
class _VerifiedChip extends StatelessWidget {
  final bool verified;
  const _VerifiedChip({required this.verified});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: (verified ? AppColors.success : AppColors.warning).withValues(
          alpha: 0.1,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            verified ? Icons.verified : Icons.error_outline,
            size: 13,
            color: verified ? AppColors.success : AppColors.warning,
          ),
          const SizedBox(width: 4),
          Text(
            dashboardText(
              context,
              verified ? 'Verified' : 'Unverified',
              verified ? 'تصدیق شدہ' : 'غیر تصدیق شدہ',
            ),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: verified ? AppColors.success : AppColors.warning,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
