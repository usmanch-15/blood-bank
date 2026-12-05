import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../constants/app_colors.dart';
import '../../models/blood_request_model.dart';
import '../../models/commitment_model.dart';
import '../../models/enums.dart';
import '../../models/model_utils.dart';
import '../../services/firestore_service.dart';
import '../../services/functions_service.dart';
import '../../widgets/osm_map.dart';
import '../requests/request_tracking_screen.dart';
import 'receiver_logic.dart';
import 'sos_emergency_screen.dart' show callEmergency1122;

/// Live status of an SOS (spec 5.3 step 4): widening radius, responding
/// donors and units, with "Open request" and "Cancel SOS".
class SosStatusScreen extends StatefulWidget {
  const SosStatusScreen({super.key, required this.sosId, this.requestId});

  final String sosId;

  /// Linked request id; read from the SOS document when not given (e.g.
  /// when opened from a notification).
  final String? requestId;

  @override
  State<SosStatusScreen> createState() => _SosStatusScreenState();
}

class _SosStatusScreenState extends State<SosStatusScreen> {
  final _functions = FunctionsService();
  final _firestore = FirestoreService();
  late final Stream<Map<String, dynamic>?> _sos = _functions.streamSos(widget.sosId);
  String? _requestId;
  Stream<BloodRequestModel?>? _request;
  Stream<List<CommitmentModel>>? _commitments;
  bool _resolving = false;

  @override
  void initState() {
    super.initState();
    _bindRequest(widget.requestId);
  }

  void _bindRequest(String? id) {
    if (id == null || id.isEmpty || id == _requestId) return;
    _requestId = id;
    _request = _firestore.streamRequest(id);
    _commitments = _firestore.streamCommitments(id);
  }

  Future<void> _resolve() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel this SOS?'),
        content: const Text(
            'No more donors will be alerted, and the linked request is cancelled '
            'if it is not fulfilled yet.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep SOS active')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancel SOS'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _resolving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _functions.resolveSos(widget.sosId);
      messenger.showSnackBar(const SnackBar(content: Text('SOS cancelled.')));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not cancel the SOS. Please try again.')));
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  void _openRequest() {
    final id = _requestId;
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => RequestTrackingScreen(requestId: id),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SOS status'),
        backgroundColor: AppColors.primaryDarkRed,
        actions: [
          IconButton(
            tooltip: 'Call 1122',
            onPressed: () => callEmergency1122(context),
            icon: const Icon(Icons.phone_in_talk),
          ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _sos,
        builder: (context, sosSnap) {
          if (sosSnap.hasError) {
            return _centerText(Icons.error_outline,
                'Could not load the SOS status. Check your connection.');
          }
          if (!sosSnap.hasData && sosSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final sos = sosSnap.data;
          if (sos == null) {
            return _centerText(Icons.search_off, 'This SOS no longer exists.');
          }
          _bindRequest(sos['requestId'] as String?);
          return StreamBuilder<BloodRequestModel?>(
            stream: _request,
            builder: (context, reqSnap) => StreamBuilder<List<CommitmentModel>>(
              stream: _commitments,
              builder: (context, comSnap) =>
                  _body(sos, reqSnap.data, comSnap.data ?? const []),
            ),
          );
        },
      ),
    );
  }

  Widget _body(Map<String, dynamic> sos, BloodRequestModel? r, List<CommitmentModel> commitments) {
    final active = (sos['status'] ?? 'active') == 'active';
    // Only the SOS owner may cancel it (server enforces this too).
    final isOwner = sos['requesterId'] == FirebaseAuth.instance.currentUser?.uid;
    final radius = sosCurrentRadiusKm(sos['radiusStepKm']);
    final notified = (sos['notifiedDonorIds'] as List?)?.length ?? 0;
    final createdAt = parseDate(sos['createdAt']);
    final responding = commitments.where((c) => c.isActive).length;
    final completed = commitments.where((c) => c.commitmentStatus == CommitmentStatus.completed).length;
    final unitsNeeded = r?.unitsNeeded ?? (sos['unitsNeeded'] as num?)?.toInt() ?? 1;
    final unitsDone = r?.unitsFulfilled ?? completed;
    final fulfilled = r?.requestStatus == RequestStatus.fulfilled;
    final lat = (sos['lat'] as num?)?.toDouble() ?? r?.hospitalLat;
    final lng = (sos['lng'] as num?)?.toDouble() ?? r?.hospitalLng;

    final steps = <_Step>[
      _Step('SOS sent',
          createdAt == null ? 'Just now' : DateFormat('h:mm a').format(createdAt), true),
      _Step('Alerting donors within $radius km',
          notified == 0 ? 'Looking for compatible donors…' : '$notified donor${notified == 1 ? '' : 's'} alerted', true),
      _Step('Donors responding',
          responding == 0 ? 'Waiting for a donor to accept' : '$responding donor${responding == 1 ? '' : 's'} on the way',
          responding > 0 || unitsDone > 0),
      _Step('Blood received', '$unitsDone of $unitsNeeded unit${unitsNeeded == 1 ? '' : 's'}', fulfilled),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: active ? AppColors.primaryRed : Colors.grey.shade600,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(active ? Icons.sos : Icons.check_circle, color: Colors.white, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(active ? 'SOS active' : (fulfilled ? 'SOS fulfilled' : 'SOS closed'),
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                      Text(
                        '${sos['bloodGroup'] ?? r?.bloodGroup ?? ''} · ${r?.hospitalName ?? ''}',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (active) ...[
          Text('Search radius', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final km in sosRadiusStagesKm)
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.only(right: 4),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: km <= radius ? AppColors.primaryRed : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('$km km',
                        style: TextStyle(
                            color: km <= radius ? Colors.white : AppColors.textSecondary,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('The radius widens every 5 minutes while the SOS is active.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ),
          const SizedBox(height: 12),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                for (var i = 0; i < steps.length; i++)
                  _TimelineRow(step: steps[i], isLast: i == steps.length - 1),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$unitsDone of $unitsNeeded units received',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: unitsNeeded == 0 ? 0 : (unitsDone / unitsNeeded).clamp(0, 1).toDouble(),
                  minHeight: 10,
                  color: AppColors.success,
                  backgroundColor: Colors.grey.shade200,
                ),
                if (commitments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final c in commitments.where((c) => c.isActive || c.commitmentStatus == CommitmentStatus.completed))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: BloodGroupBadge(bloodGroup: c.donorBloodGroup, size: 32),
                      title: Text(c.donorName.isEmpty ? 'Donor' : c.donorName),
                      subtitle: Text(c.commitmentStatus == CommitmentStatus.awaitingConfirmation
                          ? 'Ready – confirm in request details'
                          : c.commitmentStatus.value.replaceAll('_', ' ')),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (lat != null && lng != null) ...[
          const SizedBox(height: 12),
          StaticPinMap(point: LatLng(lat, lng)),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _requestId == null ? null : _openRequest,
          icon: const Icon(Icons.assignment_outlined),
          label: const Text('Open request details'),
        ),
        const SizedBox(height: 8),
        if (active && isOwner)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _resolving ? null : _resolve,
            icon: _resolving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cancel_outlined),
            label: const Text('Cancel SOS'),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _centerText(IconData icon, String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: AppColors.textSecondary),
              const SizedBox(height: 12),
              Text(text, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}

class _Step {
  const _Step(this.title, this.subtitle, this.done);
  final String title;
  final String subtitle;
  final bool done;
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.step, required this.isLast});
  final _Step step;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = step.done ? AppColors.success : Colors.grey.shade400;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 48,
            child: Column(
              children: [
                Icon(step.done ? Icons.check_circle : Icons.radio_button_unchecked, color: color),
                if (!isLast) Expanded(child: Container(width: 2, color: color)),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16, right: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(step.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(step.subtitle, style: const TextStyle(color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
