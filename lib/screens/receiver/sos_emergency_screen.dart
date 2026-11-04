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
  final _hospital = TextEditingController(),
      _address = TextEditingController(),
      _phone = TextEditingController();
  final _hospitalFocusNode = FocusNode();
  LatLng? _point;
  bool _hasVerifiedPhone = false;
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
    _loadSosDefaults();
  }

  Future<void> _loadPhone() async {
    try {
      final phone = await SettingsService().getVerifiedPhoneOnce();
      if (!mounted) return;
      setState(() {
        _hasVerifiedPhone = phone != null;
        if (phone != null && _phone.text.isEmpty) _phone.text = phone;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _error =
                  'Could not load your saved phone. ${AppFeedback.message(error)}',
        );
      }
    }
  }

  Future<void> _loadSosDefaults() async {
    try {
      final profile = await SettingsService().getProfileOnce();
      final data = profile.data();
      if (data == null || !mounted) return;
      final group = data['bloodGroup'];
      final latitude = data['latitude'];
      final longitude = data['longitude'];
      setState(() {
        if (group is String &&
            [
              'A+',
              'A-',
              'B+',
              'B-',
              'AB+',
              'AB-',
              'O+',
              'O-',
            ].contains(group)) {
          _group = group;
        }
        if (latitude is num && longitude is num) {
          _point = LatLng(latitude.toDouble(), longitude.toDouble());
          _hospital.text = 'Emergency meeting point';
        }
        _address.text = (data['address'] ?? data['location'] ?? '').toString();
        _hospitalAddress = _address.text;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error =
              'Could not load your saved emergency location. '
              '${AppFeedback.message(error)}';
        });
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _hospital.dispose();
    _address.dispose();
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
        _address.text = selection.address;
        _hospitalAddress = selection.address;
      });
      if (selection.hospitalName.isEmpty) {
        FocusScope.of(context).requestFocus(_hospitalFocusNode);
      }
    }
  }

  Future<void> _confirmAndStart() async {
    if (_sending || _count > 0) return;
    if (!_form.currentState!.validate()) return;
    if (_point == null) {
      setState(
        () => _error = 'Select the hospital or emergency meeting point.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              dashboardText(
                context,
                'Confirm emergency SOS',
                'ہنگامی ایس او ایس کی تصدیق کریں',
              ),
            ),
            content: Text(
              dashboardText(
                context,
                'Send an urgent $_group blood alert for ${_hospital.text.trim()}? A 10-second cancel countdown starts next.',
                'کیا ${_hospital.text.trim()} کے لیے $_group خون کا فوری الرٹ بھیجنا ہے؟ اس کے بعد 10 سیکنڈ کی منسوخی کی گنتی شروع ہوگی۔',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(dashboardText(context, 'Cancel', 'منسوخ کریں')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(dashboardText(context, 'Continue', 'جاری رکھیں')),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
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
      final result = await WorkflowService.call('createSosAlert', {
        'submissionId': _submissionId,
        'bloodGroup': _group,
        'urgency': _urgency,
        'latitude': _point!.latitude,
        'longitude': _point!.longitude,
        'hospitalName': _hospital.text.trim(),
        'hospitalAddress': _hospitalAddress,
        'contactNumber': AppValidators.normalizePhone(_phone.text),
      });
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
      if (mounted) {
        setState(
          () =>
              _error =
                  'SOS could not be confirmed. ${AppFeedback.message(e)} '
                  'Check your connection and backend configuration, then retry.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).sosEmergency)),
    body: Form(
      key: _form,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          DashboardPanel(
            tint: Theme.of(
              context,
            ).colorScheme.errorContainer.withValues(alpha: .25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.sos, color: Theme.of(context).colorScheme.error),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        dashboardText(
                          context,
                          'Reach nearby donors',
                          'قریبی عطیہ دہندگان کو اطلاع دیں',
                        ),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  dashboardText(
                    context,
                    'An SOS requests one urgent donation. For multiple units, create a blood request. Donor response is voluntary; contact emergency services when needed.',
                    'ایس او ایس ایک فوری عطیے کی درخواست ہے۔ زیادہ یونٹس کے لیے خون کی درخواست بنائیں۔ عطیہ رضاکارانہ ہے؛ ضرورت ہو تو ایمرجنسی خدمات سے رابطہ کریں۔',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _group,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).bloodGroupNeeded,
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
            decoration: const InputDecoration(labelText: 'Urgency'),
            items:
                ['urgent', 'critical', 'life_threatening']
                    .map(
                      (g) => DropdownMenuItem(
                        value: g,
                        child: Text(g.replaceAll('_', ' ')),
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
              labelText: AppLocalizations.of(context).hospitalMeetingPoint,
            ),
            validator: AppValidators.validateHospitalName,
            enabled: !_sending && _count == 0,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _address,
            maxLength: 300,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: dashboardText(
                context,
                'Hospital / area address',
                'ہسپتال / علاقے کا پتہ',
              ),
            ),
            onChanged: (value) => _hospitalAddress = value.trim(),
            enabled: !_sending && _count == 0,
          ),
          const SizedBox(height: 16),
          if (!_hasVerifiedPhone)
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: AppInputFormatters.phone,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).contactNumber,
                helperText: dashboardText(
                  context,
                  'A contact number is needed. Verify your saved number in phone settings to skip typing it.',
                  'رابطہ نمبر ضروری ہے۔ درج کرنے سے بچنے کے لیے فون کی ترتیبات میں اپنے محفوظ نمبر کی تصدیق کریں۔',
                ),
              ),
              validator: AppValidators.validatePhone,
              enabled: !_sending && _count == 0,
            )
          else
            ListTile(
              leading: const Icon(Icons.verified_user_outlined),
              title: Text(
                dashboardText(
                  context,
                  'Verified contact will be used',
                  'تصدیق شدہ رابطہ استعمال ہوگا',
                ),
              ),
            ),
          const SizedBox(height: 12),
          if (_point == null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.location_off_outlined),
                title: Text(
                  dashboardText(
                    context,
                    'Emergency location is missing',
                    'ہنگامی مقام موجود نہیں',
                  ),
                ),
                subtitle: Text(
                  dashboardText(
                    context,
                    'Choose the hospital or meeting point so nearby donors can be matched.',
                    'قریبی عطیہ دہندگان کی تلاش کے لیے ہسپتال یا ملاقات کی جگہ منتخب کریں۔',
                  ),
                ),
                trailing: IconButton(
                  onPressed: _sending || _count > 0 ? null : _pick,
                  tooltip: dashboardText(
                    context,
                    'Select emergency location',
                    'ہنگامی مقام منتخب کریں',
                  ),
                  icon: const Icon(Icons.pin_drop),
                ),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: _sending || _count > 0 ? null : _pick,
              icon: const Icon(Icons.pin_drop),
              label: Text(
                dashboardText(
                  context,
                  'Meeting point confirmed — change',
                  'ملاقات کی جگہ منظور — تبدیل کریں',
                ),
              ),
            ),
          if (_error != null)
            Column(
              children: [
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                  textAlign: TextAlign.center,
                ),
                if (_error!.contains('SOS could not be confirmed'))
                  TextButton(
                    onPressed: _sending ? null : _confirmAndStart,
                    child: Text(
                      dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
                    ),
                  )
                else
                  TextButton(
                    onPressed: () {
                      _loadPhone();
                      _loadSosDefaults();
                    },
                    child: Text(
                      dashboardText(
                        context,
                        'Retry loading saved details',
                        'محفوظ تفصیل دوبارہ لوڈ کریں',
                      ),
                    ),
                  ),
              ],
            ),
          if (_count > 0) ...[
            Text('Sending in $_count seconds', textAlign: TextAlign.center),
            OutlinedButton(
              onPressed: () {
                _timer?.cancel();
                setState(() => _count = 0);
              },
              child: Text(AppLocalizations.of(context).cancel),
            ),
          ] else
            Semantics(
              button: true,
              label: dashboardText(
                context,
                'Send emergency SOS',
                'ہنگامی ایس او ایس بھیجیں',
              ),
              child: FilledButton.icon(
                onPressed: _sending ? null : _confirmAndStart,
                icon: const Icon(Icons.sos),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(72),
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                  textStyle: Theme.of(context).textTheme.titleLarge,
                ),
                label: Text(
                  _sending
                      ? dashboardText(
                        context,
                        'Saving SOS…',
                        'ایس او ایس محفوظ ہو رہا ہے…',
                      )
                      : dashboardText(context, 'Send SOS', 'ایس او ایس بھیجیں'),
                ),
              ),
            ),
          TextButton(
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RequestListScreen(mode: 'sos'),
                  ),
                ),
            child: const Text('My active SOS & history'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                if (!await launchUrl(Uri(scheme: 'tel', path: '1122'))) {
                  throw StateError('Dialer unavailable.');
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppFeedback.message(e))),
                  );
                }
              }
            },
            icon: const Icon(Icons.call),
            label: const Text('Call Rescue 1122'),
          ),
        ],
      ),
    ),
  );
}
