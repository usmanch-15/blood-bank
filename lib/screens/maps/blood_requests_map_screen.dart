import '../../utils/feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../models/user_model.dart';
import '../../services/workflow_service.dart';
import '../requests/request_tracking_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';

class BloodRequestsMapScreen extends StatefulWidget {
  const BloodRequestsMapScreen({super.key});
  @override
  State<BloodRequestsMapScreen> createState() => _BloodRequestsMapScreenState();
}

class _BloodRequestsMapScreenState extends State<BloodRequestsMapScreen> {
  final _map = MapController();
  final _requests = <Map<String, dynamic>>[];
  String? _error;
  bool _loading = true;
  double _radius = 5;
  String? _cursor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await WorkflowService.call('discoverRequests', {
        'radiusKm': _radius,
        if (more) 'cursor': _cursor,
      });
      final items =
          (page['items'] as List? ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) {
                final lat = UserModel.parseCoordinate(e['latitude']);
                final lng = UserModel.parseCoordinate(e['longitude']);
                if (lat == null ||
                    lng == null ||
                    lat.abs() > 90 ||
                    lng.abs() > 180) {
                  return false;
                }
                e['latitude'] = lat;
                e['longitude'] = lng;
                return true;
              })
              .toList();
      if (mounted) {
        setState(() {
          if (!more) _requests.clear();
          _requests.addAll(items);
          _cursor = page['cursor'] as String?;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = AppFeedback.message(e);
          _loading = false;
        });
      }
    }
  }

  void _preview(Map<String, dynamic> request) {
    showModalBottomSheet<void>(
      context: context,
      builder:
          (_) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${request['bloodGroup']} blood needed',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${request['urgency']} • ${request['remainingUnits'] ?? request['quantity']} unit(s) • ${request['distanceKm'] is num ? (request['distanceKm'] as num).toStringAsFixed(1) : '?'} km',
                  ),
                  Text(
                    (request['hospitalName'] ?? '').toString().trim().isEmpty
                        ? 'Hospital not specified'
                        : request['hospitalName'].toString(),
                  ),
                  Text(
                    'Hospital address: ${(request['hospitalAddress'] ?? '').toString().trim().isEmpty ? 'Not provided' : request['hospitalAddress']}',
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => RequestTrackingScreen(
                                requestId: request['id'] as String,
                              ),
                        ),
                      );
                    },
                    child: Text(AppLocalizations.of(context).viewRequest),
                  ),
                ],
              ),
            ),
          ),
    );
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).bloodRequests)),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: PremiumLoading(rows: 3),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).bloodRequests)),
        body: PremiumErrorState(onRetry: _load, message: _error),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).bloodRequests),
        actions: [
          IconButton(
            onPressed: _load,
            tooltip: AppLocalizations.of(context).refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: GlassSurface(
              borderRadius: BorderRadius.circular(16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Text(
                    AppLocalizations.of(context).radius,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: _radius,
                      min: 5,
                      max: 1000,
                      divisions: 995,
                      label: '${_radius.round()} km',
                      onChanged: (v) => setState(() => _radius = v),
                      onChangeEnd: (_) => _load(),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_requests.length}',
                      style: TextStyle(
                        color: c.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_cursor != null)
            TextButton(
              onPressed: () => _load(more: true),
              child: Text(AppLocalizations.of(context).loadMore),
            ),
          Expanded(
            child:
                _requests.isEmpty
                    ? PremiumEmptyState(
                      icon: Icons.travel_explore_outlined,
                      title: AppLocalizations.of(context).noCompatibleRequests,
                    )
                    : Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: FlutterMap(
                          mapController: _map,
                          options: const MapOptions(
                            initialCenter: LatLng(30.3753, 69.3451),
                            initialZoom: 6,
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.usmanch.bloodbank',
                            ),
                            MarkerLayer(
                              markers:
                                  _requests
                                      .map(
                                        (request) => Marker(
                                          point: LatLng(
                                            (request['latitude'] as num)
                                                .toDouble(),
                                            (request['longitude'] as num)
                                                .toDouble(),
                                          ),
                                          width: 50,
                                          height: 50,
                                          child: GestureDetector(
                                            onTap: () => _preview(request),
                                            child: Container(
                                              decoration: BoxDecoration(
                                                color: c.primary,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: Colors.white,
                                                  width: 2,
                                                ),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(alpha: 0.25),
                                                    blurRadius: 6,
                                                  ),
                                                ],
                                              ),
                                              child: Center(
                                                child: Text(
                                                  '${request['bloodGroup'] ?? '•'}',
                                                  textDirection:
                                                      TextDirection.ltr,
                                                  style: TextStyle(
                                                    color: c.onPrimary,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                            ),
                            const SimpleAttributionWidget(
                              source: Text('OpenStreetMap contributors'),
                            ),
                            PositionedDirectional(
                              top: 8,
                              end: 8,
                              child: GlassSurface(
                                borderRadius: BorderRadius.circular(12),
                                child: IconButton(
                                  tooltip: dashboardText(
                                    context,
                                    'Reset view',
                                    'نقشہ ری سیٹ کریں',
                                  ),
                                  onPressed:
                                      () => _map.move(
                                        const LatLng(30.3753, 69.3451),
                                        6,
                                      ),
                                  icon: Icon(
                                    Icons.my_location_rounded,
                                    color: c.primary,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
          ),
        ],
      ),
    );
  }
}
