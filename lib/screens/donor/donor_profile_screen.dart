import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../models/enums.dart';
import '../../models/user_model.dart';
import '../../services/app_mode_service.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../utils/location_helper.dart';
import '../../utils/validators.dart';
import '../auth/auth_gate.dart';
import '../auth/otp_verification_screen.dart';
import 'donor_logic.dart';
import 'eligibility_status_screen.dart';
import 'rewards_screen.dart';
import 'verification_upload_screen.dart';
import 'widgets/donor_widgets.dart';

/// Donor profile: public fields (users/{uid}) + private contact
/// (users/{uid}/private/contact). Shown as the dashboard's Profile tab.
class DonorProfileScreen extends StatefulWidget {
  const DonorProfileScreen({
    super.key,
    required this.user,
    this.embedded = true,
    this.actions,
  });

  final UserModel? user;
  final bool embedded;
  final List<Widget>? actions;

  @override
  State<DonorProfileScreen> createState() => DonorProfileScreenState();
}

class DonorProfileScreenState extends State<DonorProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _db = FirestoreService();
  final _auth = AuthService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;

  final _name = TextEditingController();
  final _city = TextEditingController();
  final _phone = TextEditingController();
  final _cnic = TextEditingController();
  String? _bloodGroup;

  // Saved baseline for unsaved-change detection.
  String _baseName = '';
  String _baseCity = '';
  String? _baseGroup;
  UserContact? _contact;
  bool _contactLoaded = false;
  String? _contactError;
  bool _initialised = false;

  bool _saving = false;
  bool _uploading = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _city, _phone, _cnic]) {
      c.addListener(_onEdit);
    }
    _syncFromUser(force: true);
    _loadContact();
  }

  @override
  void didUpdateWidget(covariant DonorProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncFromUser(force: !_initialised);
  }

  @override
  void dispose() {
    for (final c in [_name, _city, _phone, _cnic]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onEdit() {
    if (mounted) setState(() {});
  }

  void _syncFromUser({required bool force}) {
    final u = widget.user;
    if (u == null) return;
    // Don't overwrite what the user is typing.
    if (!force && hasUnsavedChanges) return;
    _baseName = u.name;
    _baseCity = u.city ?? '';
    _baseGroup = u.bloodGroup;
    _name.text = _baseName;
    _city.text = _baseCity;
    _bloodGroup = _baseGroup;
    _initialised = true;
  }

  Future<void> _loadContact() async {
    final uid = _uid;
    if (uid == null) return;
    try {
      final c = await _auth.getContact(uid);
      if (!mounted) return;
      setState(() {
        _contact = c;
        _contactLoaded = true;
        _contactError = null;
        _phone.text = c?.phone ?? '';
        _cnic.text = c?.cnic ?? '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _contactLoaded = true;
        _contactError = 'Could not load your phone and CNIC.';
      });
    }
  }

  bool get _contactDirty {
    if (!_contactLoaded || _contactError != null) return false;
    return trimmedChanged(_phone.text, _contact?.phone) ||
        trimmedChanged(_cnic.text, _contact?.cnic);
  }

  /// Whether the form has edits that are not saved yet.
  bool get hasUnsavedChanges =>
      _initialised &&
      (trimmedChanged(_name.text, _baseName) ||
          trimmedChanged(_city.text, _baseCity) ||
          _bloodGroup != _baseGroup ||
          _contactDirty);

  /// Restores the last saved values.
  void discardChanges() {
    setState(() {
      _name.text = _baseName;
      _city.text = _baseCity;
      _bloodGroup = _baseGroup;
      _phone.text = _contact?.phone ?? '';
      _cnic.text = _contact?.cnic ?? '';
    });
  }

  /// Asks the user whether to discard unsaved changes. Returns true when it
  /// is fine to leave (no changes, or the user chose to discard).
  Future<bool> confirmDiscard() async {
    if (!hasUnsavedChanges) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your profile edits have not been saved.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard')),
        ],
      ),
    );
    if (discard == true && mounted) {
      discardChanges();
      return true;
    }
    return false;
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? AppColors.error : null,
    ));
  }

  // ----------------------------------------------------------------- save

  Future<void> _save() async {
    final uid = _uid;
    if (uid == null || !(_formKey.currentState?.validate() ?? false)) return;

    final phoneText = _phone.text.trim();
    final cnicText = _cnic.text.trim();
    if (phoneText.isEmpty && cnicText.isNotEmpty) {
      _snack('Add your phone number to save your CNIC.', error: true);
      return;
    }

    setState(() => _saving = true);
    String? phoneToVerify;
    try {
      final updates = <String, dynamic>{};
      if (trimmedChanged(_name.text, _baseName)) {
        updates['name'] = _name.text.trim();
      }
      if (trimmedChanged(_city.text, _baseCity)) {
        final c = _city.text.trim();
        updates['city'] = c.isEmpty ? null : c;
      }
      if (_bloodGroup != _baseGroup) updates['bloodGroup'] = _bloodGroup;
      if (updates.isNotEmpty) await _db.updateUser(uid, updates);

      if (_contactDirty && phoneText.isNotEmpty) {
        final phone = Validators.normalizePhone(phoneText)!;
        final cnic = cnicText.isEmpty ? null : Validators.normalizeCnic(cnicText);
        await _auth.updateContact(uid, phone: phone, cnic: cnic);
        final verified = FirebaseAuth.instance.currentUser?.phoneNumber == phone;
        final phoneChanged = phone != _contact?.phone;
        _contact = UserContact(phone: phone, cnic: cnic, phoneVerified: verified);
        _phone.text = phone;
        _cnic.text = cnic ?? '';
        if (phoneChanged && !verified) phoneToVerify = phone;
      }

      if (!mounted) return;
      setState(() {
        _baseName = _name.text.trim();
        _baseCity = _city.text.trim();
        _baseGroup = _bloodGroup;
        _name.text = _baseName;
        _city.text = _baseCity;
      });
      _snack('Profile saved');
    } on FirestoreServiceException catch (e) {
      _snack(e.message, error: true);
    } catch (e) {
      _snack('Could not save your profile. ${friendlyError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }

    if (phoneToVerify != null && mounted) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => OtpVerificationScreen(
          phone: phoneToVerify!,
          onFinished: (ctx) => Navigator.of(ctx).pop(),
        ),
      ));
      if (mounted) await _loadContact();
    }
  }

  Future<void> _verifyPhone() async {
    final phone = _contact?.phone;
    if (phone == null || phone.isEmpty) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => OtpVerificationScreen(
        phone: phone,
        onFinished: (ctx) => Navigator.of(ctx).pop(),
      ),
    ));
    if (mounted) await _loadContact();
  }

  // ------------------------------------------------------------- location

  Future<void> _setShareLocation(bool share) async {
    final uid = _uid;
    if (uid == null) return;
    setState(() => _locating = true);
    try {
      if (share) {
        final loc = await LocationHelper.getApproximateLocation();
        if (loc == null) throw Exception('Location unavailable');
        await _db.updateUser(uid, {
          'shareLocation': true,
          'approxLat': loc.lat,
          'approxLng': loc.lng,
        });
        _snack('Approximate location shared (about 1 km accuracy).');
      } else {
        await _db.updateUser(uid, {
          'shareLocation': false,
          'approxLat': null,
          'approxLng': null,
        });
        _snack('Location sharing turned off.');
      }
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _updateLocation() async {
    final uid = _uid;
    if (uid == null) return;
    setState(() => _locating = true);
    try {
      final loc = await LocationHelper.getApproximateLocation();
      if (loc == null) throw Exception('Location unavailable');
      await _db.updateUser(uid, {'approxLat': loc.lat, 'approxLng': loc.lng});
      _snack('Approximate location updated.');
    } catch (e) {
      _snack(e.toString().replaceFirst('Exception: ', ''), error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  // ---------------------------------------------------------------- photo

  Future<void> _pickPhoto() async {
    final uid = _uid;
    if (uid == null) return;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
    } catch (_) {
      _snack('Could not open your photos.', error: true);
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final bytes = await file.readAsBytes();
      final problem = validateAvatar(bytes: bytes.length, fileName: file.name);
      if (problem != null) {
        _snack(problem, error: true);
        return;
      }
      final ref = FirebaseStorage.instance.ref('users/$uid/profile/avatar.jpg');
      await ref.putData(
        bytes,
        SettableMetadata(contentType: avatarContentType(file.name)),
      );
      final url = await ref.getDownloadURL();
      await _db.updateUser(uid, {'profileImageUrl': url});
      _snack('Profile photo updated.');
    } catch (e) {
      _snack('Photo upload failed. ${friendlyError(e)}', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  // --------------------------------------------------------------- signout

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: hasUnsavedChanges
            ? const Text('Your unsaved profile changes will be lost.')
            : null,
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AuthService().signOut();
    if (!mounted) return;
    AppRoutes.restart(context);
  }

  // ------------------------------------------------------------------- UI

  ({String label, Color color, IconData icon}) _verification(String raw) {
    switch (VerificationStatus.parse(raw)) {
      case VerificationStatus.verified:
        return (label: 'Verified donor', color: AppColors.success, icon: Icons.verified);
      case VerificationStatus.pending:
        return (label: 'Verification pending', color: AppColors.warning, icon: Icons.hourglass_top);
      case VerificationStatus.rejected:
        return (label: 'Verification rejected', color: AppColors.error, icon: Icons.cancel);
      case VerificationStatus.revoked:
        return (label: 'Verification revoked', color: AppColors.error, icon: Icons.block);
      case VerificationStatus.unverified:
        return (label: 'Not verified', color: AppColors.textSecondary, icon: Icons.shield_outlined);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        automaticallyImplyLeading: !widget.embedded,
        actions: widget.actions,
      ),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : _form(user),
    );
  }

  Widget _form(UserModel user) {
    final v = _verification(user.verificationStatus);
    final img = user.profileImageUrl;
    final dirty = hasUnsavedChanges;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 48,
                  backgroundColor: AppColors.primaryRed.withValues(alpha: 0.12),
                  foregroundImage:
                      (img != null && img.isNotEmpty) ? NetworkImage(img) : null,
                  child: Text(
                    firstName(user.name).substring(0, 1).toUpperCase(),
                    style: const TextStyle(
                        fontSize: 36, color: AppColors.primaryRed),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: _uploading
                      ? const CircleAvatar(
                          radius: 16,
                          child: SizedBox(
                              width: 16,
                              height: 16,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2)))
                      : IconButton.filled(
                          tooltip: 'Change photo',
                          onPressed: _pickPhoto,
                          icon: const Icon(Icons.camera_alt, size: 18),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Center(child: Text(user.email, style: const TextStyle(color: AppColors.textSecondary))),
          const SizedBox(height: 6),
          Center(child: StatusChip(label: v.label, color: v.color)),
          if (user.isDonor && user.verificationStatus != 'verified')
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.verified_user_outlined),
                label: Text(user.verificationStatus == 'pending'
                    ? 'View verification status'
                    : 'Get verified'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => VerificationUploadScreen(
                        verificationStatus: user.verificationStatus))),
              ),
            ),
          const SizedBox(height: 20),
          const _Section('Public profile'),
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(
                labelText: 'Full name', prefixIcon: Icon(Icons.person)),
            textCapitalization: TextCapitalization.words,
            validator: Validators.validateName,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: AppConstants.bloodGroups.contains(_bloodGroup)
                ? _bloodGroup
                : null,
            decoration: const InputDecoration(
                labelText: 'Blood group', prefixIcon: Icon(Icons.bloodtype)),
            items: [
              for (final g in AppConstants.bloodGroups)
                DropdownMenuItem(value: g, child: Text(g)),
            ],
            onChanged: (g) => setState(() => _bloodGroup = g),
            validator: (g) => g == null ? 'Choose your blood group' : null,
          ),
          if (_bloodGroup != _baseGroup && _baseGroup != null)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Changing your blood group changes which requests you are matched with. Only change it if you are sure.',
                style: TextStyle(color: AppColors.warning, fontSize: 12),
              ),
            ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _city,
            decoration: const InputDecoration(
                labelText: 'City', prefixIcon: Icon(Icons.location_city)),
            textCapitalization: TextCapitalization.words,
            validator: (s) => (s ?? '').trim().length > 60
                ? 'City name is too long'
                : null,
          ),
          const SizedBox(height: 20),
          const _Section('Private contact (only you and admins can see this)'),
          if (!_contactLoaded)
            const LinearProgressIndicator()
          else if (_contactError != null)
            ErrorState(message: _contactError!, onRetry: _loadContact)
          else ...[
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: 'Phone number',
                hintText: '03XXXXXXXXX',
                prefixIcon: const Icon(Icons.phone),
                suffixIcon: (_contact?.phoneVerified ?? false) &&
                        !trimmedChanged(_phone.text, _contact?.phone)
                    ? const Tooltip(
                        message: 'Verified',
                        child: Icon(Icons.verified, color: AppColors.success))
                    : null,
              ),
              validator: (s) =>
                  (s ?? '').trim().isEmpty ? null : Validators.validatePhone(s),
            ),
            if (_contact != null &&
                !_contact!.phoneVerified &&
                !trimmedChanged(_phone.text, _contact!.phone))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _verifyPhone,
                  icon: const Icon(Icons.sms),
                  label: const Text('Verify this number by SMS'),
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _cnic,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'CNIC (optional)',
                hintText: '35202-1234567-1',
                prefixIcon: Icon(Icons.badge),
              ),
              validator: (s) => Validators.validateCnic(s),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: (!dirty || _saving) ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save),
              label: Text(dirty ? 'Save changes' : 'All changes saved'),
            ),
          ),
          if (dirty)
            TextButton(
                onPressed: discardChanges,
                child: const Text('Discard changes')),
          const SizedBox(height: 20),
          const _Section('Location'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: user.shareLocation,
            onChanged: _locating ? null : _setShareLocation,
            title: const Text('Share my approximate location'),
            subtitle: const Text(
                'Rounded to about 1 km. Lets nearby requesters find you. Turning it off removes it from your profile.'),
          ),
          if (user.shareLocation)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.my_location),
              title: const Text('Update my approximate location'),
              subtitle: Text(user.approxLat == null
                  ? 'Not set'
                  : 'Saved: ${user.approxLat!.toStringAsFixed(2)}, ${user.approxLng!.toStringAsFixed(2)}'),
              trailing: _locating
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh),
              onTap: _locating ? null : _updateLocation,
            ),
          const SizedBox(height: 12),
          const _Section('More'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_available),
            title: const Text('Eligibility'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const EligibilityStatusScreen())),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.workspace_premium),
            title: const Text('Rewards'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const RewardsScreen())),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.swap_horiz),
            title: const Text('Switch to receiver mode'),
            onTap: () async {
              if (await confirmDiscard() && mounted) {
                await AppModeService.switchMode(context, to: AppMode.receiver);
              }
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout, color: AppColors.error),
            title: const Text('Sign out',
                style: TextStyle(color: AppColors.error)),
            onTap: _signOut,
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: AppColors.textSecondary)),
      );
}
