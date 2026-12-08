import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../maps/hospital_location_screen.dart';
import '../../services/appointment_service.dart';
import '../../utils/feedback.dart';

class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _ageController = TextEditingController();
  final _weightController = TextEditingController();
  final _service = AppointmentService();
  final _uid = FirebaseAuth.instance.currentUser!.uid;
  late final Stream<List<AppointmentModel>> _appointments;
  LocationSelection? _location;
  DateTime? _scheduledAt;
  DateTime? _lastDonation;
  String? _profileError;
  bool _loadingProfile = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _appointments = _service.streamMine(_uid);
    _loadLastDonation();
  }

  Future<void> _loadLastDonation() async {
    try {
      final snapshot =
          await FirebaseFirestore.instance.collection('users').doc(_uid).get();
      if (!snapshot.exists) throw StateError('Donor profile was not found.');
      final lastDonation = snapshot.data()?['lastDonationDate'];
      _lastDonation = lastDonation is Timestamp ? lastDonation.toDate() : null;
    } catch (error) {
      _profileError = error.toString();
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  Future<void> _chooseLocation() async {
    final selected = await Navigator.push<LocationSelection>(
      context,
      MaterialPageRoute(
        builder: (_) => HospitalLocationScreen(initial: _location?.point),
      ),
    );
    if (selected != null && mounted) setState(() => _location = selected);
  }

  Future<void> _chooseDateTime() async {
    final now = DateTime.now();
    final earliest = earliestBookable(_lastDonation, now: now);
    final latest = latestBookable(now: now);
    if (earliest.isAfter(latest)) {
      AppFeedback.error(
        context,
        StateError('Appointments cannot be booked within the current window.'),
      );
      return;
    }
    final firstDate = DateTime(earliest.year, earliest.month, earliest.day);
    final lastDate = DateTime(latest.year, latest.month, latest.day);
    final current = _scheduledAt;
    final initialDate =
        current != null &&
                !current.isBefore(firstDate) &&
                !current.isAfter(lastDate)
            ? current
            : firstDate;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (pickedDate == null || !mounted) return;
    final initialTime =
        current != null &&
                current.year == pickedDate.year &&
                current.month == pickedDate.month &&
                current.day == pickedDate.day
            ? TimeOfDay.fromDateTime(current)
            : TimeOfDay.fromDateTime(earliest);
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _book() async {
    if (!_formKey.currentState!.validate()) return;
    if (_location == null) {
      AppFeedback.error(context, StateError('Choose a hospital or location.'));
      return;
    }
    final timeError = validateScheduledAt(_scheduledAt, _lastDonation);
    if (timeError != null) {
      AppFeedback.error(context, StateError(timeError));
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.create(
        hospitalId:
            _location!.hospitalId.isEmpty ? null : _location!.hospitalId,
        hospitalName:
            _location!.hospitalName.isEmpty
                ? _location!.address
                : _location!.hospitalName,
        lat: _location!.point.latitude,
        lng: _location!.point.longitude,
        scheduledAt: _scheduledAt!,
        age: int.parse(_ageController.text.trim()),
        weightKg: double.parse(
          _weightController.text.trim().replaceAll(',', '.'),
        ),
      );
      if (!mounted) return;
      setState(() {
        _location = null;
        _scheduledAt = null;
        _ageController.clear();
        _weightController.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Donation appointment booked.')),
      );
    } catch (error) {
      if (mounted) AppFeedback.error(context, error);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _cancel(AppointmentModel appointment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Cancel appointment?'),
            content: const Text(
              'This scheduled donation appointment will be cancelled.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Cancel appointment'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.cancel(appointment.id);
    } catch (error) {
      if (mounted) AppFeedback.error(context, error);
    }
  }

  @override
  void dispose() {
    _ageController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Donation appointments')),
    body:
        _loadingProfile
            ? const Center(child: CircularProgressIndicator())
            : _profileError != null
            ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load your donor profile: $_profileError',
                  textAlign: TextAlign.center,
                ),
              ),
            )
            : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Schedule a donation',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Your age and weight are a self-check only. Hospital staff make the final eligibility decision.',
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _chooseLocation,
                            icon: const Icon(Icons.location_on_outlined),
                            label: Text(
                              _location?.hospitalName.isNotEmpty == true
                                  ? _location!.hospitalName
                                  : _location?.address ??
                                      'Choose hospital and location',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _chooseDateTime,
                            icon: const Icon(Icons.calendar_month_outlined),
                            label: Text(
                              _scheduledAt == null
                                  ? 'Choose date and time'
                                  : MaterialLocalizations.of(
                                    context,
                                  ).formatFullDate(_scheduledAt!),
                            ),
                          ),
                          if (_scheduledAt != null)
                            Text(
                              MaterialLocalizations.of(context).formatTimeOfDay(
                                TimeOfDay.fromDateTime(_scheduledAt!),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _ageController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Age in years',
                              border: OutlineInputBorder(),
                            ),
                            validator: validateAge,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _weightController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Weight in kg',
                              border: OutlineInputBorder(),
                            ),
                            validator: validateWeight,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _saving ? null : _book,
                            icon:
                                _saving
                                    ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                    : const Icon(
                                      Icons.event_available_outlined,
                                    ),
                            label: Text(
                              _saving ? 'Booking...' : 'Book appointment',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Your appointments',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                StreamBuilder<List<AppointmentModel>>(
                  stream: _appointments,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'Could not load appointments: ${snapshot.error}',
                        ),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final appointments = upcomingAppointments(snapshot.data!);
                    if (appointments.isEmpty) {
                      return const ListTile(
                        leading: Icon(Icons.event_busy_outlined),
                        title: Text('No upcoming appointments.'),
                      );
                    }
                    return Column(
                      children:
                          appointments
                              .map(
                                (appointment) => Card(
                                  child: ListTile(
                                    leading: const Icon(
                                      Icons.bloodtype_outlined,
                                    ),
                                    title: Text(appointment.hospitalName),
                                    subtitle: Text(
                                      '${MaterialLocalizations.of(context).formatFullDate(appointment.scheduledAt)} · '
                                      '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(appointment.scheduledAt))}',
                                    ),
                                    trailing: IconButton(
                                      tooltip: 'Cancel appointment',
                                      onPressed: () => _cancel(appointment),
                                      icon: const Icon(Icons.cancel_outlined),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                    );
                  },
                ),
              ],
            ),
  );
}
