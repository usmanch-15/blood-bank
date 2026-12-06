import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../constants/app_colors.dart';
import '../../../l10n/app_localizations.dart';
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
      _controller.fitCamera(
        CameraFit.coordinates(
          coordinates: pts,
          padding: const EdgeInsets.all(48),
          maxZoom: 17,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pts = _points;
    final donor = widget.donor;
    final route = widget.route;
    final l = context.l10n;
    // Maps stay left-to-right (tiles, attribution, controls) in Urdu too.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ClipRRect(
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
                          maxZoom: 17,
                        )
                      : null,
                  onMapReady: () => _ready = true,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  OsmMap.tileLayer(),
                  if (route != null && route.points.length >= 2)
                    PolylineLayer(
                      polylines: [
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
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (widget.hospital != null)
                        Marker(
                          point: widget.hospital!,
                          width: 44,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: Tooltip(
                            message: l.t('tracking.hospital'),
                            child: const MapPin(
                              color: AppColors.primaryRed,
                              icon: Icons.local_hospital,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (donor != null)
                    // Animates from the current marker position to each new fix.
                    TweenAnimationBuilder<LatLng>(
                      tween: LatLngTween(begin: donor, end: donor),
                      duration: const Duration(milliseconds: 1200),
                      curve: Curves.easeInOut,
                      builder: (context, p, _) => MarkerLayer(
                        markers: [
                          Marker(
                            point: p,
                            width: 44,
                            height: 44,
                            child: _DonorDot(
                              label: widget.donorLabel.isEmpty
                                  ? l.t('tracking.donorFallback')
                                  : widget.donorLabel,
                            ),
                          ),
                        ],
                      ),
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
                    tooltip: l.t('live.fit'),
                    icon: const Icon(Icons.center_focus_strong, size: 20),
                    onPressed: _fit,
                  ),
                ),
              ),
            ],
          ),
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
      message: label,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.info,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
        ),
        child: Icon(
          Icons.directions_car,
          color: Colors.white,
          size: 22,
          semanticLabel: label,
        ),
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
    if (old.donor != widget.donor || old.hospital != widget.hospital) {
      _reroute();
    }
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
    final l = context.l10n;
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final warn = AppColors.readableOn(
      AppColors.warning,
      Theme.of(context).brightness,
    );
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
            Icon(
              route?.hasEta == true ? Icons.schedule : Icons.straighten,
              size: 18,
              color: AppColors.info,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                widget.hospital == null
                    ? l.t('live.noHospital')
                    : widget.donor == null
                    ? l.t('live.waitingFirst')
                    : route == null
                    ? l.t('live.calculating')
                    : _eta(l, route),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
        if (widget.showFreshness && widget.donor != null) ...[
          const SizedBox(height: 4),
          Text(_lastUpdated(l, widget.updatedAt, now), style: muted),
          if (stale)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 4),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, size: 16, color: warn),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      l.t('live.stale'),
                      style: muted?.copyWith(color: warn),
                    ),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 4),
        Text(l.t('live.osrmNote'), style: muted?.copyWith(fontSize: 11)),
      ],
    );
  }

  // Localised forms of TrackingFormat (same English text).
  static String _distance(AppLocalizations l, double km) {
    if (km < 1) {
      final m = (km * 1000 / 10).round() * 10;
      return l.t('live.unit.m', {'n': m < 10 ? 10 : m});
    }
    return l.t('live.unit.km', {'n': km.toStringAsFixed(km < 10 ? 1 : 0)});
  }

  static String _duration(AppLocalizations l, Duration d) {
    final mins = (d.inSeconds / 60).ceil().clamp(1, 100000);
    if (mins < 60) return l.t('live.unit.min', {'n': mins});
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0
        ? l.t('live.unit.h', {'n': h})
        : l.t('live.unit.hMin', {'h': h, 'm': m});
  }

  static String _eta(AppLocalizations l, RouteResult r) {
    final d = r.duration;
    if (d == null || r.isFallback) {
      return l.t('live.etaFallback', {'distance': _distance(l, r.distanceKm)});
    }
    return l.t('live.eta', {
      'duration': _duration(l, d),
      'distance': _distance(l, r.distanceKm),
    });
  }

  static String _lastUpdated(AppLocalizations l, DateTime? at, DateTime now) {
    if (at == null) return l.t('live.waitingFirstShort');
    final s = now.difference(at).inSeconds;
    if (s < 10) return l.t('live.updatedNow');
    if (s < 60) return l.t('live.updatedSec', {'n': s});
    final m = s ~/ 60;
    if (m < 60) return l.t('live.updatedMin', {'n': m});
    return l.t('live.updatedHour', {'n': m ~/ 60});
  }
}
