import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../constants/app_colors.dart';
import '../../../services/route_service.dart';
import '../../../widgets/osm_map.dart';

/// Shared OSRM client (one HTTP client for the app).
final RouteService sharedRouteService = RouteService();

/// Linear interpolation between two coordinates (smooth marker moves).
class LatLngTween extends Tween<LatLng> {
  LatLngTween({required LatLng begin, required LatLng end})
      : super(begin: begin, end: end);

  @override
  LatLng lerp(double t) => LatLng(
        begin!.latitude + (end!.latitude - begin!.latitude) * t,
        begin!.longitude + (end!.longitude - begin!.longitude) * t,
      );
}

/// Map with the hospital, the donor (animated between updates) and the route.
class LiveTrackingMap extends StatefulWidget {
  const LiveTrackingMap({
    super.key,
    required this.hospital,
    required this.donor,
    this.route,
    this.donorLabel = '',
    this.height = 240,
  });

  final LatLng? hospital;
  final LatLng? donor;
  final RouteResult? route;
  final String donorLabel;
  final double height;

  @override
  State<LiveTrackingMap> createState() => _LiveTrackingMapState();
}

class _LiveTrackingMapState extends State<LiveTrackingMap> {
  final _controller = MapController();
  bool _ready = false;

  List<LatLng> get _points => [
        if (widget.hospital != null) widget.hospital!,
        if (widget.donor != null) widget.donor!,
      ];

  void _fit() {
    final pts = _points;
    if (!_ready || pts.isEmpty) return;
    if (pts.length == 1) {
      _controller.move(pts.first, 15);
    } else {
      _controller.fitCamera(CameraFit.coordinates(
          coordinates: pts, padding: const EdgeInsets.all(48), maxZoom: 17));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pts = _points;
    final donor = widget.donor;
    final route = widget.route;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _controller,
              options: MapOptions(
                initialCenter: pts.isEmpty ? OsmMap.defaultCenter : pts.first,
                initialZoom: 14,
                initialCameraFit: pts.length > 1
                    ? CameraFit.coordinates(
                        coordinates: pts,
                        padding: const EdgeInsets.all(48),
                        maxZoom: 17)
                    : null,
                onMapReady: () => _ready = true,
                interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              ),
              children: [
                OsmMap.tileLayer(),
                if (route != null && route.points.length >= 2)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: route.points,
                      strokeWidth: 5,
                      color: route.isFallback
                          ? AppColors.textSecondary.withValues(alpha: 0.8)
                          : AppColors.info,
                      pattern: route.isFallback
                          ? StrokePattern.dashed(segments: const [10, 8])
                          : const StrokePattern.solid(),
                    ),
                  ]),
                MarkerLayer(markers: [
                  if (widget.hospital != null)
                    Marker(
                      point: widget.hospital!,
                      width: 44,
                      height: 44,
                      alignment: Alignment.topCenter,
                      child: const Tooltip(
                        message: 'Hospital',
                        child: MapPin(
                            color: AppColors.primaryRed,
                            icon: Icons.local_hospital),
                      ),
                    ),
                ]),
                if (donor != null)
                  // Animates from the current marker position to each new fix.
                  TweenAnimationBuilder<LatLng>(
                    tween: LatLngTween(begin: donor, end: donor),
                    duration: const Duration(milliseconds: 1200),
                    curve: Curves.easeInOut,
                    builder: (context, p, _) => MarkerLayer(markers: [
                      Marker(
                        point: p,
                        width: 44,
                        height: 44,
                        child: _DonorDot(label: widget.donorLabel),
                      ),
                    ]),
                  ),
                OsmMap.attribution(),
              ],
            ),
            Positioned(
              right: 8,
              top: 8,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                shape: const CircleBorder(),
                elevation: 2,
                child: IconButton(
                  tooltip: 'Show donor and hospital',
                  icon: const Icon(Icons.center_focus_strong, size: 20),
                  onPressed: _fit,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DonorDot extends StatelessWidget {
  const _DonorDot({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label.isEmpty ? 'Donor' : label,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.info,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
        ),
        child: const Icon(Icons.directions_car, color: Colors.white, size: 22),
      ),
    );
  }
}

/// Map + "Arrives in ~X min · Y km" + last-updated / stale warning.
/// Routes via [RouteTracker] (OSRM, throttled, straight-line fallback).
class LiveRouteView extends StatefulWidget {
  const LiveRouteView({
    super.key,
    required this.hospital,
    required this.donor,
    this.updatedAt,
    this.donorLabel = '',
    this.showFreshness = true,
    this.mapHeight = 240,
  });

  final LatLng? hospital;
  final LatLng? donor;

  /// When the donor position was recorded (null = unknown).
  final DateTime? updatedAt;
  final String donorLabel;

  /// Show "Updated … ago" and the stale warning (requester view).
  final bool showFreshness;
  final double mapHeight;

  @override
  State<LiveRouteView> createState() => _LiveRouteViewState();
}

class _LiveRouteViewState extends State<LiveRouteView> {
  late final RouteTracker _tracker = RouteTracker(sharedRouteService);
  RouteResult? _route;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _reroute();
    // Refresh "Updated x ago" / stale state.
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant LiveRouteView old) {
    super.didUpdateWidget(old);
    if (old.donor != widget.donor || old.hospital != widget.hospital) _reroute();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _reroute() async {
    final from = widget.donor, to = widget.hospital;
    if (from == null || to == null) return;
    final r = await _tracker.update(from, to);
    if (mounted && !identical(r, _route)) setState(() => _route = r);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final stale = TrackingFormat.isStale(widget.updatedAt, now);
    final route = _route;
    final muted = Theme.of(context)
        .textTheme
        .bodySmall
        ?.copyWith(color: AppColors.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LiveTrackingMap(
          hospital: widget.hospital,
          donor: widget.donor,
          route: route,
          donorLabel: widget.donorLabel,
          height: widget.mapHeight,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(route?.hasEta == true ? Icons.schedule : Icons.straighten,
                size: 18, color: AppColors.info),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                widget.hospital == null
                    ? 'Hospital location not set · ETA unavailable'
                    : widget.donor == null
                        ? 'Waiting for the first location…'
                        : route == null
                            ? 'Calculating route…'
                            : TrackingFormat.eta(route),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (widget.showFreshness && widget.donor != null) ...[
          const SizedBox(height: 4),
          Text(TrackingFormat.lastUpdated(widget.updatedAt, now), style: muted),
          if (stale)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      size: 16, color: AppColors.warning),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Location may be out of date: no update for over 2 minutes '
                      '(weak signal or the donor\'s phone is offline).',
                      style: muted?.copyWith(color: AppColors.warning),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 4),
        Text(
          'Route and ETA from the public OSRM service (no uptime guarantee); '
          'times are estimates.',
          style: muted?.copyWith(fontSize: 11),
        ),
      ],
    );
  }
}
