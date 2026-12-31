import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../models/hospital_model.dart';
import '../../../models/notification_model.dart' show BloodDriveModel;
import '../../../services/hospital_service.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminWebHospitals extends StatefulWidget {
  const AdminWebHospitals({super.key});

  @override
  State<AdminWebHospitals> createState() => _AdminWebHospitalsState();
}

class _AdminWebHospitalsState extends State<AdminWebHospitals>
    with SingleTickerProviderStateMixin {
  final _service = HospitalService();
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _editHospital({
    String? id,
    Map<String, dynamic>? initial,
    String? suggestionId,
  }) async {
    final form = _HospitalForm(initial: initial);
    final data = await showDialog<Map<String, dynamic>>(
      context: context,
      builder:
          (context) => _FormDialog(
            title: id == null ? 'Add hospital' : 'Edit hospital',
            form: form,
          ),
    );
    if (data == null || !mounted) return;
    try {
      await _service.manageHospital(
        id == null ? 'create' : 'update',
        hospitalId: id,
        hospital: data,
        suggestionId: suggestionId,
      );
      if (mounted) _message('Hospital saved.');
    } catch (error) {
      if (mounted) _message(AppFeedback.message(error), error: true);
    }
  }

  Future<void> _setVerified(String id, bool verified) async {
    try {
      await _service.manageHospital(
        'set_verified',
        hospitalId: id,
        verified: verified,
      );
    } catch (error) {
      if (mounted) {
        _message(AppFeedback.message(error), error: true);
      }
    }
  }

  Future<void> _deleteHospital(String id) async {
    if (!await _confirm('Delete this hospital?') || !mounted) return;
    try {
      await _service.manageHospital('delete', hospitalId: id);
    } catch (error) {
      if (mounted) _message(AppFeedback.message(error), error: true);
    }
  }

  Future<bool> _confirm(String message) async =>
      await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              content: Text(message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Confirm'),
                ),
              ],
            ),
      ) ??
      false;

  Future<void> _reviewSuggestion(
    HospitalSuggestion suggestion, {
    required bool accept,
  }) async {
    if (accept) {
      final values = await showDialog<Map<String, dynamic>>(
        context: context,
        builder:
            (context) => _FormDialog(
              title: 'Add suggested hospital',
              form: _HospitalForm(
                initial: {
                  'name': suggestion.name,
                  'address': suggestion.address,
                  'city': suggestion.city,
                  'lat': suggestion.latitude,
                  'lng': suggestion.longitude,
                },
              ),
            ),
      );
      if (values == null || !mounted) return;
      try {
        await _service.manageHospital(
          'create',
          hospital: values,
          suggestionId: suggestion.id,
        );
      } catch (error) {
        if (mounted) {
          _message(AppFeedback.message(error), error: true);
        }
      }
      return;
    }
    if (!await _confirm('Dismiss this hospital suggestion?') || !mounted) {
      return;
    }
    try {
      await _service.manageHospital(
        'dismiss_suggestion',
        suggestionId: suggestion.id,
      );
    } catch (error) {
      if (mounted) {
        _message(AppFeedback.message(error), error: true);
      }
    }
  }

  Future<void> _createDrive() async {
    final form = _DriveForm();
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _FormDialog(title: 'Add blood drive', form: form),
    );
    if (values == null || !mounted) return;
    try {
      await _service.manageBloodDrive('create', drive: values);
      if (mounted) _message('Blood drive created.');
    } catch (error) {
      if (mounted) {
        _message(AppFeedback.message(error), error: true);
      }
    }
  }

  Future<void> _deleteDrive(String id) async {
    if (!await _confirm('Delete this blood drive?') || !mounted) return;
    try {
      await _service.manageBloodDrive('delete', driveId: id);
    } catch (error) {
      if (mounted) {
        _message(AppFeedback.message(error), error: true);
      }
    }
  }

  void _message(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Hospitals & blood drives'),
      actions: [
        IconButton(
          tooltip: 'Add hospital',
          onPressed: () => _editHospital(),
          icon: const Icon(Icons.add_business_outlined),
        ),
        IconButton(
          tooltip: 'Add blood drive',
          onPressed: _createDrive,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
      bottom: TabBar(
        controller: _tabs,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: const [
          Tab(text: 'Hospitals'),
          Tab(text: 'Suggestions'),
          Tab(text: 'Blood drives'),
        ],
      ),
    ),
    body: TabBarView(
      controller: _tabs,
      children: [
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream:
              FirebaseFirestore.instance
                  .collection('hospitals')
                  .orderBy('name')
                  .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return _LoadError(error: snapshot.error!);
            if (!snapshot.hasData) return const _Loading();
            if (snapshot.data!.docs.isEmpty) {
              return const _Empty(label: 'No hospitals yet.');
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children:
                  snapshot.data!.docs.map((document) {
                    final data = document.data();
                    final hospital = HospitalModel.fromDocument(document);
                    if (hospital == null) {
                      return ListTile(
                        title: Text(
                          data['name']?.toString() ?? 'Invalid hospital',
                        ),
                        subtitle: const Text(
                          'This record is missing valid coordinates.',
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AdminPanelCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          title: Text(
                            hospital.name,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            '${hospital.address}\n${data['city'] ?? ''}',
                          ),
                          isThreeLine: true,
                          leading: Icon(
                            data['verified'] == true
                                ? Icons.verified_outlined
                                : Icons.local_hospital_outlined,
                            color:
                                data['verified'] == true
                                    ? Theme.of(context).colorScheme.primary
                                    : null,
                          ),
                          trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip:
                                  data['verified'] == true
                                      ? 'Remove verification'
                                      : 'Verify hospital',
                              onPressed:
                                  () => _setVerified(
                                    document.id,
                                    data['verified'] != true,
                                  ),
                              icon: Icon(
                                data['verified'] == true
                                    ? Icons.verified
                                    : Icons.verified_outlined,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Edit hospital',
                              onPressed:
                                  () => _editHospital(
                                    id: document.id,
                                    initial: data,
                                  ),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: 'Delete hospital',
                              onPressed: () => _deleteHospital(document.id),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                  }).toList(),
            );
          },
        ),
        StreamBuilder<List<HospitalSuggestion>>(
          stream: _service.streamSuggestions(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return _LoadError(error: snapshot.error!);
            if (!snapshot.hasData) return const _Loading();
            final pending =
                snapshot.data!
                    .where((suggestion) => suggestion.status == 'pending')
                    .toList();
            if (pending.isEmpty) {
              return const _Empty(label: 'No pending suggestions.');
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children:
                  pending
                      .map(
                        (suggestion) => Card(
                          child: ListTile(
                            title: Text(suggestion.name),
                            subtitle: Text(
                              '${suggestion.address}\n${suggestion.city} · '
                              '${suggestion.latitude.toStringAsFixed(4)}, '
                              '${suggestion.longitude.toStringAsFixed(4)}',
                            ),
                            isThreeLine: true,
                            trailing: Wrap(
                              children: [
                                IconButton(
                                  tooltip: 'Accept',
                                  onPressed:
                                      () => _reviewSuggestion(
                                        suggestion,
                                        accept: true,
                                      ),
                                  icon: const Icon(Icons.check_circle_outline),
                                ),
                                IconButton(
                                  tooltip: 'Dismiss',
                                  onPressed:
                                      () => _reviewSuggestion(
                                        suggestion,
                                        accept: false,
                                      ),
                                  icon: const Icon(Icons.cancel_outlined),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
            );
          },
        ),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream:
              FirebaseFirestore.instance
                  .collection('blood_drives')
                  .orderBy('startDate')
                  .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) return _LoadError(error: snapshot.error!);
            if (!snapshot.hasData) return const _Loading();
            if (snapshot.data!.docs.isEmpty) {
              return const _Empty(label: 'No blood drives yet.');
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children:
                  snapshot.data!.docs.map((document) {
                    final drive = BloodDriveModel.fromFirestore(
                      document.data(),
                      document.id,
                    );
                    return Card(
                      child: ListTile(
                        title: Text(drive.title),
                        subtitle: Text(
                          '${drive.location}\n${MaterialLocalizations.of(context).formatFullDate(drive.startDate)}',
                        ),
                        isThreeLine: true,
                        trailing: IconButton(
                          tooltip: 'Delete blood drive',
                          onPressed: () => _deleteDrive(document.id),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ),
                    );
                  }).toList(),
            );
          },
        ),
      ],
    ),
  );
}

class _FormDialog extends StatelessWidget {
  const _FormDialog({required this.title, required this.form});

  final String title;
  final _AdminForm form;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: SizedBox(width: 520, child: SingleChildScrollView(child: form)),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (form.formKey.currentState!.validate()) {
            Navigator.pop(context, form.values());
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}

abstract class _AdminForm extends StatefulWidget {
  _AdminForm();

  final formKey = GlobalKey<_AdminFormState>();

  Map<String, dynamic> values() => formKey.currentState!.values();
}

class _HospitalForm extends _AdminForm {
  _HospitalForm({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_HospitalForm> createState() => _HospitalFormState();
}

abstract class _AdminFormState<T extends _AdminForm> extends State<T> {
  final validationKey = GlobalKey<FormState>();
  Map<String, dynamic> values();
  bool validate() => validationKey.currentState!.validate();
}

class _HospitalFormState extends _AdminFormState<_HospitalForm> {
  late final name = TextEditingController(
    text: '${widget.initial?['name'] ?? ''}',
  );
  late final nameUr = TextEditingController(
    text: '${widget.initial?['nameUr'] ?? ''}',
  );
  late final city = TextEditingController(
    text: '${widget.initial?['city'] ?? ''}',
  );
  late final address = TextEditingController(
    text: '${widget.initial?['address'] ?? ''}',
  );
  late final lat = TextEditingController(
    text: '${widget.initial?['lat'] ?? widget.initial?['latitude'] ?? ''}',
  );
  late final lng = TextEditingController(
    text: '${widget.initial?['lng'] ?? widget.initial?['longitude'] ?? ''}',
  );
  late final phone = TextEditingController(
    text: '${widget.initial?['phone'] ?? ''}',
  );

  @override
  void dispose() {
    for (final controller in [name, nameUr, city, address, lat, lng, phone]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Map<String, dynamic> values() => {
    'name': name.text,
    'nameUr': nameUr.text,
    'city': city.text,
    'address': address.text,
    'lat': double.parse(lat.text),
    'lng': double.parse(lng.text),
    'phone': phone.text,
    'verified': widget.initial?['verified'] == true,
  };

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator:
          validator ??
          (value) => value == null || value.trim().isEmpty ? 'Required' : null,
    ),
  );

  @override
  Widget build(BuildContext context) => Form(
    key: validationKey,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _field(name, 'Hospital name'),
        _field(nameUr, 'Urdu name', validator: (_) => null),
        _field(city, 'City'),
        _field(address, 'Address', validator: (_) => null),
        _field(
          lat,
          'Latitude',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator:
              (value) =>
                  double.tryParse(value ?? '') == null
                      ? 'Enter a valid latitude'
                      : null,
        ),
        _field(
          lng,
          'Longitude',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator:
              (value) =>
                  double.tryParse(value ?? '') == null
                      ? 'Enter a valid longitude'
                      : null,
        ),
        _field(
          phone,
          'Phone',
          keyboardType: TextInputType.phone,
          validator: (_) => null,
        ),
      ],
    ),
  );
}

class _DriveForm extends _AdminForm {
  _DriveForm();

  @override
  State<_DriveForm> createState() => _DriveFormState();
}

class _DriveFormState extends _AdminFormState<_DriveForm> {
  final title = TextEditingController();
  final description = TextEditingController();
  final location = TextEditingController();
  final latitude = TextEditingController();
  final longitude = TextEditingController();
  DateTime? startDate;
  DateTime? endDate;
  final groups = <String>{};

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    location.dispose();
    latitude.dispose();
    longitude.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool start}) async {
    final current = DateTime.now();
    final initial = startDate ?? current.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: current,
      lastDate: current.add(const Duration(days: 366)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        start ? startDate ?? DateTime.now() : endDate ?? DateTime.now(),
      ),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    setState(() {
      if (start) {
        startDate = picked;
        endDate ??= picked.add(const Duration(hours: 2));
      } else {
        endDate = picked;
      }
    });
  }

  @override
  Map<String, dynamic> values() {
    if (startDate == null || endDate == null) {
      throw StateError('Choose both a start and end date.');
    }
    return {
      'title': title.text,
      'description': description.text,
      'location': location.text,
      'latitude': double.parse(latitude.text),
      'longitude': double.parse(longitude.text),
      'startDate': startDate!.toUtc().toIso8601String(),
      'endDate': endDate!.toUtc().toIso8601String(),
      'bloodGroupsNeeded': groups.toList(),
    };
  }

  @override
  bool validate() {
    if (!super.validate()) return false;
    if (startDate == null || endDate == null || !endDate!.isAfter(startDate!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose a valid start and end date/time.'),
        ),
      );
      return false;
    }
    return true;
  }

  Widget _textField(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool required = true,
    String? Function(String?)? validator,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: label == 'Description' ? 3 : 1,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      validator:
          validator ??
          (value) =>
              !required || (value?.trim().isNotEmpty ?? false)
                  ? null
                  : 'Required',
    ),
  );

  @override
  Widget build(BuildContext context) => Form(
    key: validationKey,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _textField(title, 'Title'),
        _textField(description, 'Description', required: false),
        _textField(location, 'Location'),
        _textField(
          latitude,
          'Latitude',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator:
              (value) =>
                  double.tryParse(value ?? '') == null
                      ? 'Enter a valid latitude'
                      : null,
        ),
        _textField(
          longitude,
          'Longitude',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator:
              (value) =>
                  double.tryParse(value ?? '') == null
                      ? 'Enter a valid longitude'
                      : null,
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                startDate == null ? 'Start date' : '${startDate!.toLocal()}',
              ),
            ),
            TextButton(
              onPressed: () => _pickDate(start: true),
              child: const Text('Pick start'),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                endDate == null ? 'End date' : '${endDate!.toLocal()}',
              ),
            ),
            TextButton(
              onPressed: () => _pickDate(start: false),
              child: const Text('Pick end'),
            ),
          ],
        ),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text('Blood groups needed'),
        ),
        Wrap(
          children:
              ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
                  .map(
                    (group) => FilterChip(
                      label: Text(group),
                      selected: groups.contains(group),
                      onSelected:
                          (selected) => setState(() {
                            if (selected) {
                              groups.add(group);
                            } else {
                              groups.remove(group);
                            }
                          }),
                    ),
                  )
                  .toList(),
        ),
      ],
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: PremiumLoading(rows: 4),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => PremiumEmptyState(
    icon: Icons.local_hospital_outlined,
    title: label,
  );
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error});
  final Object error;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Center(
      child: Text(
        AppFeedback.message(error),
        textAlign: TextAlign.center,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );
}
