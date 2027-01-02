import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../widgets/dashboard_components.dart';
import '../../utils/feedback.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/settings_service.dart';
import '../../services/workflow_service.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/validators.dart';
import '../../utils/input_formatters.dart';
import '../maps/hospital_location_screen.dart';
import '../requests/request_list_screen.dart';
import 'sos_status_screen.dart';

class SosEmergencyScreen extends StatefulWidget {
  const SosEmergencyScreen({super.key});
  @override
  State<SosEmergencyScreen> createState() => _SosEmergencyScreenState();
}

class _SosEmergencyScreenState extends State<SosEmergencyScreen> {
  final _form = GlobalKey<FormState>();
  final _submissionId =
      FirebaseFirestore.instance.collection('sosRequests').doc().id;
  final _hospital = TextEditingController(), _phone = TextEditingController();
  final _hospitalFocusNode = FocusNode();
  LatLng? _point;
  String _hospitalAddress = '';
  String _group = 'O+', _urgency = 'critical';
  String? _error;
  int _count = 0;
  bool _sending = false;
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    _loadPhone();
  }

  Future<void> _loadPhone() async {
    try {
      final phone = await SettingsService().getPhoneOnce();
      if (mounted && _phone.text.isEmpty) _phone.text = phone ?? '';
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hospital.dispose();
    _hospitalFocusNode.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final selection = await Navigator.push<LocationSelection>(
      context,
      MaterialPageRoute(
        builder: (_) => HospitalLocationScreen(initial: _point),
      ),
    );
    if (selection != null && mounted) {
      setState(() {
        _point = selection.point;
        _hospital.text = selection.hospitalName;
        _hospitalAddress = selection.address;
      });
      if (selection.hospitalName.isEmpty) {
        FocusScope.of(context).requestFocus(_hospitalFocusNode);
      }
    }
  }

  void _start() {
    if (_sending || _count > 0) return;
    if (!_form.currentState!.validate()) return;
    if (_point == null) {
      setState(
        () => _error = 'Select the hospital or emergency meeting point.',
      );
      return;
    }
    setState(() {
      _count = 10;
      _error = null;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _count--);
      if (_count == 0) {
        t.cancel();
        _send();
      }
    });
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final result = await WorkflowService.call(
        'createSosAlert',
        {
          'submissionId': _submissionId,
          'bloodGroup': _group,
          'urgency': _urgency,
          'latitude': _point!.latitude,
          'longitude': _point!.longitude,
          'hospitalName': _hospital.text.trim(),
          'hospitalAddress': _hospitalAddress,
          'contactNumber': AppValidators.normalizePhone(_phone.text),
        },
        'sos_$_submissionId',
      );
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder:
                (_) => SosStatusScreen(
                  sosId: result['id'] as String,
                  requestId: result['requestId'] as String,
                ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = AppFeedback.message(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).sosEmergency)),
      body: AmbientBackdrop(
        glowColor: AppTheme.ambientEmergency(context),
        alignment: AlignmentDirectional.topCenter,
        child: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: ListView(
            padding: dashboardInsets(context),
            children: [
              AmbientHeroCard(
                accentGlow: AppTheme.ambientEmergency(context),
                borderColor: c.error.withValues(alpha: 0.4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: c.errorContainer,
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                          ),
                          child: Icon(Icons.sos_rounded, color: c.error),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            dashboardText(
                              context,
                              'Reach nearby donors',
                              'قریبی عطیہ دہندگان کو اطلاع دیں',
                            ),
                            style: AppTypography.display(
                              context,
                            ).copyWith(fontSize: 22),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      dashboardText(
                        context,
                        'An SOS requests one urgent donation. For multiple units, create a blood request. Donor response is voluntary; contact emergency services when needed.',
                        'ایس او ایس ایک فوری عطیے کی درخواست ہے۔ زیادہ یونٹس کے لیے خون کی درخواست بنائیں۔ عطیہ رضاکارانہ ہے؛ ضرورت ہو تو ایمرجنسی خدمات سے رابطہ کریں۔',
                      ),
                      style: AppTypography.body(
                        context,
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          DashboardPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _group,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).bloodGroupNeeded,
                    prefixIcon: const Icon(Icons.bloodtype_outlined),
                  ),
                  items:
                      ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
                          .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                          .toList(),
                  onChanged:
                      _sending || _count > 0
                          ? null
                          : (v) => setState(() => _group = v!),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _urgency,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).urgency,
                    prefixIcon: const Icon(Icons.priority_high_rounded),
                  ),
                  items:
                      ['urgent', 'critical', 'life_threatening']
                          .map(
                            (g) => DropdownMenuItem(
                              value: g,
                              child: Text(
                                g == 'life_threatening'
                                    ? 'Life threatening'
                                    : g == 'critical'
                                    ? 'Critical'
                                    : 'Urgent',
                              ),
                            ),
                          )
                          .toList(),
                  onChanged:
                      _sending || _count > 0
                          ? null
                          : (v) => setState(() => _urgency = v!),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _hospital,
                  focusNode: _hospitalFocusNode,
                  inputFormatters: AppInputFormatters.hospitalName,
                  maxLength: 100,
                  decoration: InputDecoration(
                    labelText:
                        AppLocalizations.of(context).hospitalMeetingPoint,
                    prefixIcon: const Icon(Icons.local_hospital_outlined),
                  ),
                  validator: AppValidators.validateHospitalName,
                  enabled: !_sending && _count == 0,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: AppInputFormatters.phone,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).contactNumber,
                    prefixIcon: const Icon(Icons.phone_outlined),
                  ),
                  validator: AppValidators.validatePhone,
                  enabled: !_sending && _count == 0,
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _sending || _count > 0 ? null : _pick,
                  icon: const Icon(Icons.pin_drop_outlined),
                  label: Text(
                    _point == null
                        ? dashboardText(
                          context,
                          'Select emergency location',
                          'ہنگامی مقام منتخب کریں',
                        )
                        : dashboardText(
                          context,
                          'Meeting point confirmed — change',
                          'مقام کی تصدیق ہوگئی — تبدیل کریں',
                        ),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            DashboardErrorPanel(message: _error!),
          if (_count > 0)
            DashboardPanel(
              tint: Theme.of(
                context,
              ).colorScheme.errorContainer.withValues(alpha: 0.35),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    dashboardText(
                      context,
                      'Sending SOS in $_count seconds',
                      '$_count سیکنڈ میں ایس او ایس بھیجا جا رہا ہے',
                    ),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: (10 - _count) / 10.0),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () {
                      _timer?.cancel();
                      setState(() => _count = 0);
                    },
                    child: Text(AppLocalizations.of(context).cancel),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: _sending ? null : _start,
                icon: const Icon(Icons.sos_rounded),
                label: Text(
                  _sending
                      ? dashboardText(
                        context,
                        'Saving SOS…',
                        'ایس او ایس محفوظ ہو رہا ہے…',
                      )
                      : dashboardText(
                        context,
                        'Start SOS countdown',
                        'ایس او ایس کاؤنٹ ڈاؤن شروع کریں',
                      ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          TextButton(
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RequestListScreen(mode: 'sos'),
                  ),
                ),
            child: Text(
              dashboardText(
                context,
                'My active SOS & history',
                'میرا فعال ایس او ایس اور تاریخ',
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                if (!await launchUrl(Uri(scheme: 'tel', path: '1122'))) {
                  throw StateError('Dialer unavailable.');
                }
              } catch (e) {
                if (context.mounted) AppFeedback.error(context, e);
              }
            },
            icon: const Icon(Icons.call_outlined),
            label: Text(
              dashboardText(context, 'Call Rescue 1122', 'ریسکیو 1122 کو کال کریں'),
            ),
          ),
        ],
      ),
    ),
    ),
  );
  }
}
