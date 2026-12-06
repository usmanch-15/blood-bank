import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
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
  late final Stream<Map<String, dynamic>?> _sos = _functions.streamSos(
    widget.sosId,
  );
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
        title: Text(ctx.l10n.t('sos.cancelTitle')),
        content: Text(ctx.l10n.t('sos.cancelBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.t('sos.keepActive')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryDarkRed,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.l10n.t('sos.cancel')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _resolving = true);
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    try {
      await _functions.resolveSos(widget.sosId);
      messenger.showSnackBar(
        SnackBar(content: Text(l.t('sos.cancelledShort'))),
      );
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.t('sos.cancelFailed'))));
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  void _openRequest() {
    final id = _requestId;
    if (id == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => RequestTrackingScreen(requestId: id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('sos.statusTitle')),
        backgroundColor: AppColors.primaryDarkRed,
        actions: [
          IconButton(
            tooltip: l.t('sos.call1122'),
            onPressed: () => callEmergency1122(context),
            icon: const Icon(Icons.phone_in_talk),
          ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: _sos,
        builder: (context, sosSnap) {
          if (sosSnap.hasError) {
            return _centerText(Icons.error_outline, l.t('sos.loadError'));
          }
          if (!sosSnap.hasData &&
              sosSnap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final sos = sosSnap.data;
          if (sos == null) {
            return _centerText(Icons.search_off, l.t('sos.gone'));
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

  Widget _body(
    Map<String, dynamic> sos,
    BloodRequestModel? r,
    List<CommitmentModel> commitments,
  ) {
    final active = (sos['status'] ?? 'active') == 'active';
    // Only the SOS owner may cancel it (server enforces this too).
    final isOwner =
        sos['requesterId'] == FirebaseAuth.instance.currentUser?.uid;
    final radius = sosCurrentRadiusKm(sos['radiusStepKm']);
    final notified = (sos['notifiedDonorIds'] as List?)?.length ?? 0;
    final createdAt = parseDate(sos['createdAt']);
    final responding = commitments.where((c) => c.isActive).length;
    final completed = commitments
        .where((c) => c.commitmentStatus == CommitmentStatus.completed)
        .length;
    final unitsNeeded =
        r?.unitsNeeded ?? (sos['unitsNeeded'] as num?)?.toInt() ?? 1;
    final unitsDone = r?.unitsFulfilled ?? completed;
    final fulfilled = r?.requestStatus == RequestStatus.fulfilled;
    final lat = (sos['lat'] as num?)?.toDouble() ?? r?.hospitalLat;
    final lng = (sos['lng'] as num?)?.toDouble() ?? r?.hospitalLng;

    final l = context.l10n;
    final steps = <_Step>[
      _Step(
        l.t('sos.step.sent'),
        createdAt == null
            ? l.t('common.justNow')
            : DateFormat('h:mm a', l.localeName).format(createdAt),
        true,
      ),
      _Step(
        l.t('sos.step.alerting', {'km': radius}),
        notified == 0
            ? l.t('sos.step.looking')
            : l.tp('sos.step.alerted', notified),
        true,
      ),
      _Step(
        l.t('sos.step.responding'),
        responding == 0
            ? l.t('sos.step.waiting')
            : l.tp('sos.step.onTheWay', responding),
        responding > 0 || unitsDone > 0,
      ),
      _Step(
        l.t('sos.step.received'),
        l.tp('sos.unitsOf', unitsNeeded, {'done': unitsDone}),
        fulfilled,
      ),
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
                ExcludeSemantics(
                  child: Icon(
                    active ? Icons.sos : Icons.check_circle,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.t(
                          active
                              ? 'sos.active'
                              : (fulfilled ? 'sos.fulfilled' : 'sos.closed'),
                        ),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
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
          Text(
            l.t('sos.searchRadius'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final km in sosRadiusStagesKm)
                Expanded(
                  child: Container(
                    margin: const EdgeInsetsDirectional.only(end: 4),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: km <= radius
                          ? AppColors.primaryRed
                          : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      l.t('common.km', {'km': km}),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: km <= radius
                            ? Colors.white
                            : Colors.grey.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 4),
            child: Text(
              l.t('sos.radiusNote'),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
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
                Text(
                  l.tp('sos.unitsReceived', unitsNeeded, {'done': unitsDone}),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: unitsNeeded == 0
                      ? 0
                      : (unitsDone / unitsNeeded).clamp(0, 1).toDouble(),
                  minHeight: 10,
                  color: AppColors.success,
                  backgroundColor: Colors.grey.shade200,
                ),
                if (commitments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final c in commitments.where(
                    (c) =>
                        c.isActive ||
                        c.commitmentStatus == CommitmentStatus.completed,
                  ))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: BloodGroupBadge(
                        bloodGroup: c.donorBloodGroup,
                        size: 32,
                      ),
                      title: Text(
                        c.donorName.isEmpty ? l.t('sos.donor') : c.donorName,
                      ),
                      subtitle: Text(
                        c.commitmentStatus ==
                                CommitmentStatus.awaitingConfirmation
                            ? l.t('sos.readyConfirm')
                            : l.commitmentStatus(c.commitmentStatus),
                      ),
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
          label: Text(l.t('sos.openRequest')),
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
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cancel_outlined),
            label: Text(l.t('sos.cancel')),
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
          ExcludeSemantics(
            child: Icon(icon, size: 48, color: AppColors.textSecondary),
          ),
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
    return MergeSemantics(
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 48,
              child: Column(
                children: [
                  Icon(
                    step.done
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    color: color,
                    semanticLabel: context.l10n.t(
                      step.done ? 'sos.step.done' : 'sos.step.notDone',
                    ),
                  ),
                  if (!isLast)
                    Expanded(child: Container(width: 2, color: color)),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsetsDirectional.only(bottom: 16, end: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      step.title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      step.subtitle,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
