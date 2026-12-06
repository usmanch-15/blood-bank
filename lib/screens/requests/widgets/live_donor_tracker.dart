import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../../constants/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../models/blood_request_model.dart';
import '../../../models/commitment_model.dart';
import '../../../services/live_location_service.dart';
import 'live_tracking_map.dart';

/// Requester view of one committed donor's trip ("Uber-style"): on the way /
/// arrived, live marker, route and ETA. Renders nothing until the donor taps
/// "I'm on my way".
class LiveDonorTracker extends StatefulWidget {
  const LiveDonorTracker({
    super.key,
    required this.request,
    required this.commitment,
    this.service,
  });

  final BloodRequestModel request;
  final CommitmentModel commitment;
  final LiveLocationService? service;

  @override
  State<LiveDonorTracker> createState() => _LiveDonorTrackerState();
}

class _LiveDonorTrackerState extends State<LiveDonorTracker> {
  LiveLocationService get _svc => widget.service ?? LiveLocationService.instance;
  Stream<LiveLocation?>? _stream;

  Stream<LiveLocation?> get _live => _stream ??=
      _svc.stream(widget.request.id, widget.commitment.donorId);

  @override
  Widget build(BuildContext context) {
    final c = widget.commitment;
    final r = widget.request;
    if (!c.isActive || !r.requestStatus.isOpen) return const SizedBox.shrink();
    final l = context.l10n;
    final time = DateFormat('h:mm a', l.isUrdu ? 'ur' : null);
    if (c.hasArrived) {
      return _StatusLine(
        icon: Icons.where_to_vote,
        color: AppColors.success,
        text: c.arrivedAt != null
            ? l.t('live.arrivedAt', {'time': time.format(c.arrivedAt!)})
            : l.t('live.arrived'),
      );
    }
    if (!c.isOnTheWay) return const SizedBox.shrink();

    final hospital =
        r.hasHospitalLocation ? LatLng(r.hospitalLat!, r.hospitalLng!) : null;
    return StreamBuilder<LiveLocation?>(
      stream: _live,
      builder: (context, snap) {
        final live = snap.data;
        final onTheWay = c.onTheWayAt != null
            ? l.t('live.onTheWaySince', {'time': time.format(c.onTheWayAt!)})
            : l.t('live.onTheWay');
        String line(String key) =>
            l.t('live.statusLine', {'state': onTheWay, 'detail': l.t(key)});
        if (snap.hasError) {
          return _StatusLine(
            icon: Icons.directions_car,
            color: AppColors.info,
            text: line('live.unavailable'),
          );
        }
        if (live == null || !live.active) {
          return _StatusLine(
            icon: Icons.directions_car,
            color: AppColors.info,
            text: line(live == null ? 'live.notSharedYet' : 'live.sharingStopped'),
          );
        }
        return Padding(
          padding: const EdgeInsetsDirectional.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusLine(
                icon: Icons.directions_car,
                color: AppColors.info,
                text: line('live.live'),
                padding: EdgeInsetsDirectional.zero,
              ),
              const SizedBox(height: 8),
              LiveRouteView(
                hospital: hospital,
                donor: live.point,
                updatedAt: live.updatedAt,
                donorLabel: c.donorName,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.icon,
    required this.color,
    required this.text,
    this.padding = const EdgeInsetsDirectional.only(top: 8),
  });
  final IconData icon;
  final Color color;
  final String text;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: AppColors.readableOn(
                          color, Theme.of(context).brightness),
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}
