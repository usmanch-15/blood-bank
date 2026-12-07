import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../models/notification_model.dart' show BloodDriveModel;
import '../../services/hospital_service.dart';
import '../maps/hospital_location_picker_screen.dart';
import 'widgets/admin_widgets.dart';

const _bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

/// Hospitals directory (manageHospital), user suggestions and blood drives
/// (manageBloodDrive). Contract: docs/DATA_CONTRACT.md "v5 — Appointments,
/// hospitals, blood drives". Nothing is seeded; admins add real hospitals.
class AdminHospitalsPage extends StatelessWidget {
  const AdminHospitalsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          AdminPageHeader(l.t('admin.section.hospitals')),
          TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: l.t('admin.hospitals.tab.hospitals')),
              Tab(text: l.t('admin.hospitals.tab.suggestions')),
              Tab(text: l.t('admin.hospitals.tab.drives')),
            ],
          ),
          const Expanded(
            child: TabBarView(
              children: [_HospitalsTab(), _SuggestionsTab(), _DrivesTab()],
            ),
          ),
        ],
      ),
    );
  }
}

Widget _addBar(String label, VoidCallback onPressed) => Align(
  alignment: AlignmentDirectional.centerEnd,
  child: Padding(
    padding: const EdgeInsets.all(8),
    child: FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.add),
      label: Text(label),
    ),
  ),
);

Future<bool> _confirmDelete(BuildContext context, String name) async {
  final l = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(l.t('admin.hospitals.deleteTitle', {'name': name})),
      content: Text(l.t('admin.hospitals.deleteBody')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(l.t('common.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(l.t('common.delete')),
        ),
      ],
    ),
  );
  return ok == true;
}

// ------------------------------------------------------------- hospitals
class _HospitalsTab extends StatefulWidget {
  const _HospitalsTab();
  @override
  State<_HospitalsTab> createState() => _HospitalsTabState();
}

class _HospitalsTabState extends State<_HospitalsTab> {
  final _svc = HospitalService();
  late Stream<List<HospitalModel>> _stream = _svc.streamAll();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      children: [
        _addBar(l.t('admin.hospitals.add'), () => editHospital(context, _svc)),
        Expanded(
          child: StreamBuilder<List<HospitalModel>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() => _stream = _svc.streamAll()),
                    child: Text(
                      l.t('admin.hospitals.loadFailed'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return Center(
                  child: Text(
                    l.t('admin.hospitals.empty'),
                    textAlign: TextAlign.center,
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                children: [
                  for (final h in list)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          h.verified
                              ? Icons.verified
                              : Icons.local_hospital_outlined,
                          color: h.verified ? AppColors.success : null,
                        ),
                        title: Text(
                          (h.nameUr ?? '').isEmpty
                              ? h.name
                              : '${h.name} · ${h.nameUr}',
                        ),
                        subtitle: Text(
                          [
                            h.city,
                            h.address,
                            h.phone ?? '',
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                        trailing: Wrap(
                          spacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            IconButton(
                              tooltip: l.t(
                                h.verified
                                    ? 'admin.hospitals.unverify'
                                    : 'admin.hospitals.verify',
                              ),
                              icon: Icon(
                                h.verified
                                    ? Icons.remove_moderator_outlined
                                    : Icons.verified_user_outlined,
                              ),
                              onPressed: () => runAdminAction(
                                context,
                                () => _svc.manageHospital(
                                  'set_verified',
                                  hospitalId: h.id,
                                  verified: !h.verified,
                                ),
                                success: l.t('admin.hospitals.saved'),
                              ),
                            ),
                            IconButton(
                              tooltip: l.t('common.edit'),
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () =>
                                  editHospital(context, _svc, existing: h),
                            ),
                            IconButton(
                              tooltip: l.t('common.delete'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (!await _confirmDelete(context, h.name) ||
                                    !context.mounted) {
                                  return;
                                }
                                await runAdminAction(
                                  context,
                                  () => _svc.manageHospital(
                                    'delete',
                                    hospitalId: h.id,
                                  ),
                                  success: l.t('admin.hospitals.deleted'),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Add / edit a hospital. [suggestion] pre-fills the form and marks it accepted.
Future<void> editHospital(
  BuildContext context,
  HospitalService svc, {
  HospitalModel? existing,
  HospitalSuggestion? suggestion,
}) async {
  final l = context.l10n;
  final h = await showDialog<HospitalModel>(
    context: context,
    builder: (_) => _HospitalDialog(existing: existing, suggestion: suggestion),
  );
  if (h == null || !context.mounted) return;
  await runAdminAction(
    context,
    () => svc.manageHospital(
      existing == null ? 'create' : 'update',
      hospitalId: existing?.id,
      hospital: h,
      suggestionId: suggestion?.id,
    ),
    success: l.t('admin.hospitals.saved'),
  );
}

class _HospitalDialog extends StatefulWidget {
  const _HospitalDialog({this.existing, this.suggestion});
  final HospitalModel? existing;
  final HospitalSuggestion? suggestion;
  @override
  State<_HospitalDialog> createState() => _HospitalDialogState();
}

class _HospitalDialogState extends State<_HospitalDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.existing?.name ?? widget.suggestion?.name ?? '',
  );
  late final _nameUr = TextEditingController(
    text: widget.existing?.nameUr ?? '',
  );
  late final _city = TextEditingController(
    text: widget.existing?.city ?? widget.suggestion?.city ?? '',
  );
  late final _address = TextEditingController(
    text: widget.existing?.address ?? widget.suggestion?.address ?? '',
  );
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late double? _lat = widget.existing?.lat ?? widget.suggestion?.lat;
  late double? _lng = widget.existing?.lng ?? widget.suggestion?.lng;
  late bool _verified = widget.existing?.verified ?? false;
  bool _missingPin = false;

  @override
  void dispose() {
    for (final c in [_name, _nameUr, _city, _address, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final lat = _lat, lng = _lng;
    final p = await Navigator.of(context).push<HospitalLocation>(
      MaterialPageRoute(
        builder: (_) => HospitalLocationPickerScreen(
          allowSuggest: false,
          initial: lat == null || lng == null
              ? null
              : HospitalLocation(
                  name: _name.text,
                  address: _address.text,
                  lat: lat,
                  lng: lng,
                ),
        ),
      ),
    );
    if (p == null || !mounted) return;
    setState(() {
      _lat = p.lat;
      _lng = p.lng;
      _missingPin = false;
      if (_name.text.trim().isEmpty) _name.text = p.name;
      if (_address.text.trim().isEmpty) _address.text = p.address;
    });
  }

  void _save() {
    final ok = _form.currentState?.validate() ?? false;
    setState(() => _missingPin = _lat == null || _lng == null);
    if (!ok || _missingPin) return;
    Navigator.pop(
      context,
      HospitalModel(
        id: widget.existing?.id ?? '',
        name: _name.text.trim(),
        nameUr: _nameUr.text.trim(),
        city: _city.text.trim(),
        address: _address.text.trim(),
        lat: _lat!,
        lng: _lng!,
        phone: _phone.text.trim(),
        verified: _verified,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    String? required(String? v, int min) =>
        (v ?? '').trim().length < min ? l.t('admin.hospitals.required') : null;
    return AlertDialog(
      title: Text(
        l.t(
          widget.existing == null
              ? 'admin.hospitals.add'
              : 'admin.hospitals.edit',
        ),
      ),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  maxLength: 120,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: l.t('admin.hospitals.name'),
                  ),
                  validator: (v) => required(v, 2),
                ),
                TextFormField(
                  controller: _nameUr,
                  maxLength: 120,
                  textDirection: TextDirection.rtl,
                  decoration: InputDecoration(
                    labelText: l.t('admin.hospitals.nameUr'),
                  ),
                ),
                TextFormField(
                  controller: _city,
                  maxLength: 60,
                  decoration: InputDecoration(
                    labelText: l.t('admin.hospitals.city'),
                  ),
                  validator: (v) => required(v, 2),
                ),
                TextFormField(
                  controller: _address,
                  maxLength: 300,
                  decoration: InputDecoration(labelText: l.t('maps.address')),
                ),
                TextFormField(
                  controller: _phone,
                  maxLength: 20,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
                  ],
                  decoration: InputDecoration(
                    labelText: l.t('admin.hospitals.phone'),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return null;
                    return RegExp(r'^\+?[0-9][0-9 -]{5,18}[0-9]$').hasMatch(s)
                        ? null
                        : l.t('admin.hospitals.phoneInvalid');
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.place_outlined,
                    color: _missingPin ? AppColors.error : null,
                  ),
                  title: Text(
                    _lat == null
                        ? l.t('admin.hospitals.pickLocation')
                        : '${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}',
                  ),
                  subtitle: _missingPin
                      ? Text(
                          l.t('admin.hospitals.pickLocation'),
                          style: const TextStyle(color: AppColors.error),
                        )
                      : null,
                  trailing: const Icon(Icons.map_outlined),
                  onTap: _pick,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _verified,
                  onChanged: (v) => setState(() => _verified = v),
                  title: Text(l.t('admin.hospitals.verified')),
                  subtitle: Text(l.t('admin.hospitals.verifiedHint')),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.t('common.cancel')),
        ),
        FilledButton(onPressed: _save, child: Text(l.t('common.save'))),
      ],
    );
  }
}

// ----------------------------------------------------------- suggestions
class _SuggestionsTab extends StatefulWidget {
  const _SuggestionsTab();
  @override
  State<_SuggestionsTab> createState() => _SuggestionsTabState();
}

class _SuggestionsTabState extends State<_SuggestionsTab> {
  final _svc = HospitalService();
  late Stream<List<HospitalSuggestion>> _stream = _svc
      .streamPendingSuggestions();

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final df = DateFormat('d MMM yyyy', l.localeName);
    return StreamBuilder<List<HospitalSuggestion>>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: TextButton(
              onPressed: () =>
                  setState(() => _stream = _svc.streamPendingSuggestions()),
              child: Text(
                l.t('admin.hospitals.loadFailed'),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return Center(
            child: Text(
              l.t('admin.hospitals.noSuggestions'),
              textAlign: TextAlign.center,
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          children: [
            for (final s in list)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.add_business_outlined),
                  title: Text(s.name),
                  subtitle: Text(
                    [
                      s.address,
                      '${s.lat.toStringAsFixed(4)}, ${s.lng.toStringAsFixed(4)}',
                      if (s.createdAt != null)
                        df.format(s.createdAt!.toLocal()),
                    ].where((x) => x.isNotEmpty).join('\n'),
                  ),
                  isThreeLine: true,
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: l.t('admin.hospitals.accept'),
                        icon: const Icon(Icons.check_circle_outline),
                        onPressed: () =>
                            editHospital(context, _svc, suggestion: s),
                      ),
                      IconButton(
                        tooltip: l.t('admin.hospitals.dismiss'),
                        icon: const Icon(Icons.close),
                        onPressed: () => runAdminAction(
                          context,
                          () => _svc.manageHospital(
                            'dismiss_suggestion',
                            suggestionId: s.id,
                          ),
                          success: l.t('admin.hospitals.dismissed'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- drives
class _DrivesTab extends StatefulWidget {
  const _DrivesTab();
  @override
  State<_DrivesTab> createState() => _DrivesTabState();
}

class _DrivesTabState extends State<_DrivesTab> {
  final _svc = HospitalService();
  late Stream<List<BloodDriveModel>> _stream = _svc.streamDrives();

  Future<void> _edit(BloodDriveModel? existing) async {
    final l = context.l10n;
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _DriveDialog(existing: existing),
    );
    if (payload == null || !mounted) return;
    await runAdminAction(
      context,
      () => _svc.manageBloodDrive(
        existing == null ? 'create' : 'update',
        driveId: existing?.id,
        drive: payload,
      ),
      success: l.t('admin.drives.saved'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final df = DateFormat('d MMM yyyy, h:mm a', l.localeName);
    return Column(
      children: [
        _addBar(l.t('admin.drives.add'), () => _edit(null)),
        Expanded(
          child: StreamBuilder<List<BloodDriveModel>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () =>
                        setState(() => _stream = _svc.streamDrives()),
                    child: Text(
                      l.t('admin.hospitals.loadFailed'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final list = snap.data!;
              if (list.isEmpty) {
                return Center(
                  child: Text(
                    l.t('admin.drives.empty'),
                    textAlign: TextAlign.center,
                  ),
                );
              }
              final now = DateTime.now();
              return ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                children: [
                  for (final d in list)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          Icons.event_note,
                          color: d.endDate.isBefore(now)
                              ? null
                              : AppColors.primaryRed,
                        ),
                        title: Text(d.title),
                        subtitle: Text(
                          '${d.location}\n${df.format(d.startDate.toLocal())} – '
                          '${df.format(d.endDate.toLocal())}'
                          '${d.endDate.isBefore(now) ? ' · ${l.t('admin.drives.ended')}' : ''}',
                        ),
                        isThreeLine: true,
                        trailing: Wrap(
                          spacing: 4,
                          children: [
                            IconButton(
                              tooltip: l.t('common.edit'),
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: d.endDate.isBefore(now)
                                  ? null
                                  : () => _edit(d),
                            ),
                            IconButton(
                              tooltip: l.t('common.delete'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                if (!await _confirmDelete(context, d.title) ||
                                    !context.mounted) {
                                  return;
                                }
                                await runAdminAction(
                                  context,
                                  () => _svc.manageBloodDrive(
                                    'delete',
                                    driveId: d.id,
                                  ),
                                  success: l.t('admin.drives.deleted'),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DriveDialog extends StatefulWidget {
  const _DriveDialog({this.existing});
  final BloodDriveModel? existing;
  @override
  State<_DriveDialog> createState() => _DriveDialogState();
}

class _DriveDialogState extends State<_DriveDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _desc = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final _org = TextEditingController(
    text: widget.existing?.organizerName ?? '',
  );
  late final _orgPhone = TextEditingController(
    text: widget.existing?.organizerPhone ?? '',
  );
  late final _location = TextEditingController(
    text: widget.existing?.location ?? '',
  );
  late final _target = TextEditingController(
    text: '${widget.existing?.targetDonations ?? 100}',
  );
  late final _current = TextEditingController(
    text: '${widget.existing?.currentDonations ?? 0}',
  );
  late double? _lat = widget.existing?.latitude;
  late double? _lng = widget.existing?.longitude;
  late DateTime? _start = widget.existing?.startDate.toLocal();
  late DateTime? _end = widget.existing?.endDate.toLocal();
  late final Set<String> _groups = {...?widget.existing?.bloodGroupsNeeded};
  String? _error;

  @override
  void dispose() {
    for (final c in [
      _title,
      _desc,
      _org,
      _orgPhone,
      _location,
      _target,
      _current,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPlace() async {
    final p = await Navigator.of(context).push<HospitalLocation>(
      MaterialPageRoute(
        builder: (_) => const HospitalLocationPickerScreen(allowSuggest: false),
      ),
    );
    if (p == null || !mounted) return;
    setState(() {
      _lat = p.lat;
      _lng = p.lng;
      _location.text = p.address.isEmpty ? p.name : '${p.name}, ${p.address}';
    });
  }

  Future<DateTime?> _pickDateTime(DateTime? initial) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial ?? DateTime(2000, 1, 1, 9)),
    );
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  void _save() {
    final l = context.l10n;
    final ok = _form.currentState?.validate() ?? false;
    String? err;
    if (_lat == null || _lng == null) {
      err = l.t('admin.hospitals.pickLocation');
    } else if (_start == null || _end == null) {
      err = l.t('admin.drives.datesRequired');
    } else if (!_end!.isAfter(_start!)) {
      err = l.t('admin.drives.endAfterStart');
    } else if (_groups.isEmpty) {
      err = l.t('admin.drives.groupsRequired');
    }
    setState(() => _error = err);
    if (!ok || err != null) return;
    Navigator.pop(
      context,
      bloodDrivePayload(
        title: _title.text,
        description: _desc.text,
        organizerName: _org.text,
        organizerPhone: _orgPhone.text,
        location: _location.text,
        latitude: _lat!,
        longitude: _lng!,
        start: _start!,
        end: _end!,
        bloodGroups: _bloodGroups.where(_groups.contains).toList(),
        target: int.parse(_target.text.trim()),
        current: int.parse(_current.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final df = DateFormat('d MMM yyyy, h:mm a', l.localeName);
    String? intField(String? v, int min) {
      final n = int.tryParse((v ?? '').trim());
      return n == null || n < min || n > 100000
          ? l.t('admin.drives.numberInvalid')
          : null;
    }

    return AlertDialog(
      title: Text(
        l.t(widget.existing == null ? 'admin.drives.add' : 'admin.drives.edit'),
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _title,
                  maxLength: 120,
                  decoration: InputDecoration(
                    labelText: l.t('admin.drives.title'),
                  ),
                  validator: (v) => (v ?? '').trim().length < 3
                      ? l.t('admin.hospitals.required')
                      : null,
                ),
                TextFormField(
                  controller: _desc,
                  maxLength: 1000,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: l.t('admin.drives.description'),
                  ),
                ),
                TextFormField(
                  controller: _org,
                  maxLength: 120,
                  decoration: InputDecoration(
                    labelText: l.t('admin.drives.organizer'),
                  ),
                ),
                TextFormField(
                  controller: _orgPhone,
                  maxLength: 20,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+ -]')),
                  ],
                  decoration: InputDecoration(
                    labelText: l.t('admin.hospitals.phone'),
                  ),
                  validator: (v) {
                    final s = (v ?? '').trim();
                    if (s.isEmpty) return null;
                    return RegExp(r'^\+?[0-9][0-9 -]{5,18}[0-9]$').hasMatch(s)
                        ? null
                        : l.t('admin.hospitals.phoneInvalid');
                  },
                ),
                TextFormField(
                  controller: _location,
                  maxLength: 300,
                  decoration: InputDecoration(
                    labelText: l.t('admin.drives.location'),
                    suffixIcon: IconButton(
                      tooltip: l.t('admin.hospitals.pickLocation'),
                      icon: const Icon(Icons.map_outlined),
                      onPressed: _pickPlace,
                    ),
                  ),
                  validator: (v) => (v ?? '').trim().length < 2
                      ? l.t('admin.hospitals.required')
                      : null,
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.play_circle_outline),
                  title: Text(
                    _start == null
                        ? l.t('admin.drives.start')
                        : df.format(_start!),
                  ),
                  subtitle: Text(l.t('admin.drives.start')),
                  onTap: () async {
                    final d = await _pickDateTime(_start);
                    if (d != null) setState(() => _start = d);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.stop_circle_outlined),
                  title: Text(
                    _end == null ? l.t('admin.drives.end') : df.format(_end!),
                  ),
                  subtitle: Text(l.t('admin.drives.end')),
                  onTap: () async {
                    final d = await _pickDateTime(_end ?? _start);
                    if (d != null) setState(() => _end = d);
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  l.t('admin.drives.groups'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final g in _bloodGroups)
                      FilterChip(
                        label: Text(g),
                        selected: _groups.contains(g),
                        onSelected: (v) => setState(
                          () => v ? _groups.add(g) : _groups.remove(g),
                        ),
                      ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _target,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: l.t('admin.drives.target'),
                        ),
                        validator: (v) => intField(v, 1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _current,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: InputDecoration(
                          labelText: l.t('admin.drives.current'),
                        ),
                        validator: (v) => intField(v, 0),
                      ),
                    ),
                  ],
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.t('common.cancel')),
        ),
        FilledButton(onPressed: _save, child: Text(l.t('common.save'))),
      ],
    );
  }
}
