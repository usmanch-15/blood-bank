import 'package:cloud_firestore/cloud_firestore.dart';
import '../../l10n/app_localizations.dart';
import '../maps/hospital_location_screen.dart';
import '../maps/nearby_donors_map_screen.dart';
import '../../widgets/unsaved_changes_guard.dart';
import '../../controllers/auth_controller.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../../models/blood_request_model.dart';
import '../../services/firestore_service.dart';

import '../../utils/validators.dart';
import '../../utils/feedback.dart';
import '../../utils/input_formatters.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/status_badge.dart';
// ✅ NEW — post-submit map redirect

/// ✅ UI POLISH ONLY — every piece of logic below (Firestore save, geo
/// location fetch, nearby-donor search + notify, validators) is byte-for-
/// byte unchanged from the previous version. Only the visual layer changed:
/// gradient header, sectioned form with dividers, colored blood-group/
/// urgency chip selectors instead of plain dropdowns, CustomTextField for
/// consistent styling.
class BloodRequestFormScreen extends StatefulWidget {
  const BloodRequestFormScreen({super.key});

  @override
  State<BloodRequestFormScreen> createState() => _BloodRequestFormScreenState();
}

class _BloodRequestFormScreenState extends State<BloodRequestFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _formScrollController = ScrollController();
  final FirestoreService _firestoreService = FirestoreService();

  final _patientNameController = TextEditingController();
  final _patientAgeController = TextEditingController();
  final _hospitalNameController = TextEditingController();
  final _hospitalAddressController = TextEditingController();
  final _unitsRequiredController = TextEditingController();
  final _contactNumberController = TextEditingController();
  final _reasonController = TextEditingController();

  String _selectedBloodGroup = 'B+';
  String _selectedUrgency = 'Normal';
  String _selectedGender = 'Male';
  DateTime? _requiredByDate;

  bool _isLoading = false;
  bool _dirty = false;
  final String _submissionId =
      FirebaseFirestore.instance.collection('blood_requests').doc().id;
  double? _currentLat;
  double? _currentLng;
  String? _hospitalId;
  bool _hospitalSelectionError = false;

  final List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'O+',
    'O-',
    'AB+',
    'AB-',
  ];

  final List<String> _urgencyLevels = ['Critical', 'Urgent', 'Normal', 'Low'];

  final List<String> _genders = ['Male', 'Female', 'Other'];

  @override
  void initState() {
    super.initState();
  }

  Future<void> _pickHospital() async {
    final selection = await Navigator.push<LocationSelection>(
      context,
      MaterialPageRoute(builder: (_) => HospitalLocationScreen()),
    );
    if (selection != null && mounted) {
      setState(() {
        _currentLat = selection.point.latitude;
        _currentLng = selection.point.longitude;
        _hospitalId = selection.hospitalId;
        _hospitalNameController.text = selection.hospitalName;
        _hospitalAddressController.text = selection.address;
        _dirty = true;
        _hospitalSelectionError = false;
      });
      if (selection.hospitalName.isEmpty) {
        FocusScope.of(context).requestFocus(_hospitalNameFocusNode);
      }
    }
  }

  final _hospitalNameFocusNode = FocusNode();

  Future<void> _selectDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );

    if (picked != null) {
      if (mounted) {
        setState(() {
          _requiredByDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            23,
            59,
          );
          _dirty = true;
        });
      }
    }
  }

  Future<void> _submitRequest() async {
    final hasHospitalLocation = _currentLat != null && _currentLng != null;
    setState(() => _hospitalSelectionError = !hasHospitalLocation);
    final isValid = _formKey.currentState!.validate();
    if (!hasHospitalLocation) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).selectHospitalPoint),
        ),
      );
      return;
    }
    if (!isValid) return;

    if (_requiredByDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).requiredDateMissing),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final age = int.tryParse(_patientAgeController.text.trim());
    final units = int.tryParse(_unitsRequiredController.text.trim());

    if (age == null || units == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).invalidAgeUnits),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('User not authenticated');

      final request = BloodRequestModel(
        id: _submissionId,
        requesterId: user.uid,
        requesterName:
            context.read<AuthController>().currentUser?.name ??
            user.displayName ??
            '',
        requesterPhone: AppValidators.normalizePhone(
          _contactNumberController.text,
        ),
        patientName: _patientNameController.text.trim(),
        patientAge: age,
        patientGender: _selectedGender,
        bloodGroup: _selectedBloodGroup,
        unitsRequired: units,
        quantity: units,
        hospitalName: _hospitalNameController.text.trim(),
        hospitalId: _hospitalId,
        hospitalAddress: _hospitalAddressController.text.trim(),
        urgency: _selectedUrgency,
        reason: _reasonController.text.trim(),
        contactNumber: AppValidators.normalizePhone(
          _contactNumberController.text,
        ),
        requiredBy: _requiredByDate!,
        status: 'pending',
        createdAt: DateTime.now(),
        location: _hospitalAddressController.text.trim(),
        latitude: _currentLat,
        longitude: _currentLng,
      );
      final requestId = await _firestoreService.createBloodRequest(request);

      if (mounted) {
        setState(() {
          _dirty = false;
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).requestSubmitted),
            backgroundColor: Colors.green,
          ),
        );

        // The map lets the receiver inspect compatible donors and widen the
        // search radius without creating another request.
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder:
                (_) => NearbyDonorsMapScreen(
                  requestId: requestId,
                  bloodGroup: _selectedBloodGroup,
                  unitsNeeded: units,
                ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.error(context, e);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    return UnsavedChangesGuard(
      dirty: _dirty,
      busy: _isLoading,
      onDiscard: () => setState(() => _dirty = false),
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(title: Text(l.createBloodRequest)),
        body: Form(
          key: _formKey,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onChanged: () {
            if (!_dirty) setState(() => _dirty = true);
          },
          child: SingleChildScrollView(
            controller: _formScrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              28 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DashboardPanel(
                      tint: c.primaryContainer.withValues(alpha: 0.4),
                      borderColor: c.primary.withValues(alpha: 0.25),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline_rounded, color: c.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              dashboardText(
                                context,
                                'Nearby matching donors will be notified automatically once you submit.',
                                'درخواست جمع کرانے پر قریبی موزوں عطیہ دہندگان کو خودکار اطلاع مل جائے گی۔',
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),

                    DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionTitle(
                            dashboardText(
                              context,
                              'Patient Information',
                              'مریض کی معلومات',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _patientNameController,
                            label: dashboardText(
                              context,
                              'Patient Name',
                              'مریض کا نام',
                            ),
                            prefixIcon: Icons.person_outline,
                            inputFormatters: AppInputFormatters.name,
                            validator: AppValidators.validateName,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _patientAgeController,
                            label: dashboardText(context, 'Age', 'عمر'),
                            prefixIcon: Icons.cake_outlined,
                            keyboardType: TextInputType.number,
                            inputFormatters: AppInputFormatters.age,
                            validator: AppValidators.validateAge,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _genderSelector(),
                        ],
                      ),
                    ),

                    DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _sectionTitle(
                            dashboardText(
                              context,
                              'Blood Requirement',
                              'خون کی ضرورت',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            dashboardText(
                              context,
                              'Blood Group',
                              'خون کا گروپ',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.onSurfaceVariant),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _bloodGroupSelector(),
                          const SizedBox(height: AppSpacing.lg),
                          Text(
                            dashboardText(
                              context,
                              'Urgency Level',
                              'ضرورت کی شدت',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.onSurfaceVariant),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _urgencySelector(),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _unitsRequiredController,
                            label: dashboardText(
                              context,
                              'Units Required',
                              'مطلوبہ یونٹس',
                            ),
                            prefixIcon: Icons.bloodtype_outlined,
                            keyboardType: TextInputType.number,
                            inputFormatters: AppInputFormatters.units,
                            validator: AppValidators.validateUnitsRequired,
                          ),
                        ],
                      ),
                    ),

                    DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sectionTitle(
                            dashboardText(
                              context,
                              'Hospital & Schedule',
                              'ہسپتال اور وقت',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            dashboardText(
                              context,
                              'Select a hospital by name to set the meeting location on the map.',
                              'نقشے پر مقام متعین کرنے کے لیے ہسپتال منتخب کریں۔',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.onSurfaceVariant),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton.icon(
                            onPressed: _pickHospital,
                            icon: const Icon(Icons.pin_drop_outlined),
                            label: Text(
                              _currentLat == null
                                  ? dashboardText(
                                    context,
                                    'Select hospital on map',
                                    'نقشے پر ہسپتال منتخب کریں',
                                  )
                                  : dashboardText(
                                    context,
                                    'Change selected hospital',
                                    'منتخب ہسپتال تبدیل کریں',
                                  ),
                            ),
                          ),
                          if (_hospitalSelectionError)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                l.selectHospitalPoint,
                                style: TextStyle(color: c.error, fontSize: 12.5),
                              ),
                            ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _hospitalNameController,
                            label: dashboardText(
                              context,
                              'Hospital Name',
                              'ہسپتال کا نام',
                            ),
                            prefixIcon: Icons.local_hospital_outlined,
                            validator: AppValidators.validateHospitalName,
                            focusNode: _hospitalNameFocusNode,
                            inputFormatters: AppInputFormatters.hospitalName,
                            onChanged: (_) => _hospitalId = null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _hospitalAddressController,
                            label: dashboardText(
                              context,
                              'Hospital Address',
                              'ہسپتال کا پتہ',
                            ),
                            prefixIcon: Icons.location_on_outlined,
                            validator: (v) => AppValidators.validateAddress(v),
                            inputFormatters: AppInputFormatters.address,
                            onChanged: (_) => _hospitalId = null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _contactNumberController,
                            label: l.contactNumber,
                            prefixIcon: Icons.phone_outlined,
                            keyboardType: TextInputType.phone,
                            inputFormatters: AppInputFormatters.phone,
                            validator: AppValidators.validatePhone,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            controller: _reasonController,
                            label: dashboardText(
                              context,
                              'Reason / Notes (optional)',
                              'وجہ / نوٹ (اختیاری)',
                            ),
                            prefixIcon: Icons.notes_outlined,
                            maxLines: 3,
                            inputFormatters: AppInputFormatters.notes,
                            validator: AppValidators.validateNotes,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          InkWell(
                            onTap: _selectDate,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                            child: InputDecorator(
                              decoration: InputDecoration(
                                labelText: l.requiredByDate,
                                prefixIcon: const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 20,
                                ),
                              ),
                              child: Text(
                                _requiredByDate == null
                                    ? dashboardText(
                                      context,
                                      'Select Date',
                                      'تاریخ منتخب کریں',
                                    )
                                    : DateFormat(
                                      'dd MMM yyyy',
                                    ).format(_requiredByDate!),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.sm),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _isLoading ? null : _submitRequest,
                        icon:
                            _isLoading
                                ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                                : const Icon(Icons.send_rounded, size: 18),
                        label: Text(
                          dashboardText(
                            context,
                            'Submit Request',
                            'درخواست جمع کریں',
                          ),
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
    );
  }

  Widget _sectionTitle(String text) => Text(
    text,
    style: Theme.of(
      context,
    ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
  );

  Widget _genderSelector() {
    final c = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children:
          _genders.map((g) {
            final selected = _selectedGender == g;
            return ChoiceChip(
              label: Text(g),
              selected: selected,
              onSelected:
                  (_) => setState(() {
                    _selectedGender = g;
                    _dirty = true;
                  }),
              selectedColor: c.primaryContainer,
              labelStyle: TextStyle(
                color: selected ? c.onPrimaryContainer : c.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
              side: BorderSide(
                color: selected ? c.primary : c.outlineVariant,
              ),
            );
          }).toList(),
    );
  }

  Widget _bloodGroupSelector() {
    final c = Theme.of(context).colorScheme;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children:
          _bloodGroups.map((bg) {
            final selected = _selectedBloodGroup == bg;
            return InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
              onTap:
                  () => setState(() {
                    _selectedBloodGroup = bg;
                    _dirty = true;
                  }),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40, minWidth: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  gradient: selected ? AppColors.primaryGradient : null,
                  color: selected ? null : c.surfaceContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                  border: Border.all(
                    color: selected ? Colors.transparent : c.outlineVariant,
                  ),
                ),
                child: Text(
                  bg,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? Colors.white : c.onSurface,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          }).toList(),
    );
  }

  Widget _urgencySelector() {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children:
          _urgencyLevels.map((u) {
            final selected = _selectedUrgency == u;
            return InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
              onTap:
                  () => setState(() {
                    _selectedUrgency = u;
                    _dirty = true;
                  }),
              child: Opacity(
                opacity: selected ? 1.0 : 0.48,
                child: UrgencyBadge(urgency: u),
              ),
            );
          }).toList(),
    );
  }

  @override
  void dispose() {
    _hospitalNameFocusNode.dispose();
    _patientNameController.dispose();
    _patientAgeController.dispose();
    _hospitalNameController.dispose();
    _hospitalAddressController.dispose();
    _unitsRequiredController.dispose();
    _contactNumberController.dispose();
    _reasonController.dispose();
    super.dispose();
  }
}
