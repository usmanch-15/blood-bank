import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../services/appointment_service.dart';
import '../maps/hospital_location_picker_screen.dart';
import 'eligibility_status_screen.dart';
import 'widgets/donor_widgets.dart';

/// Book a donation appointment (spec 6.2 "Schedule Donation"): hospital,
/// date and time (after the next eligible day, within 60 days, not in the
/// past), optional linked request, and a self-declared age / weight check.
/// The server (createAppointment) re-validates everything and sends
/// reminders 24 h and 2 h before.
class ScheduleDonationScreen extends StatefulWidget {
  const ScheduleDonationScreen({
    super.key,
    required this.lastDonationDate,
    this.requestId,
    this.initialHospital,
  });

  final DateTime? lastDonationDate;
  final String? requestId;
  final HospitalLocation? initialHospital;

  @override
  State<ScheduleDonationScreen> createState() => _ScheduleDonationScreenState();
}

class _ScheduleDonationScreenState extends State<ScheduleDonationScreen> {
  final _form = GlobalKey<FormState>();
  final _ageCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _service = AppointmentService();

  late HospitalLocation? _hospital = widget.initialHospital;
  DateTime? _date;
  TimeOfDay? _time;
  bool _confirmed = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ageCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  DateTime? get _scheduledAt {
    final d = _date;
    final t = _time;
    if (d == null || t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _pickHospital() async {
    final picked = await Navigator.of(context).push<HospitalLocation>(
      MaterialPageRoute(
        builder: (_) => HospitalLocationPickerScreen(initial: _hospital),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _hospital = picked;
        _error = null;
      });
    }
  }

  Future<void> _pickDate() async {
    final earliest = earliestBookable(widget.lastDonationDate).toLocal();
    final latest = latestBookable().toLocal();
    final first = DateTime(earliest.year, earliest.month, earliest.day);
    final last = DateTime(latest.year, latest.month, latest.day);
    if (first.isAfter(last)) return;
    var initial = _date ?? first;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
    if (d != null && mounted) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 10, minute: 0),
    );
    if (t != null && mounted) setState(() => _time = t);
  }

  Future<void> _submit() async {
    final l = context.l10n;
    setState(() => _error = null);
    final formOk = _form.currentState?.validate() ?? false;
    final hospital = _hospital;
    String? err;
    if (hospital == null) {
      err = 'schedule.err.hospitalRequired';
    } else {
      err = validateScheduledAt(_scheduledAt, widget.lastDonationDate);
    }
    if (err == null && !_confirmed) err = 'schedule.confirmRequired';
    if (err != null || !formOk) {
      setState(() => _error = err == null ? null : l.t(err));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await _service.create(
        hospitalId: hospital!.hospitalId,
        hospitalName: hospital.name,
        lat: hospital.lat,
        lng: hospital.lng,
        scheduledAt: _scheduledAt!,
        requestId: widget.requestId,
        age: int.parse(_ageCtrl.text.trim()),
        weightKg: double.parse(_weightCtrl.text.trim().replaceAll(',', '.')),
      );
      messenger.showSnackBar(SnackBar(content: Text(l.t('schedule.booked'))));
      nav.pop(true);
    } on ServerActionException catch (e) {
      if (mounted) setState(() => _error = l.m(e.message));
    } catch (_) {
      if (mounted) setState(() => _error = l.t('common.error'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final df = DateFormat('EEE, d MMM yyyy', l.localeName);
    final earliest = earliestBookable(widget.lastDonationDate);
    final canBook = !earliest.isAfter(latestBookable());
    final muted = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final hospital = _hospital;

    return Scaffold(
      appBar: AppBar(title: Text(l.t('schedule.title'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!canBook)
              _Notice(
                icon: Icons.hourglass_top,
                color: AppColors.warning,
                text: l.t('schedule.notYet', {
                  'date': df.format(earliest.toLocal()),
                }),
              )
            else
              Text(
                l.t('schedule.earliest', {
                  'date': df.format(earliest.toLocal()),
                }),
                style: muted,
              ),
            if (widget.requestId != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(Icons.link, size: 18),
                  const SizedBox(width: 6),
                  Text(l.t('schedule.linkedRequest')),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.local_hospital_outlined),
                    title: Text(
                      hospital?.name ?? l.t('schedule.chooseHospital'),
                    ),
                    subtitle: Text(
                      hospital == null
                          ? l.t('schedule.hospital')
                          : (hospital.address.isEmpty
                                ? l.t('schedule.hospital')
                                : hospital.address),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: canBook ? _pickHospital : null,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.calendar_today),
                    title: Text(
                      _date == null
                          ? l.t('schedule.pickDate')
                          : df.format(_date!),
                    ),
                    subtitle: Text(l.t('schedule.date')),
                    onTap: canBook ? _pickDate : null,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.access_time),
                    title: Text(
                      _time == null
                          ? l.t('schedule.pickTime')
                          : _time!.format(context),
                    ),
                    subtitle: Text(l.t('schedule.time')),
                    onTap: canBook ? _pickTime : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l.t('schedule.selfCheck'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(l.t('schedule.selfCheck.hint'), style: muted),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _ageCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(labelText: l.t('schedule.age')),
                    validator: (v) {
                      final k = validateAge(v);
                      return k == null ? null : l.t(k);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _weightCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: l.t('schedule.weight'),
                    ),
                    validator: (v) {
                      final k = validateWeight(v);
                      return k == null ? null : l.t(k);
                    },
                  ),
                ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _confirmed,
              onChanged: (v) => setState(() => _confirmed = v ?? false),
              title: Text(l.t('schedule.confirm')),
            ),
            _Notice(
              icon: Icons.medical_information,
              color: AppColors.info,
              text: l.t('schedule.disclaimer'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: !canBook || _saving ? null : _submit,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.event_available),
              label: Text(l.t('schedule.submit')),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Icon(icon, color: color)),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

String _when(BuildContext context, DateTime at) {
  final l = context.l10n;
  final local = at.toLocal();
  return l.t('appointments.when', {
    'date': DateFormat('EEE, d MMM', l.localeName).format(local),
    'time': TimeOfDay.fromDateTime(local).format(context),
  });
}

Future<void> _confirmCancel(BuildContext context, AppointmentModel a) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(l.t('appointments.cancelTitle')),
      content: Text(l.t('appointments.cancelBody')),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(l.t('appointments.keep')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(l.t('appointments.cancel')),
        ),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await AppointmentService().cancel(a.id);
    messenger.showSnackBar(
      SnackBar(content: Text(l.t('appointments.cancelled'))),
    );
  } on ServerActionException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l.t('common.error'))));
  }
}

/// Upcoming appointments + "Schedule donation" button (eligibility screen).
class AppointmentsSection extends StatefulWidget {
  const AppointmentsSection({
    super.key,
    required this.uid,
    required this.lastDonationDate,
  });
  final String uid;
  final DateTime? lastDonationDate;

  @override
  State<AppointmentsSection> createState() => _AppointmentsSectionState();
}

class _AppointmentsSectionState extends State<AppointmentsSection> {
  late Stream<List<AppointmentModel>> _stream = AppointmentService().streamMine(
    widget.uid,
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return StreamBuilder<List<AppointmentModel>>(
      stream: _stream,
      builder: (context, snap) {
        final upcoming = upcomingAppointments(snap.data ?? const []);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.t('appointments.title'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            if (snap.hasError)
              ErrorState(
                message: l.m(friendlyError(snap.error)),
                onRetry: () => setState(
                  () => _stream = AppointmentService().streamMine(widget.uid),
                ),
              )
            else if (!snap.hasData)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (upcoming.isEmpty)
              Text(
                l.t('appointments.noneBody'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (final a in upcoming)
                Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.event,
                      color: AppColors.primaryRed,
                    ),
                    title: Text(a.hospitalName),
                    subtitle: Text(_when(context, a.scheduledAt)),
                    trailing: IconButton(
                      tooltip: l.t('appointments.cancel'),
                      icon: const Icon(Icons.event_busy),
                      onPressed: () => _confirmCancel(context, a),
                    ),
                  ),
                ),
            const SizedBox(height: 8),
            if (snap.hasData && upcoming.isEmpty)
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) => ScheduleDonationScreen(
                      lastDonationDate: widget.lastDonationDate,
                    ),
                  ),
                ),
                icon: const Icon(Icons.event_available),
                label: Text(l.t('schedule.action')),
              ),
          ],
        );
      },
    );
  }
}

/// Dashboard card for the next upcoming appointment; hidden when none.
class UpcomingAppointmentCard extends StatefulWidget {
  const UpcomingAppointmentCard({super.key, required this.uid});
  final String uid;

  @override
  State<UpcomingAppointmentCard> createState() =>
      _UpcomingAppointmentCardState();
}

class _UpcomingAppointmentCardState extends State<UpcomingAppointmentCard> {
  late final Stream<List<AppointmentModel>> _stream = AppointmentService()
      .streamMine(widget.uid, limit: 5);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return StreamBuilder<List<AppointmentModel>>(
      stream: _stream,
      builder: (context, snap) {
        final upcoming = upcomingAppointments(snap.data ?? const []);
        if (upcoming.isEmpty) return const SizedBox.shrink();
        final a = upcoming.first;
        return Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 12),
          child: Card(
            child: ListTile(
              leading: const Icon(Icons.event, color: AppColors.primaryRed),
              title: Text(l.t('appointments.next')),
              subtitle: Text(
                '${a.hospitalName}\n${_when(context, a.scheduledAt)}',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EligibilityStatusScreen(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
