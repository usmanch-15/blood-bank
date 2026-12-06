import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../../../constants/app_colors.dart';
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
    if (c.hasArrived) {
      return _StatusLine(
        icon: Icons.where_to_vote,
        color: AppColors.success,
        text: 'Arrived at the hospital'
            '${c.arrivedAt != null ? ' · ${DateFormat('h:mm a').format(c.arrivedAt!)}' : ''}',
      );
    }
    if (!c.isOnTheWay) return const SizedBox.shrink();

    final hospital =
        r.hasHospitalLocation ? LatLng(r.hospitalLat!, r.hospitalLng!) : null;
    return StreamBuilder<LiveLocation?>(
      stream: _live,
      builder: (context, snap) {
        final live = snap.data;
        final since = c.onTheWayAt != null
            ? ' since ${DateFormat('h:mm a').format(c.onTheWayAt!)}'
            : '';
        if (snap.hasError) {
          return _StatusLine(
            icon: Icons.directions_car,
            color: AppColors.info,
            text: 'On the way$since · live location unavailable',
          );
        }
        if (live == null || !live.active) {
          return _StatusLine(
            icon: Icons.directions_car,
            color: AppColors.info,
            text: 'On the way$since · ${live == null ? 'live location not shared yet' : 'live location sharing stopped'}',
          );
        }
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusLine(
                icon: Icons.directions_car,
                color: AppColors.info,
                text: 'On the way$since · live',
                padding: EdgeInsets.zero,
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
    this.padding = const EdgeInsets.only(top: 8),
  });
  final IconData icon;
  final Color color;
  final String text;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}
