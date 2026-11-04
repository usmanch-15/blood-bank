import '../../utils/feedback.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../services/workflow_service.dart';
import '../requests/request_tracking_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/responsive_page_content.dart';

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

  String _urgencyLabel(String urgency) => switch (urgency.toLowerCase()) {
    'critical' || 'life_threatening' => dashboardText(
      context,
      'Critical',
      'انتہائی فوری',
    ),
    'urgent' => dashboardText(context, 'Urgent', 'فوری'),
    _ => dashboardText(context, 'Normal', 'معمول'),
  };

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
          (page['items'] as List)
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => e['latitude'] is num && e['longitude'] is num)
              .toList();
      if (mounted) {
        setState(() {
          if (!more) _requests.clear();
          _requests.addAll(items);
          _cursor = page['cursor'] as String?;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = dashboardText(
            context,
            AppFeedback.message(e),
            AppLocalizations.of(context).operationFailed,
          );
          _loading = false;
        });
      }
    }
  }

  Future<void> _preview(Map<String, dynamic> request) async {
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    dashboardText(
                      sheetContext,
                      '${request['bloodGroup']} blood needed',
                      'درکار خون: ${request['bloodGroup']}',
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    dashboardText(
                      sheetContext,
                      '${_urgencyLabel('${request['urgency']}')} • ${request['remainingUnits'] ?? request['quantity']} unit(s) • ${request['distanceKm'] is num ? (request['distanceKm'] as num).toStringAsFixed(1) : '?'} km',
                      '${_urgencyLabel('${request['urgency']}')} • ${request['remainingUnits'] ?? request['quantity']} یونٹ • ${request['distanceKm'] is num ? (request['distanceKm'] as num).toStringAsFixed(1) : '?'} کلومیٹر',
                    ),
                  ),
                  Text(
                    (request['hospitalName'] ?? '').toString().trim().isEmpty
                        ? dashboardText(
                          sheetContext,
                          'Hospital not specified',
                          'ہسپتال درج نہیں',
                        )
                        : request['hospitalName'].toString(),
                  ),
                  Text(
                    dashboardText(
                      sheetContext,
                      'Hospital address: ${(request['hospitalAddress'] ?? '').toString().trim().isEmpty ? 'Not provided' : request['hospitalAddress']}',
                      'ہسپتال کا پتہ: ${(request['hospitalAddress'] ?? '').toString().trim().isEmpty ? 'فراہم نہیں کیا گیا' : request['hospitalAddress']}',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: () async {
                      await AppFeedback.confirmationHaptic();
                      if (!mounted || !sheetContext.mounted) return;
                      Navigator.pop(sheetContext);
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
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).bloodRequests)),
        body: ResponsivePageContent(
          maxWidth: 1120,
          child: const Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).bloodRequests)),
        body: ResponsivePageContent(
          maxWidth: 1120,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  TextButton(
                    onPressed: _loading ? null : _load,
                    child: Text(AppLocalizations.of(context).retry),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).bloodRequests),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: AppLocalizations.of(context).retry,
          ),
        ],
      ),
      body: ResponsivePageContent(
        maxWidth: 1120,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: [
                  Text(AppLocalizations.of(context).radius),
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
                  Text(
                    dashboardText(
                      context,
                      '${_requests.length} requests',
                      '${_requests.length} درخواستیں',
                    ),
                  ),
                ],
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
                      ? Center(
                        child: Text(
                          AppLocalizations.of(context).noCompatibleRequests,
                        ),
                      )
                      : FlutterMap(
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
                                        width: 56,
                                        height: 56,
                                        child: GestureDetector(
                                          onTap: () => _preview(request),
                                          child: const Icon(
                                            Icons.bloodtype,
                                            color: AppColors.primaryRed,
                                            size: 42,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                          ),
                          const SimpleAttributionWidget(
                            source: Text('OpenStreetMap contributors'),
                          ),
                        ],
                      ),
            ),
          ],
        ),
      ),
    );
  }
}
