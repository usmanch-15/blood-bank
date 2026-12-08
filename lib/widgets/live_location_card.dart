import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/live_location_service.dart';
import '../services/workflow_service.dart';
import '../utils/feedback.dart';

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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: locationRef.snapshots(),
          builder: (context, snapshot) {
            final location = snapshot.data?.data();
            final active = location?['active'] == true;
            final hasPoint =
                active && location?['lat'] is num && location?['lng'] is num;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.isDonor
                      ? 'Trip status'
                      : '${widget.donorName} live location',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (snapshot.hasError)
                  const Text('Live location is temporarily unavailable.')
                else if (widget.travelStatus == 'arrived')
                  const Text('The donor has arrived.')
                else if (widget.travelStatus != 'on_the_way')
                  const Text('The donor has not started the trip.')
                else if (hasPoint)
                  Text(
                    active
                        ? 'Location updated ${_updatedLabel(location?['updatedAt'])}'
                        : 'Waiting for the donor location.',
                  )
                else
                  Text(
                    active
                        ? 'Waiting for the first location update.'
                        : 'Location sharing is paused or has not started.',
                  ),
                if (!widget.isDonor &&
                    widget.travelStatus == 'on_the_way' &&
                    hasPoint)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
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
                                  child: const Icon(
                                    Icons.location_pin,
                                    color: Colors.red,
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
                  const SizedBox(height: 8),
                  if (widget.travelStatus == 'none')
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _travel('on_the_way'),
                      icon: const Icon(Icons.navigation),
                      label: const Text('Start trip and share location'),
                    )
                  else if (widget.travelStatus == 'on_the_way') ...[
                    ValueListenableBuilder<bool>(
                      valueListenable: LiveLocationService.instance.isSharing,
                      builder:
                          (context, sharing, _) => OutlinedButton.icon(
                            onPressed:
                                _busy ? null : () => _toggleSharing(sharing),
                            icon: Icon(
                              sharing ? Icons.location_off : Icons.my_location,
                            ),
                            label: Text(
                              sharing
                                  ? 'Stop sharing'
                                  : 'Resume location sharing',
                            ),
                          ),
                    ),
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _travel('arrived'),
                      icon: const Icon(Icons.flag),
                      label: const Text('Mark as arrived'),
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
                                      style: TextStyle(
                                        color:
                                            Theme.of(context).colorScheme.error,
                                      ),
                                    ),
                                  ),
                    ),
                  ] else
                    const Text('Trip complete.'),
                ],
                if (_busy) const LinearProgressIndicator(),
              ],
            );
          },
        ),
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
