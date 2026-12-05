import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../models/blood_request_model.dart';
import '../../models/enums.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../utils/validators.dart';
import '../maps/hospital_location_picker_screen.dart';
import '../requests/request_tracking_screen.dart';
import 'receiver_logic.dart';

/// Create a blood request (spec 6.3). The document id is generated once in
/// [initState] so a retry after a network error never creates a duplicate.
class BloodRequestFormScreen extends StatefulWidget {
  const BloodRequestFormScreen({super.key});

  @override
  State<BloodRequestFormScreen> createState() => _BloodRequestFormScreenState();
}

class _BloodRequestFormScreenState extends State<BloodRequestFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firestore = FirestoreService();

  final _patientNameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  late final String _requestId;
  String _gender = 'Male';
  String? _bloodGroup;
  Urgency _urgency = Urgency.normal;
  int _units = 1;
  HospitalLocation? _hospital;
  DateTime _requiredBy = RequestFormRules.defaultRequiredBy();

  String _requesterName = '';
  bool _submitting = false;
  bool _submitted = false;
  String? _hospitalError;
  String? _requiredByError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _requestId = _firestore.newRequestId();
    _prefill();
  }

  Future<void> _prefill() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final auth = AuthService();
    try {
      final contact = await auth.getContact(user.uid);
      if (mounted && contact != null && _phoneCtrl.text.isEmpty) {
        _phoneCtrl.text = contact.phone;
      }
    } catch (_) {
      // Contact is optional for prefill; the user can type it.
    }
    try {
      final profile = await auth.getUserData(user.uid);
      if (mounted && profile != null) {
        setState(() => _requesterName = profile.name);
      }
    } catch (_) {
      // Name falls back to the Auth display name on submit.
    }
  }

  @override
  void dispose() {
    _patientNameCtrl.dispose();
    _ageCtrl.dispose();
    _phoneCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickHospital() async {
    final result = await Navigator.of(context).push<HospitalLocation>(
      MaterialPageRoute(
        builder: (_) => HospitalLocationPickerScreen(initial: _hospital),
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _hospital = result;
      _hospitalError = null;
    });
  }

  Future<void> _pickRequiredBy() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _requiredBy.isAfter(now) ? _requiredBy : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 60)),
      helpText: 'Blood needed by (date)',
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_requiredBy),
      helpText: 'Blood needed by (time)',
    );
    if (!mounted || time == null) return;
    final picked = RequestFormRules.combine(date, time.hour, time.minute);
    setState(() {
      _requiredBy = picked;
      _requiredByError = RequestFormRules.validateRequiredBy(picked);
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitError = null;
      _hospitalError = _hospital == null ? 'Choose the hospital on the map' : null;
      _requiredByError = RequestFormRules.validateRequiredBy(_requiredBy);
    });
    final formOk = _formKey.currentState?.validate() ?? false;
    if (!formOk || _hospitalError != null || _requiredByError != null) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() => _submitError = 'Please sign in again.');
      return;
    }
    final hospital = _hospital!;
    final request = BloodRequestModel(
      id: _requestId,
      requesterId: user.uid,
      requesterName: _requesterName.isNotEmpty
          ? _requesterName
          : (user.displayName ?? ''),
      patientName: _patientNameCtrl.text.trim(),
      patientAge: int.parse(_ageCtrl.text.trim()),
      patientGender: _gender,
      bloodGroup: _bloodGroup!,
      urgency: _urgency.value,
      unitsNeeded: _units,
      hospitalName: hospital.name,
      hospitalAddress: hospital.address,
      hospitalLat: hospital.lat,
      hospitalLng: hospital.lng,
      notes: _notesCtrl.text.trim(),
      requiredBy: _requiredBy,
      contactPhone: Validators.normalizePhone(_phoneCtrl.text),
    );

    setState(() => _submitting = true);
    try {
      final id = await _firestore.createBloodRequest(request, requestId: _requestId);
      if (!mounted) return;
      _submitted = true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_urgency.needsReview
            ? 'Request created. An admin will review it before donors are alerted.'
            : 'Request created. Nearby compatible donors will be alerted.'),
      ));
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => RequestTrackingScreen(requestId: id),
      ));
    } on FirestoreServiceException catch (e) {
      if (mounted) setState(() => _submitError = e.message);
    } on FirebaseException catch (e) {
      if (!mounted) return;
      setState(() => _submitError = e.code == 'permission-denied'
          ? 'The request was refused. Check that the deadline is in the future '
              'and your account is active.'
          : 'Could not save the request (${e.code}). Check your connection and '
              'try again — retrying will not create a duplicate.');
    } catch (_) {
      if (mounted) {
        setState(() => _submitError =
            'Something went wrong. Please try again — retrying will not create a duplicate.');
      }
    } finally {
      if (mounted && !_submitted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Create blood request')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _section('Patient'),
              TextFormField(
                controller: _patientNameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Patient name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: RequestFormRules.validatePatientName,
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _ageCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Age'),
                      validator: RequestFormRules.validateAge,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _gender,
                      decoration: const InputDecoration(labelText: 'Gender'),
                      items: const [
                        DropdownMenuItem(value: 'Male', child: Text('Male')),
                        DropdownMenuItem(value: 'Female', child: Text('Female')),
                        DropdownMenuItem(value: 'Other', child: Text('Other')),
                      ],
                      onChanged: (v) => setState(() => _gender = v ?? 'Male'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              _section('Blood needed'),
              DropdownButtonFormField<String>(
                initialValue: _bloodGroup,
                decoration: const InputDecoration(
                  labelText: 'Blood group',
                  prefixIcon: Icon(Icons.bloodtype_outlined),
                ),
                items: [
                  for (final g in AppConstants.bloodGroups)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => setState(() => _bloodGroup = v),
                validator: (v) => v == null ? 'Choose a blood group' : null,
              ),
              const SizedBox(height: 16),
              Text('Units needed', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 4),
              UnitsStepper(
                value: _units,
                onChanged: (v) => setState(() => _units = v),
              ),
              const SizedBox(height: 16),
              Text('Urgency', style: theme.textTheme.bodyMedium),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final u in Urgency.values)
                    ChoiceChip(
                      label: Text(u.label),
                      selected: _urgency == u,
                      selectedColor: urgencyColor(u).withValues(alpha: 0.2),
                      onSelected: (_) => setState(() => _urgency = u),
                    ),
                ],
              ),
              if (_urgency.needsReview)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _InfoBanner(
                    icon: Icons.admin_panel_settings_outlined,
                    color: AppColors.warning,
                    text: '${_urgency.label} requests are reviewed by an admin '
                        'before donors are alerted (usually within 2 hours). '
                        'For a life-threatening emergency use SOS instead.',
                  ),
                ),
              const SizedBox(height: 20),
              _section('Where and when'),
              _PickerTile(
                icon: Icons.local_hospital_outlined,
                title: _hospital?.name ?? 'Choose hospital on map',
                subtitle: _hospital == null
                    ? 'Search, tap the map or use your location'
                    : (_hospital!.address.isEmpty
                        ? '${_hospital!.lat.toStringAsFixed(4)}, ${_hospital!.lng.toStringAsFixed(4)}'
                        : _hospital!.address),
                error: _hospitalError,
                onTap: _pickHospital,
              ),
              const SizedBox(height: 12),
              _PickerTile(
                icon: Icons.schedule,
                title: 'Needed by ${DateFormat('EEE d MMM, h:mm a').format(_requiredBy)}',
                subtitle: 'Tap to change date and time',
                error: _requiredByError,
                onTap: _pickRequiredBy,
              ),
              const SizedBox(height: 20),
              _section('Contact'),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Contact phone',
                  hintText: '03XXXXXXXXX',
                  prefixIcon: Icon(Icons.phone_outlined),
                  helperText: 'Shared only with donors who commit to donate',
                ),
                validator: Validators.validatePhone,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                maxLength: RequestFormRules.maxNotesLength,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Ward, bed number, reason…',
                  alignLabelWithHint: true,
                ),
                validator: RequestFormRules.validateNotes,
              ),
              if (_submitError != null) ...[
                const SizedBox(height: 8),
                _InfoBanner(
                  icon: Icons.error_outline,
                  color: AppColors.error,
                  text: _submitError!,
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                icon: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send),
                label: Text(_submitting ? 'Submitting…' : 'Submit request'),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
      );
}

Color urgencyColor(Urgency u) {
  switch (u) {
    case Urgency.critical:
      return AppColors.primaryDarkRed;
    case Urgency.urgent:
      return AppColors.error;
    case Urgency.normal:
      return AppColors.warning;
    case Urgency.low:
      return AppColors.success;
  }
}

/// − [n] + stepper for 1–10 units.
class UnitsStepper extends StatelessWidget {
  const UnitsStepper({super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final min = AppConstants.minUnitsPerRequest;
    final max = AppConstants.maxUnitsPerRequest;
    return Row(
      children: [
        IconButton.outlined(
          tooltip: 'Fewer units',
          onPressed: value > min
              ? () => onChanged(RequestFormRules.clampUnits(value - 1))
              : null,
          icon: const Icon(Icons.remove),
        ),
        SizedBox(
          width: 72,
          child: Text(
            '$value',
            key: const ValueKey('units-value'),
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        IconButton.outlined(
          tooltip: 'More units',
          onPressed: value < max
              ? () => onChanged(RequestFormRules.clampUnits(value + 1))
              : null,
          icon: const Icon(Icons.add),
        ),
        const SizedBox(width: 12),
        Text(value == 1 ? 'unit (bag)' : 'units (bags)'),
      ],
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.error,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final hasError = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          color: AppColors.surfaceField,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
                color: hasError ? AppColors.error : Colors.grey.shade400),
          ),
          child: ListTile(
            leading: Icon(icon),
            title: Text(title),
            subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right),
            onTap: onTap,
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6),
            child: Text(error!,
                style: const TextStyle(color: AppColors.error, fontSize: 12)),
          ),
      ],
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
