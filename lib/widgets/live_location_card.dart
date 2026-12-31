import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../constants/app_colors.dart';
import '../services/live_location_service.dart';
import '../services/workflow_service.dart';
import '../utils/feedback.dart';
import 'dashboard_components.dart';

class LiveLocationCard extends StatefulWidget {
  final String requestId;
  final String requesterId;
  final String donorId;
  final String donorName;
  final String travelStatus;
  final bool isDonor;
  final VoidCallback? onChanged;

  const LiveLocationCard({
    super.key,
    required this.requestId,
    required this.requesterId,
    required this.donorId,
    required this.donorName,
    required this.travelStatus,
    required this.isDonor,
    this.onChanged,
  });

  @override
  State<LiveLocationCard> createState() => _LiveLocationCardState();
}

class _LiveLocationCardState extends State<LiveLocationCard> {
  bool _busy = false;

  Future<void> _travel(String status) async {
    setState(() => _busy = true);
    try {
      await WorkflowService.call('updateTravelStatus', {
        'requestId': widget.requestId,
        'status': status,
      });
      if (status == 'on_the_way') {
        await LiveLocationService.instance.startSharing(
          requestId: widget.requestId,
          donorId: widget.donorId,
          requesterId: widget.requesterId,
        );
      } else {
        await LiveLocationService.instance.stopLocalTracking();
      }
      widget.onChanged?.call();
    } catch (error) {
      widget.onChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSharing(bool sharing) async {
    setState(() => _busy = true);
    try {
      if (sharing) {
        await LiveLocationService.instance.stopSharing();
      } else {
        await LiveLocationService.instance.startSharing(
          requestId: widget.requestId,
          donorId: widget.donorId,
          requesterId: widget.requesterId,
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(error))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locationRef = FirebaseFirestore.instance.doc(
      'live_locations/${widget.requestId}_${widget.donorId}',
    );
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return DashboardPanel(
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: locationRef.snapshots(),
        builder: (context, snapshot) {
          final location = snapshot.data?.data();
          final active = location?['active'] == true;
          final hasPoint =
              active && location?['lat'] is num && location?['lng'] is num;
          final statusColor =
              snapshot.hasError
                  ? c.onSurfaceVariant
                  : widget.travelStatus == 'arrived'
                  ? AppColors.adaptiveSuccess(context)
                  : widget.travelStatus == 'on_the_way'
                  ? c.primary
                  : c.onSurfaceVariant;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      widget.travelStatus == 'arrived'
                          ? Icons.where_to_vote_rounded
                          : widget.travelStatus == 'on_the_way'
                          ? Icons.navigation_rounded
                          : Icons.location_searching_rounded,
                      size: 18,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.isDonor
                          ? dashboardText(context, 'Trip status', 'سفر کی صورتحال')
                          : '${widget.donorName} · ${dashboardText(context, 'live location', 'لائیو لوکیشن')}',
                      style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (snapshot.hasError)
                Text(
                  dashboardText(
                    context,
                    'Live location is temporarily unavailable.',
                    'لائیو لوکیشن عارضی طور پر دستیاب نہیں ہے۔',
                  ),
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                )
              else if (widget.travelStatus == 'arrived')
                Text(
                  dashboardText(
                    context,
                    'The donor has arrived.',
                    'عطیہ دہندہ پہنچ چکا ہے۔',
                  ),
                  style: t.bodyMedium?.copyWith(
                    color: AppColors.adaptiveSuccess(context),
                    fontWeight: FontWeight.w600,
                  ),
                )
              else if (widget.travelStatus != 'on_the_way')
                Text(
                  dashboardText(
                    context,
                    'The donor has not started the trip.',
                    'عطیہ دہندہ نے ابھی سفر شروع نہیں کیا۔',
                  ),
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                )
              else if (hasPoint)
                Text(
                  active
                      ? 'Location updated ${_updatedLabel(location?['updatedAt'])}'
                      : 'Waiting for the donor location.',
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                )
              else
                Text(
                  active
                      ? dashboardText(
                        context,
                        'Waiting for the first location update.',
                        'پہلی لوکیشن اپڈیٹ کا انتظار ہے۔',
                      )
                      : dashboardText(
                        context,
                        'Location sharing is paused or has not started.',
                        'لوکیشن شیئرنگ رکی ہوئی ہے یا ابھی شروع نہیں ہوئی۔',
                      ),
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
              if (!widget.isDonor &&
                  widget.travelStatus == 'on_the_way' &&
                  hasPoint)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SizedBox(
                    height: 220,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: FlutterMap(
                        options: MapOptions(
                          initialCenter: LatLng(
                            (location!['lat'] as num).toDouble(),
                            (location['lng'] as num).toDouble(),
                          ),
                          initialZoom: 15,
                        ),
                        children: [
                          TileLayer(
                            urlTemplate:
                                'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                            userAgentPackageName: 'com.usmanch.bloodbank',
                          ),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: LatLng(
                                  (location['lat'] as num).toDouble(),
                                  (location['lng'] as num).toDouble(),
                                ),
                                width: 48,
                                height: 48,
                                child: Icon(
                                  Icons.location_pin,
                                  color: c.primary,
                                  size: 42,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (widget.isDonor) ...[
                const SizedBox(height: 12),
                if (widget.travelStatus == 'none')
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : () => _travel('on_the_way'),
                      icon: const Icon(Icons.navigation_rounded),
                      label: Text(
                        dashboardText(
                          context,
                          'Start trip and share location',
                          'سفر شروع کریں اور لوکیشن شیئر کریں',
                        ),
                      ),
                    ),
                  )
                else if (widget.travelStatus == 'on_the_way') ...[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      ValueListenableBuilder<bool>(
                        valueListenable: LiveLocationService.instance.isSharing,
                        builder:
                            (context, sharing, _) => OutlinedButton.icon(
                              onPressed:
                                  _busy ? null : () => _toggleSharing(sharing),
                              icon: Icon(
                                sharing
                                    ? Icons.location_off_outlined
                                    : Icons.my_location_rounded,
                              ),
                              label: Text(
                                sharing
                                    ? dashboardText(
                                      context,
                                      'Stop sharing',
                                      'شیئرنگ بند کریں',
                                    )
                                    : dashboardText(
                                      context,
                                      'Resume location sharing',
                                      'لوکیشن شیئرنگ دوبارہ شروع کریں',
                                    ),
                              ),
                            ),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _travel('arrived'),
                        icon: const Icon(Icons.flag_rounded),
                        label: Text(
                          dashboardText(
                            context,
                            'Mark as arrived',
                            'پہنچنے کی تصدیق کریں',
                          ),
                        ),
                      ),
                    ],
                  ),
                  ValueListenableBuilder<String?>(
                    valueListenable: LiveLocationService.instance.lastError,
                    builder:
                        (context, error, _) =>
                            error == null
                                ? const SizedBox.shrink()
                                : Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Text(
                                    error,
                                    style: t.bodySmall?.copyWith(color: c.error),
                                  ),
                                ),
                  ),
                ] else
                  Text(
                    dashboardText(context, 'Trip complete.', 'سفر مکمل ہو گیا۔'),
                    style: t.bodyMedium?.copyWith(
                      color: AppColors.adaptiveSuccess(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
              if (_busy) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ],
            ],
          );
        },
      ),
    );
  }

  String _updatedLabel(dynamic value) {
    final updatedAt = value is Timestamp ? value.toDate() : null;
    if (updatedAt == null) return 'just now';
    final age = DateTime.now().difference(updatedAt);
    if (age.inSeconds < 60) return 'just now';
    if (age.inMinutes < 60) return '${age.inMinutes} min ago';
    return '${age.inHours} hr ago';
  }
}
