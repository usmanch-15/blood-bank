import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../services/auth_service.dart';
import '../../services/functions_service.dart';
import '../../utils/location_helper.dart';
import '../../utils/validators.dart';
import '../maps/hospital_location_picker_screen.dart';
import 'blood_request_form_screen.dart' show UnitsStepper;
import 'receiver_logic.dart';
import 'sos_status_screen.dart';

/// Opens the phone dialer for the Rescue 1122 emergency line.
Future<void> callEmergency1122(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await launchUrl(Uri(scheme: 'tel', path: '1122'));
  if (!ok) {
    messenger.showSnackBar(
        const SnackBar(content: Text('Could not open the dialer. Dial 1122 manually.')));
  }
}

enum _SosPhase { form, countdown, sending }

/// SOS (spec 5.3): choose location, group, units and phone, then a 10 s
/// cancelable countdown before the server creates the alert.
class SosEmergencyScreen extends StatefulWidget {
  const SosEmergencyScreen({super.key});

  @override
  State<SosEmergencyScreen> createState() => _SosEmergencyScreenState();
}

class _SosEmergencyScreenState extends State<SosEmergencyScreen> {
  final _formKey = GlobalKey<FormState>();
  final _functions = FunctionsService();
  final _countdown = CountdownController(seconds: 10);
  final _phoneCtrl = TextEditingController();
  final _patientCtrl = TextEditingController();

  _SosPhase _phase = _SosPhase.form;
  HospitalLocation? _location;
  bool _locating = false;
  String? _locationError;
  String? _bloodGroup;
  int _units = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _countdown.addListener(_onTick);
    _prefill();
    _useCurrentLocation();
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  Future<void> _prefill() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final c = await AuthService().getContact(uid);
      if (mounted && c != null && _phoneCtrl.text.isEmpty) _phoneCtrl.text = c.phone;
    } catch (_) {}
  }

  @override
  void dispose() {
    _countdown.removeListener(_onTick);
    _countdown.dispose();
    _phoneCtrl.dispose();
    _patientCtrl.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final p = await LocationHelper.getCurrentLocation();
      if (!mounted) return;
      if (p == null) throw Exception('Could not get your location.');
      final address =
          await LocationHelper.getAddressFromCoordinates(p.latitude, p.longitude);
      if (!mounted) return;
      setState(() => _location = HospitalLocation(
            name: 'My current location',
            address: address ?? '',
            lat: p.latitude,
            lng: p.longitude,
          ));
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationError =
          '${e.toString().replaceFirst('Exception: ', '')} Choose the hospital on the map instead.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickOnMap() async {
    final r = await Navigator.of(context).push<HospitalLocation>(MaterialPageRoute(
      builder: (_) => HospitalLocationPickerScreen(
        initial: _location,
        title: 'Hospital / meeting point',
      ),
    ));
    if (!mounted || r == null) return;
    setState(() {
      _location = r;
      _locationError = null;
    });
  }

  void _startCountdown() {
    setState(() => _error = null);
    final ok = _formKey.currentState?.validate() ?? false;
    if (_location == null) {
      setState(() => _locationError = 'Choose where blood is needed.');
      return;
    }
    if (!ok) return;
    setState(() => _phase = _SosPhase.countdown);
    _countdown.start(_send);
  }

  void _cancelCountdown() {
    _countdown.cancel();
    setState(() => _phase = _SosPhase.form);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('SOS cancelled. Nothing was sent.')));
  }

  Future<void> _send() async {
    if (!mounted || _phase != _SosPhase.countdown) return;
    final loc = _location!;
    setState(() => _phase = _SosPhase.sending);
    try {
      final res = await _functions.createSosAlert(
        lat: loc.lat,
        lng: loc.lng,
        bloodGroup: _bloodGroup!,
        hospitalName: loc.name,
        hospitalAddress: loc.address,
        unitsNeeded: _units,
        patientName: _patientCtrl.text.trim(),
        contactPhone: Validators.normalizePhone(_phoneCtrl.text) ?? _phoneCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => SosStatusScreen(sosId: res.sosId, requestId: res.requestId),
      ));
    } on ServerActionException catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _SosPhase.form;
        _error = sosErrorMessage(e.code, e.message);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _SosPhase.form;
        _error = sosErrorMessage('unavailable', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _phase == _SosPhase.form,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _phase == _SosPhase.countdown) _cancelCountdown();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Emergency SOS'),
          backgroundColor: AppColors.primaryDarkRed,
          actions: [
            IconButton(
              tooltip: 'Call 1122',
              onPressed: () => callEmergency1122(context),
              icon: const Icon(Icons.phone_in_talk),
            ),
          ],
        ),
        body: SafeArea(
          child: switch (_phase) {
            _SosPhase.form => _form(),
            _SosPhase.countdown => _countdownView(),
            _SosPhase.sending => _sendingView(),
          },
        ),
      ),
    );
  }

  Widget _form() {
    final loc = _location;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.primaryRed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              'SOS alerts compatible donors near you right away and widens the '
              'search every 5 minutes (5 → 10 → 25 → 50 km). Use it only for '
              'real emergencies — max 3 per hour.',
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primaryDarkRed,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => callEmergency1122(context),
            icon: const Icon(Icons.local_phone),
            label: const Text('Call emergency (1122)'),
          ),
          const SizedBox(height: 20),
          Text('Where is blood needed?',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: _locating
                  ? const SizedBox(
                      width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(loc == null ? Icons.location_searching : Icons.location_on,
                      color: AppColors.primaryRed),
              title: Text(loc?.name ?? (_locating ? 'Getting your location…' : 'No location yet')),
              subtitle: loc == null
                  ? null
                  : Text(loc.address.isNotEmpty
                      ? loc.address
                      : '${loc.lat.toStringAsFixed(4)}, ${loc.lng.toStringAsFixed(4)}'),
            ),
          ),
          if (_locationError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_locationError!, style: const TextStyle(color: AppColors.error)),
            ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _locating ? null : _useCurrentLocation,
                  icon: const Icon(Icons.my_location),
                  label: const Text('Current location'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickOnMap,
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Pick hospital'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _bloodGroup,
            decoration: const InputDecoration(
              labelText: 'Blood group needed',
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
          const Text('Units needed'),
          UnitsStepper(value: _units, onChanged: (v) => setState(() => _units = v)),
          const SizedBox(height: 16),
          TextFormField(
            controller: _patientCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Patient name (optional)',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phoneCtrl,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Contact phone',
              hintText: '03XXXXXXXXX',
              prefixIcon: Icon(Icons.phone_outlined),
              helperText: 'Shared only with donors who respond',
            ),
            validator: Validators.validatePhone,
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, color: AppColors.error),
                  const SizedBox(width: 8),
                  Expanded(child: Text('SOS not sent. $_error')),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryRed,
              minimumSize: const Size.fromHeight(56),
            ),
            onPressed: _locating ? null : _startCountdown,
            icon: const Icon(Icons.sos),
            label: const Text('Send SOS alert', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _countdownView() {
    final remaining = _countdown.remaining;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Sending SOS in', style: TextStyle(fontSize: 20)),
            const SizedBox(height: 16),
            SizedBox(
              width: 180,
              height: 180,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: remaining / _countdown.seconds,
                    strokeWidth: 10,
                    color: AppColors.primaryRed,
                    backgroundColor: AppColors.primaryRed.withValues(alpha: 0.15),
                  ),
                  Center(
                    child: Text('$remaining',
                        key: const ValueKey('sos-countdown'),
                        style: const TextStyle(
                            fontSize: 72,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryRed)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              '$_bloodGroup · $_units unit${_units == 1 ? '' : 's'} · ${_location?.name ?? ''}',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: _cancelCountdown,
                icon: const Icon(Icons.close),
                label: const Text('Cancel SOS', style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sendingView() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Sending SOS…', style: TextStyle(fontSize: 18)),
        ],
      ),
    );
  }
}
