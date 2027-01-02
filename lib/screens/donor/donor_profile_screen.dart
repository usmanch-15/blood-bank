import '../../utils/feedback.dart';
import '../../utils/location_helper.dart';
import '../../l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import '../../controllers/donor_controller.dart';
import '../../services/geo_location_service.dart';
import '../../services/settings_service.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../utils/validators.dart';
import '../../utils/input_formatters.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/custom_button.dart';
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
          const SnackBar(
            content: Text('Profile photo updated!'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadingPhoto = false);
      AppFeedback.error(context, e);
    }
  }

  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;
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
        const SnackBar(
          content: Text('Profile updated successfully!'),
          backgroundColor: AppColors.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      AppFeedback.error(context, e);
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
                title: Text('Discard profile changes?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: Text('Keep editing'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text('Discard'),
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
          title: Text('My Profile'),
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          centerTitle: true,
          elevation: 0,
          actions: [
            if (!_isEditing)
              IconButton(
                icon: Icon(Icons.edit_rounded),
                onPressed: () => setState(() => _isEditing = true),
                tooltip: 'Edit Profile',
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
                child: Text(AppLocalizations.of(context).cancel),
              ),
          ],
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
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
                                          profileImageUrl.toString().isNotEmpty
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
                          PositionedDirectional(
                            bottom: 0,
                            end: 0,
                            child: Semantics(
                              button: true,
                              label: 'Change profile photo',
                              child: Material(
                                color: Theme.of(context).colorScheme.surface,
                                shape: CircleBorder(
                                  side: BorderSide(
                                    color: AppColors.primaryRed,
                                    width: 2,
                                  ),
                                ),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap:
                                      _uploadingPhoto
                                          ? null
                                          : _pickAndUploadPhoto,
                                  child: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child:
                                        _uploadingPhoto
                                            ? const Padding(
                                              padding: EdgeInsets.all(13),
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: AppColors.primaryRed,
                                              ),
                                            )
                                            : const Icon(
                                              Icons.camera_alt_rounded,
                                              color: AppColors.primaryRed,
                                              size: 20,
                                            ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      _nameController.text.isEmpty
                          ? 'Donor'
                          : _nameController.text,
                      style: AppTypography.display(
                        context,
                        color: Colors.white,
                      ).copyWith(fontSize: 21),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      email,
                      style: AppTypography.caption(
                        context,
                        color: Colors.white.withValues(alpha: 0.88),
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
                          const Icon(
                            Icons.water_drop_rounded,
                            color: Colors.white,
                            size: 16,
                          ),
                          const SizedBox(width: AppSpacing.xs + 2),
                          Text(
                            'Blood Group: $bloodGroup',
                            style: AppTypography.label(
                              context,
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
                          title: 'Personal Information',
                          icon: Icons.badge_outlined,
                          child:
                              _isEditing
                                  ? _buildEditFields()
                                  : _buildReadOnlyFields(email, phoneVerified),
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
          TextButton(onPressed: _loadOwnPrivateInfo, child: Text('Retry')),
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
          label: 'Full Name',
          value: _nameController.text.isEmpty ? '—' : _nameController.text,
        ),
        _InfoRow(icon: Icons.email_outlined, label: 'Email', value: email),
        _InfoRow(
          icon: Icons.phone_outlined,
          label: 'Phone Number',
          value:
              _phoneController.text.isEmpty
                  ? 'Not added'
                  : _phoneController.text,
          trailing: _VerifiedChip(verified: phoneVerified),
        ),
        if (!phoneVerified && _phoneController.text.trim().isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: _verifyPhone,
              icon: Icon(Icons.verified_user_outlined, size: 16),
              label: Text('Verify Now'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryRed,
              ),
            ),
          ),
        _InfoRow(
          icon: Icons.badge_outlined,
          label: 'CNIC',
          value:
              _cnicController.text.isEmpty ? 'Not added' : _cnicController.text,
        ),
        _InfoRow(
          icon: Icons.location_on_outlined,
          label: 'City / general area',
          trailing: IconButton(
            onPressed: _updateLocation,
            icon: Icon(Icons.my_location),
            tooltip: 'Update approximate location',
          ),
          value:
              _locationController.text.isEmpty
                  ? 'Not added'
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
            title: const Text('Verify a new phone number'),
            content: Form(
              key: form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: TextFormField(
                controller: phone,
                keyboardType: TextInputType.phone,
                inputFormatters: AppInputFormatters.phone,
                validator: AppValidators.validatePhone,
                decoration: const InputDecoration(labelText: 'Mobile number'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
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
                child: const Text('Send verification code'),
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
        if (!mounted) return;
        final enable = await showDialog<bool>(
          context: context,
          builder:
              (ctx) => AlertDialog(
                title: const Text('Enable location sharing?'),
                content: const Text(
                  'Your approximate location is used only so nearby receivers '
                  'can find compatible donors on the map.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Enable & update'),
                  ),
                ],
              ),
        );
        if (enable != true || !mounted) return;
        await SettingsService().setLocationSharing(true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Location sharing enabled and location updated.'),
            ),
          );
        }
        return;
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
          const SnackBar(content: Text('Approximate location updated.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is LocationOutsidePakistan
                ? AppLocalizations.of(context).locationInsidePakistan
                : AppFeedback.message(e),
          ),
          action: SnackBarAction(
            label: 'App settings',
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
          label: 'Full Name',
          prefixIcon: Icons.person_outline_rounded,
          enabled: true,
          validator: AppValidators.validateName,
          inputFormatters: AppInputFormatters.name,
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _emailController,
          label: 'Email',
          prefixIcon: Icons.email_outlined,
          enabled: false,
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _phoneController,
          label: 'Phone Number',
          prefixIcon: Icons.phone_outlined,
          enabled: false,
          helperText: 'Change your number using SMS verification below.',
          keyboardType: TextInputType.phone,
        ),
        TextButton.icon(
          onPressed: _isLoading ? null : _changePhone,
          icon: const Icon(Icons.verified_user_outlined),
          label: const Text('Change phone with verification'),
        ),
        const SizedBox(height: AppSpacing.lg),
        CustomTextField(
          controller: _cnicController,
          label: 'CNIC (unverified, optional)',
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
          label: 'City / general area',
          inputFormatters: AppInputFormatters.address,
          validator:
              (value) => AppValidators.validateAddress(value, required: false),
          suffixIcon: IconButton(
            onPressed: _updateLocation,
            icon: Icon(Icons.my_location),
            tooltip: 'Update approximate location',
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
          label: 'Address / general area',
          inputFormatters: AppInputFormatters.address,
          validator: AppValidators.validateAddress,
          helperText:
              'Visible to signed-in users. Avoid a precise home address.',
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
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.7)),
        boxShadow:
            isLight
                ? [
                  BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 12,
                    offset: const Offset(0, 3),
                  ),
                ]
                : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: c.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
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
    final c = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      decoration: BoxDecoration(
        border:
            isLast
                ? null
                : Border(
                  bottom: BorderSide(
                    color: c.outlineVariant.withValues(alpha: 0.55),
                    width: 1,
                  ),
                ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.primaryContainer.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm + 2),
            ),
            child: Icon(icon, size: 18, color: c.onPrimaryContainer),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: c.onSurface,
                  ),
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
    final color =
        verified
            ? AppColors.adaptiveSuccess(context)
            : AppColors.adaptiveWarning(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            verified ? Icons.verified : Icons.error_outline,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            verified ? 'Verified' : 'Unverified',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
