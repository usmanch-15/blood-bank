import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../constants/app_colors.dart';
import '../../../models/blood_request_model.dart';
import '../../../models/commitment_model.dart';
import '../../../models/enums.dart';
import '../../../services/functions_service.dart';
import '../../../services/live_location_service.dart';
import 'live_tracking_map.dart';

/// Donor's trip controls: "I'm on my way" (optional live location, with
/// consent), "I've arrived", "Stop sharing", and the route to the hospital.
/// Renders nothing unless the commitment is agreed / awaiting confirmation
/// and the request is open.
class DonorTravelPanel extends StatefulWidget {
  const DonorTravelPanel({
    super.key,
    required this.request,
    required this.commitment,
    this.compact = false,
  });

  final BloodRequestModel request;
  final CommitmentModel commitment;

  /// Smaller map (Active donation card).
  final bool compact;

  @override
  State<DonorTravelPanel> createState() => _DonorTravelPanelState();
}

class _DonorTravelPanelState extends State<DonorTravelPanel> {
  final _svc = LiveLocationService.instance;
  bool _busy = false;
  Position? _oneOff;
  bool _locating = false;

  BloodRequestModel get _r => widget.request;
  CommitmentModel get _c => widget.commitment;

  bool get _visible =>
      _r.requestStatus.isOpen &&
      (_c.commitmentStatus == CommitmentStatus.agreed ||
          _c.commitmentStatus == CommitmentStatus.awaitingConfirmation);

  LatLng? get _hospital =>
      _r.hasHospitalLocation ? LatLng(_r.hospitalLat!, _r.hospitalLng!) : null;

  @override
  void initState() {
    super.initState();
    _svc.lastStopMessage.addListener(_onAutoStop);
  }

  @override
  void dispose() {
    _svc.lastStopMessage.removeListener(_onAutoStop);
    super.dispose();
  }

  void _onAutoStop() {
    final m = _svc.lastStopMessage.value;
    if (m == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(m)));
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(text), backgroundColor: error ? AppColors.error : null));
  }

  String _errorText(Object e) => e is ServerActionException
      ? e.message
      : 'Something went wrong. Please try again.';

  /// Returns true = share, false = go without sharing, null = cancel.
  Future<bool?> _askConsent() {
    final who = _r.requesterName.isEmpty ? 'the requester' : _r.requesterName;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Share your live location?'),
        content: SingleChildScrollView(
          child: Text(
            'While you travel to ${_r.hospitalName.isEmpty ? 'the hospital' : _r.hospitalName}, '
            '$who can see your exact location on a map with a route and an '
            'estimated arrival time.\n\n'
            'Who sees it: only $who (the person who made this request). Blood '
            'Connect admins can view it only when investigating a misuse report. '
            'Other donors and users cannot.\n\n'
            'When it stops: automatically when you tap "I\'ve arrived", withdraw, '
            'are released, the donation is confirmed or the request closes — or '
            'any time you tap "Stop sharing".\n\n'
            'On Android a notification stays visible while sharing, so it keeps '
            'working if you switch apps or lock the screen.',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Go without sharing')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Share live location')),
        ],
      ),
    );
  }

  Future<void> _startSharing() async {
    final res = await _svc.startSharing(
      requestId: _r.id,
      donorId: _c.donorId,
      requesterId: _r.requesterId,
    );
    switch (res) {
      case ShareStartResult.started:
        _snack('Sharing your live location with the requester.');
      case ShareStartResult.serviceDisabled:
        _snack('Turn on location services to share your live location.',
            error: true);
        await Geolocator.openLocationSettings();
      case ShareStartResult.permissionDenied:
        _snack('Location permission is needed to share your live location.',
            error: true);
      case ShareStartResult.permissionDeniedForever:
        _snack('Allow location for Blood Connect in app settings to share.',
            error: true);
        await Geolocator.openAppSettings();
    }
  }

  Future<void> _onTheWay() async {
    final share = await _askConsent();
    if (share == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await _svc.updateTravelStatus(_r.id, 'on_the_way');
      _snack('The requester knows you are on the way.');
      if (share) await _startSharing();
    } catch (e) {
      _snack(_errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resumeSharing() async {
    final share = await _askConsent();
    if (share != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _startSharing();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _arrived() async {
    setState(() => _busy = true);
    try {
      await _svc.updateTravelStatus(_r.id, 'arrived');
      if (_svc.isSharing(_r.id, _c.donorId)) {
        await _svc.stopSharing();
      }
      _snack('The requester knows you have arrived.');
    } catch (e) {
      _snack(_errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    await _svc.stopSharing();
    _snack('Live location sharing stopped.');
  }

  Future<void> _locateOnce() async {
    setState(() => _locating = true);
    final p = await LiveLocationService.currentPosition();
    if (!mounted) return;
    setState(() {
      _oneOff = p;
      _locating = false;
    });
    if (p == null) _snack('Could not get your location.', error: true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final title = Theme.of(context)
        .textTheme
        .titleSmall
        ?.copyWith(fontWeight: FontWeight.bold);

    if (_c.hasArrived) {
      return _box(
        children: [
          Row(children: [
            const Icon(Icons.where_to_vote, color: AppColors.success),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _c.commitmentStatus == CommitmentStatus.agreed
                    ? 'You have arrived. Tap "I\'m ready" once you have donated.'
                    : 'You have arrived. Waiting for the requester to confirm.',
              ),
            ),
          ]),
        ],
      );
    }

    if (!_c.isOnTheWay) {
      return _box(children: [
        Text('Trip to the hospital', style: title),
        const SizedBox(height: 4),
        const Text(
            'Let the requester know when you leave. You can share your live '
            'location so they can see you on the map.'),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: _busy ? null : _onTheWay,
            icon: _busy ? const _Spinner() : const Icon(Icons.directions_car),
            label: const Text("I'm on my way"),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _arrived,
            icon: const Icon(Icons.where_to_vote_outlined),
            label: const Text("I've arrived"),
          ),
        ]),
      ]);
    }

    // On the way.
    return ValueListenableBuilder<String?>(
      valueListenable: _svc.sharingId,
      builder: (context, sharingId, _) {
        final sharing = sharingId == '${_r.id}_${_c.donorId}';
        return _box(children: [
          Row(children: [
            const Icon(Icons.directions_car, color: AppColors.info),
            const SizedBox(width: 8),
            Expanded(child: Text("You're on your way", style: title)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Icon(sharing ? Icons.share_location : Icons.location_off_outlined,
                size: 18,
                color: sharing ? AppColors.success : AppColors.textSecondary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(sharing
                  ? 'Sharing live location with the requester'
                  : 'Live location is not being shared'),
            ),
          ]),
          const SizedBox(height: 10),
          if (_hospital != null)
            sharing
                ? ValueListenableBuilder<Position?>(
                    valueListenable: _svc.lastFix,
                    builder: (context, fix, _) => _route(fix),
                  )
                : _oneOff != null
                    ? _route(_oneOff)
                    : Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: _locating ? null : _locateOnce,
                          icon: _locating
                              ? const _Spinner()
                              : const Icon(Icons.route),
                          label: const Text('Show my route to the hospital'),
                        ),
                      ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: _busy ? null : _arrived,
              icon: _busy ? const _Spinner() : const Icon(Icons.where_to_vote),
              label: const Text("I've arrived"),
            ),
            if (sharing)
              OutlinedButton.icon(
                onPressed: _busy ? null : _stop,
                icon: const Icon(Icons.location_disabled),
                label: const Text('Stop sharing'),
              )
            else
              OutlinedButton.icon(
                onPressed: _busy ? null : _resumeSharing,
                icon: const Icon(Icons.share_location),
                label: const Text('Share live location'),
              ),
          ]),
        ]);
      },
    );
  }

  Widget _route(Position? fix) => LiveRouteView(
        hospital: _hospital,
        donor: fix == null ? null : LatLng(fix.latitude, fix.longitude),
        updatedAt: fix?.timestamp,
        donorLabel: 'You',
        showFreshness: false,
        mapHeight: widget.compact ? 180 : 220,
      );

  Widget _box({required List<Widget> children}) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.info.withValues(alpha: 0.4)),
          color: AppColors.info.withValues(alpha: 0.06),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => const SizedBox(
      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
