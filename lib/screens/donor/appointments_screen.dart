import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../maps/hospital_location_screen.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../services/appointment_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';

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
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          dashboardText(context, 'Donation appointments', 'عطیہ کے اوقات'),
        ),
      ),
      body: AmbientBackdrop(
        child:
            _loadingProfile
                ? Padding(
                  padding: dashboardInsets(context),
                  child: const PremiumLoading(rows: 3),
                )
                : _profileError != null
                ? PremiumErrorState(
                  onRetry: () {
                    setState(() {
                      _loadingProfile = true;
                      _profileError = null;
                    });
                    _loadLastDonation();
                  },
                  message: dashboardText(
                    context,
                    'Could not load your donor profile.',
                    'آپ کی پروفائل لوڈ نہیں ہو سکی۔',
                  ),
                )
                : GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: dashboardInsets(
                      context,
                      bottom:
                          AppSpacing.xxxl +
                          MediaQuery.viewInsetsOf(context).bottom,
                    ),
                    children: [
                      DashboardPanel(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                dashboardText(
                                  context,
                                  'Schedule a donation',
                                  'عطیہ کا وقت طے کریں',
                                ),
                                style: AppTypography.title(context),
                              ),
                          const SizedBox(height: 6),
                          Text(
                            dashboardText(
                              context,
                              'Your age and weight are a self-check only. Hospital staff make the final eligibility decision.',
                              'عمر اور وزن صرف ابتدائی جانچ ہے۔ حتمی فیصلہ ہسپتال کا عملہ کرتا ہے۔',
                            ),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.onSurfaceVariant),
                          ),
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: _chooseLocation,
                            icon: const Icon(Icons.location_on_outlined),
                            label: Text(
                              _location?.hospitalName.isNotEmpty == true
                                  ? _location!.hospitalName
                                  : _location?.address ??
                                      dashboardText(
                                        context,
                                        'Choose hospital and location',
                                        'ہسپتال اور مقام منتخب کریں',
                                      ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _chooseDateTime,
                            icon: const Icon(Icons.calendar_month_outlined),
                            label: Text(
                              _scheduledAt == null
                                  ? dashboardText(
                                    context,
                                    'Choose date and time',
                                    'تاریخ اور وقت منتخب کریں',
                                  )
                                  : MaterialLocalizations.of(
                                    context,
                                  ).formatFullDate(_scheduledAt!),
                            ),
                          ),
                          if (_scheduledAt != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                MaterialLocalizations.of(
                                  context,
                                ).formatTimeOfDay(
                                  TimeOfDay.fromDateTime(_scheduledAt!),
                                ),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: c.primary),
                              ),
                            ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _ageController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: dashboardText(
                                context,
                                'Age in years',
                                'عمر (سالوں میں)',
                              ),
                              prefixIcon: const Icon(Icons.cake_outlined),
                            ),
                            validator: validateAge,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _weightController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              labelText: dashboardText(
                                context,
                                'Weight in kg',
                                'وزن (کلوگرام میں)',
                              ),
                              prefixIcon: const Icon(
                                Icons.monitor_weight_outlined,
                              ),
                            ),
                            validator: validateWeight,
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: _saving ? null : _book,
                            icon:
                                _saving
                                    ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                    : const Icon(
                                      Icons.event_available_outlined,
                                    ),
                            label: Text(
                              _saving
                                  ? dashboardText(
                                    context,
                                    'Booking…',
                                    'بکنگ ہو رہی ہے…',
                                  )
                                  : dashboardText(
                                    context,
                                    'Book appointment',
                                    'وقت بک کریں',
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  DashboardHeading(
                    dashboardText(
                      context,
                      'Your appointments',
                      'آپ کے طے شدہ اوقات',
                    ),
                  ),
                  StreamBuilder<List<AppointmentModel>>(
                    stream: _appointments,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return DashboardErrorPanel(
                          message: AppFeedback.message(snapshot.error!),
                        );
                      }
                      if (!snapshot.hasData) {
                        return const PremiumLoading(rows: 1);
                      }
                      final appointments = upcomingAppointments(snapshot.data!);
                      if (appointments.isEmpty) {
                        return DashboardPanel(
                          child: Row(
                            children: [
                              Icon(
                                Icons.event_busy_outlined,
                                color: c.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  dashboardText(
                                    context,
                                    'No upcoming appointments.',
                                    'ابھی کوئی آنے والی ملاقات نہیں۔',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children:
                            appointments
                                .map(
                                  (appointment) => DashboardPanel(
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            color: c.primaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: Icon(
                                            Icons.bloodtype_outlined,
                                            color: c.onPrimaryContainer,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                appointment.hospitalName,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleSmall
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${MaterialLocalizations.of(context).formatFullDate(appointment.scheduledAt)} · '
                                                '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(appointment.scheduledAt))}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: c.onSurfaceVariant,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: dashboardText(
                                            context,
                                            'Cancel appointment',
                                            'وقت منسوخ کریں',
                                          ),
                                          onPressed: () => _cancel(appointment),
                                          icon: Icon(
                                            Icons.cancel_outlined,
                                            color: c.error,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                      );
                    },
                  ),
                ],
              ),
            ),
      ),
    );
  }
}
