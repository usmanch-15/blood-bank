import '../../utils/feedback.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../services/geo_location_service.dart';
import '../../services/workflow_service.dart';
import '../../widgets/report_misuse_button.dart';
import '../requests/request_tracking_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../constants/app_constants.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/animated_count_chip.dart';
import '../../widgets/premium_ui.dart';
import '../../widgets/premium_states.dart';
import '../communication/chat_screen.dart';
import '../communication/voice_call_screen.dart';

/// List and map render the same server-filtered, consented donor results.
class NearbyDonorsMapScreen extends StatefulWidget {
  final String? bloodGroup, requestId;
  final int? unitsNeeded;
  final bool listInitially;
  const NearbyDonorsMapScreen({
    super.key,
    this.bloodGroup,
    this.requestId,
    this.unitsNeeded,
    this.listInitially = false,
  });
  @override
  State<NearbyDonorsMapScreen> createState() => _NearbyDonorsMapScreenState();
}

class _NearbyDonorsMapScreenState extends State<NearbyDonorsMapScreen> {
  List<DonorWithDistance> _donors = [];
  List<Map<String, dynamic>> _requestDonors = [];
  LatLng? _center;
  String? _error, _group, _statusError;
  String _search = '';
  double _radius = 5;
  final _map = MapController();
  Timer? _statusTimer;
  static const _radii = [5.0, 10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0];

  void _fitRange() {
    if (_center == null || _list || _loading) return;
    const distance = Distance();
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints([
          distance.offset(_center!, _radius * 1000, 0),
          distance.offset(_center!, _radius * 1000, 90),
          distance.offset(_center!, _radius * 1000, 180),
          distance.offset(_center!, _radius * 1000, 270),
        ]),
        padding: const EdgeInsets.all(24),
      ),
    );
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _map.dispose();
    super.dispose();
  }

  bool _loading = true, _sending = false, _list = false;
  bool _statusLoading = true;
  final Set<String> _notReady = <String>{};
  String? _cursor;
  bool _loadingMore = false;
  int _loadVersion = 0;
  @override
  void initState() {
    super.initState();
    _group = widget.bloodGroup;
    _list = widget.listInitially;
    _loadNotReady();
    _load();
    if (widget.requestId != null) {
      _loadRequestDonors();
      _statusTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => _loadRequestDonors(),
      );
    }
  }

  Future<void> _loadNotReady() async {
    final id = widget.requestId;
    if (id == null) return;
    try {
      final snap =
          await FirebaseFirestore.instance
              .collection('blood_requests')
              .doc(id)
              .collection('notReadyDonors')
              .get();
      if (mounted) setState(() => _notReady.addAll(snap.docs.map((d) => d.id)));
    } catch (_) {}
  }

  Future<void> _loadRequestDonors() async {
    final requestId = widget.requestId;
    if (requestId == null) return;
    try {
      final result = await WorkflowService.call('getRequestDonorStatuses', {
        'requestId': requestId,
      });
      if (!mounted) return;
      setState(() {
        _requestDonors =
            (result['donors'] as List? ?? const [])
                .whereType<Map>()
                .map((entry) => Map<String, dynamic>.from(entry))
                .toList();
        _statusError = null;
        _statusLoading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _statusError = AppFeedback.message(error);
          _statusLoading = false;
        });
      }
    }
  }

  Future<void> _load({bool append = false}) async {
    if (append) setState(() => _loadingMore = true);
    final version = ++_loadVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      LatLng center;
      if (widget.requestId != null) {
        final r = await WorkflowService.request(widget.requestId!);
        if (r['latitude'] == null) {
          throw StateError(
            'The meeting point is private. Open request tracking after acceptance.',
          );
        }
        center = LatLng(
          (r['latitude'] as num).toDouble(),
          (r['longitude'] as num).toDouble(),
        );
      } else {
        final p = await GeoLocationService().getCurrentLocation();
        center = LatLng(p.latitude, p.longitude);
      }
      final page = await GeoLocationService().findCompatibleDonorsPage(
        receiverLat: center.latitude,
        receiverLng: center.longitude,
        bloodGroup: _group,
        maxRadiusKm: _radius,
        cursor: append ? _cursor : null,
      );
      if (mounted && version == _loadVersion) {
        setState(() {
          _donors = append ? [..._donors, ...page.donors] : page.donors;
          _cursor = page.cursor;
          _center = center;
        });
      }
    } catch (e) {
      if (mounted && version == _loadVersion) {
        setState(() => _error = AppFeedback.message(e));
        if (e.toString().toLowerCase().contains('permission')) {
          showPermissionDeniedSheet(context, 'Location');
        }
      }
    } finally {
      if (mounted && version == _loadVersion) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
        if (!_list) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _fitRange();
          });
        }
      }
    }
  }

  Future<void> _notify(List<DonorWithDistance> targets) async {
    if (widget.requestId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).createRequestBeforeNotify),
        ),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      final result = await WorkflowService.call('notifyRequest', {
        'requestId': widget.requestId,
        'radiusKm': _radius,
        'userIds': targets.map((d) => d.donor.uid).toList(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context).donorsQueued(
                result['count'] as int,
                (result['remaining'] as num?)?.toInt() ?? 0,
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(e))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _statusLabel(BuildContext context, String status) => switch (status) {
    'accepted' => dashboardText(context, 'Accepted', 'قبول کیا'),
    'declined' => dashboardText(context, 'Declined', 'انکار کیا'),
    'no-response' => dashboardText(context, 'No response', 'جواب نہیں آیا'),
    _ => dashboardText(context, 'Notified', 'اطلاع دی گئی'),
  };

  Color _statusColor(BuildContext context, String status) => switch (status) {
    'accepted' => Theme.of(context).colorScheme.tertiary,
    'declined' => Theme.of(context).colorScheme.error,
    'no-response' => Theme.of(context).colorScheme.outline,
    _ => Theme.of(context).colorScheme.primary,
  };

  Widget _requestDonorRow(Map<String, dynamic> donor) => ListTile(
    leading: Icon(
      Icons.person_pin_circle,
      color: _statusColor(context, '${donor['status']}'),
    ),
    title: Text(
      '${donor['firstName'] ?? 'Donor'} • ${donor['bloodGroup'] ?? ''}',
    ),
    subtitle: Text(
      '${donor['city']?.toString().isNotEmpty == true ? donor['city'] : dashboardText(context, 'City not shared', 'شہر شیئر نہیں کیا گیا')}'
      '${donor['distanceKm'] is num ? ' · ${donor['distanceKm']} km' : ''}',
    ),
    trailing: Chip(
      label: Text(_statusLabel(context, '${donor['status']}')),
      visualDensity: VisualDensity.compact,
    ),
    onTap: () => _showRequestDonor(donor),
  );

  Future<void> _showRequestDonor(Map<String, dynamic> donor) async {
    final accepted = donor['status'] == 'accepted';
    final canRemind = {'notified', 'no-response'}.contains(donor['status']);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder:
          (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${donor['firstName'] ?? 'Donor'} • ${donor['bloodGroup'] ?? ''}',
                    style: Theme.of(sheetContext).textTheme.titleLarge,
                  ),
                  Text(
                    '${donor['city']?.toString().isNotEmpty == true ? donor['city'] : dashboardText(sheetContext, 'City not shared', 'شہر شیئر نہیں کیا گیا')} · ${_statusLabel(sheetContext, '${donor['status']}')}',
                  ),
                  const SizedBox(height: 16),
                  if (!accepted)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        dashboardText(
                          sheetContext,
                          'Waiting for the donor to accept.',
                          'عطیہ دہندہ کی رضامندی کا انتظار ہے۔',
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              accepted
                                  ? () {
                                    Navigator.pop(sheetContext);
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder:
                                            (_) => ChatScreen(
                                              conversationId:
                                                  '${widget.requestId}_${donor['id']}',
                                              title:
                                                  '${donor['firstName'] ?? 'Donor'} • ${donor['bloodGroup'] ?? ''}',
                                            ),
                                      ),
                                    );
                                  }
                                  : null,
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: Text(
                            dashboardText(sheetContext, 'Chat', 'چیٹ'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed:
                              accepted
                                  ? () {
                                    Navigator.pop(sheetContext);
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder:
                                            (_) => VoiceCallScreen(
                                              requestId: widget.requestId!,
                                              calleeId: donor['id'] as String,
                                            ),
                                      ),
                                    );
                                  }
                                  : null,
                          icon: const Icon(Icons.call_outlined),
                          label: Text(
                            dashboardText(sheetContext, 'Call', 'کال'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!accepted)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        dashboardText(
                          sheetContext,
                          'Chat and calls are available after acceptance.',
                          'چیٹ اور کال رضامندی کے بعد دستیاب ہیں۔',
                        ),
                        style: Theme.of(sheetContext).textTheme.bodySmall,
                      ),
                    ),
                  if (canRemind)
                    SizedBox(
                      width: double.infinity,
                      child: TextButton.icon(
                        onPressed:
                            _sending
                                ? null
                                : () async {
                                  setState(() => _sending = true);
                                  try {
                                    await WorkflowService.call(
                                      'remindRequestDonor',
                                      {
                                        'requestId': widget.requestId,
                                        'donorId': donor['id'],
                                      },
                                    );
                                    if (mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            dashboardText(
                                              context,
                                              'Reminder sent.',
                                              'یاددہانی بھیج دی گئی۔',
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    if (sheetContext.mounted) {
                                      Navigator.pop(sheetContext);
                                    }
                                  } catch (error) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            AppFeedback.message(error),
                                          ),
                                        ),
                                      );
                                    }
                                  } finally {
                                    if (mounted) {
                                      setState(() => _sending = false);
                                    }
                                  }
                                },
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: Text(
                          dashboardText(
                            sheetContext,
                            'Send reminder',
                            'یاددہانی بھیجیں',
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
    );
  }

  Widget _requestStatusView() {
    final accepted =
        _requestDonors.where((d) => d['status'] == 'accepted').length;
    final declined =
        _requestDonors.where((d) => d['status'] == 'declined').length;
    final hidden = _requestDonors.where((d) => d['latitude'] == null).toList();
    final pinned =
        _requestDonors
            .where((d) => d['latitude'] is num && d['longitude'] is num)
            .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              AnimatedCountChip(
                label: dashboardText(context, 'Notified', 'اطلاع دی گئی'),
                count: _requestDonors.length,
              ),
              AnimatedCountChip(
                label: dashboardText(context, 'Accepted', 'قبول کیا'),
                count: accepted,
              ),
              AnimatedCountChip(
                label: dashboardText(context, 'Declined', 'انکار کیا'),
                count: declined,
              ),
            ],
          ),
        ),
        if (_statusError != null)
          MaterialBanner(
            content: Text(_statusError!),
            actions: [
              TextButton(
                onPressed: _loadRequestDonors,
                child: Text(
                  dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
                ),
              ),
            ],
          ),
        Expanded(
          child:
              _requestDonors.isEmpty
                  ? Center(
                    child:
                        _statusLoading
                            ? const CircularProgressIndicator()
                            : _statusError != null
                            ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_statusError!),
                                TextButton(
                                  onPressed: _loadRequestDonors,
                                  child: Text(
                                    dashboardText(
                                      context,
                                      'Retry',
                                      'دوبارہ کوشش کریں',
                                    ),
                                  ),
                                ),
                              ],
                            )
                            : Text(
                              dashboardText(
                                context,
                                'No donors have been notified yet.',
                                'ابھی تک کسی عطیہ دہندہ کو اطلاع نہیں دی گئی۔',
                              ),
                            ),
                  )
                  : _list
                  ? ListView.builder(
                    itemCount: _requestDonors.length,
                    itemBuilder:
                        (_, index) => _requestDonorRow(_requestDonors[index]),
                  )
                  : Column(
                    children: [
                      Expanded(
                        child: FlutterMap(
                          mapController: _map,
                          options: MapOptions(
                            initialCenter: _center!,
                            initialZoom: 10,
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
                                  point: _center!,
                                  child: const Icon(
                                    Icons.local_hospital,
                                    color: Colors.red,
                                  ),
                                ),
                                ...pinned.map(
                                  (donor) => Marker(
                                    point: LatLng(
                                      (donor['latitude'] as num).toDouble(),
                                      (donor['longitude'] as num).toDouble(),
                                    ),
                                    child: Tooltip(
                                      message:
                                          '${donor['firstName'] ?? 'Donor'} • ${_statusLabel(context, '${donor['status']}')}',
                                      child: InkWell(
                                        onTap: () => _showRequestDonor(donor),
                                        borderRadius: BorderRadius.circular(12),
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            minWidth: 48,
                                            minHeight: 48,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.person_pin_circle,
                                                color: _statusColor(
                                                  context,
                                                  '${donor['status']}',
                                                ),
                                                size: 38,
                                              ),
                                              DecoratedBox(
                                                decoration: BoxDecoration(
                                                  color:
                                                      Theme.of(
                                                        context,
                                                      ).colorScheme.surface,
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color: _statusColor(
                                                      context,
                                                      '${donor['status']}',
                                                    ),
                                                  ),
                                                ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  child: Text(
                                                    _statusLabel(
                                                      context,
                                                      '${donor['status']}',
                                                    ),
                                                    style:
                                                        Theme.of(
                                                          context,
                                                        ).textTheme.labelSmall,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SimpleAttributionWidget(
                              source: Text('OpenStreetMap contributors'),
                            ),
                          ],
                        ),
                      ),
                      if (hidden.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            dashboardText(
                              context,
                              'Notified, location hidden: ${hidden.length}',
                              'اطلاع دی گئی، مقام پوشیدہ: ${hidden.length}',
                            ),
                          ),
                        ),
                      if (hidden.isNotEmpty)
                        SizedBox(
                          height: 160,
                          child: ListView.builder(
                            itemCount: hidden.length,
                            itemBuilder:
                                (_, index) => _requestDonorRow(hidden[index]),
                          ),
                        ),
                    ],
                  ),
        ),
      ],
    );
  }

  Widget _card(DonorWithDistance d) => PremiumCard(
    child: ListTile(
      leading: CircleAvatar(
        backgroundImage:
            (d.donor.profileImageUrl?.isNotEmpty ?? false)
                ? NetworkImage(d.donor.profileImageUrl!)
                : null,
        child:
            (d.donor.profileImageUrl?.isNotEmpty ?? false)
                ? null
                : Text(d.donor.bloodGroup ?? ''),
      ),
      title: Text(d.donor.name),
      subtitle: Text(
        AppLocalizations.of(
          context,
        ).donorApproximateDistance(d.distanceKm.toStringAsFixed(1)),
      ),
      isThreeLine: true,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.requestId != null)
            PopupMenuButton<String>(
              onSelected: (action) {
                if (action == 'notify') _notify([d]);
              },
              itemBuilder:
                  (_) => [
                    PopupMenuItem(
                      value: 'notify',
                      child: Text(AppLocalizations.of(context).sendRequest),
                    ),
                  ],
            ),
          ReportMisuseButton(
            targetUserId: d.donor.uid,
            targetRequestId: widget.requestId,
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final visible =
        _donors
            .where(
              (d) =>
                  !_notReady.contains(d.donor.uid) &&
                  d.distanceKm <= _radius &&
                  d.donor.name.toLowerCase().contains(_search.toLowerCase()),
            )
            .toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.requestId == null
              ? AppLocalizations.of(context).findNearbyDonors
              : dashboardText(
                context,
                'Notified donors',
                'اطلاع دیے گئے عطیہ دہندگان',
              ),
        ),
        actions: [
          IconButton(
            onPressed: () => setState(() => _list = !_list),
            tooltip:
                _list
                    ? AppLocalizations.of(context).mapViewLabel
                    : AppLocalizations.of(context).listViewLabel,
            icon: Icon(_list ? Icons.map : Icons.list),
          ),
          IconButton(
            onPressed: _load,
            tooltip: AppLocalizations.of(context).refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body:
          _loading
              ? const PremiumLoading(rows: 3)
              : _error != null
              ? PremiumErrorState(onRetry: _load, message: _error)
              : widget.requestId != null
              ? _requestStatusView()
              : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        TextField(
                          decoration: InputDecoration(
                            labelText:
                                AppLocalizations.of(context).searchDonorName,
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (v) => setState(() => _search = v),
                        ),
                        if (widget.bloodGroup == null)
                          DropdownButton<String>(
                            value: _group,
                            hint: Text(
                              AppLocalizations.of(context).anyBloodGroup,
                            ),
                            isExpanded: true,
                            items:
                                AppConstants.bloodGroups
                                    .map(
                                      (g) => DropdownMenuItem(
                                        value: g,
                                        child: Text(
                                          AppLocalizations.of(
                                            context,
                                          ).compatibleWith(g),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (g) {
                              setState(() => _group = g);
                              _load();
                            },
                          ),
                        Text(
                          AppLocalizations.of(
                            context,
                          ).donorCountWithin(visible.length, _radius.round()),
                        ),
                        Text(
                          AppLocalizations.of(context).matchingMedicalNote,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        Slider(
                          value: _radius,
                          min: 5,
                          max: 1000,
                          divisions: 995,
                          label: '${_radius.round()} km',
                          onChanged: (v) => setState(() => _radius = v),
                          onChangeEnd: (_) => _load(),
                        ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final radius in _radii)
                                Padding(
                                  padding: const EdgeInsets.only(right: 6),
                                  child: ChoiceChip(
                                    label: Text('${radius.round()} km'),
                                    selected: _radius == radius,
                                    onSelected: (_) {
                                      setState(() => _radius = radius);
                                      _load();
                                    },
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child:
                        _list
                            ? ListView(
                              children: [
                                if (visible.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      AppLocalizations.of(
                                        context,
                                      ).noCompatibleDonors,
                                    ),
                                  ),
                                if (visible.isNotEmpty) ...visible.map(_card),
                                if (_cursor != null)
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: OutlinedButton(
                                      onPressed:
                                          _loadingMore
                                              ? null
                                              : () => _load(append: true),
                                      child: Text(
                                        _loadingMore
                                            ? 'Loading…'
                                            : 'Load more donors',
                                      ),
                                    ),
                                  ),
                              ],
                            )
                            : FlutterMap(
                              mapController: _map,
                              options: MapOptions(
                                initialCenter: _center!,
                                initialZoom: 11,
                                onMapReady: _fitRange,
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.usmanch.bloodbank',
                                ),
                                CircleLayer(
                                  circles: [
                                    CircleMarker(
                                      point: _center!,
                                      radius: _radius * 1000,
                                      useRadiusInMeter: true,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withValues(alpha: 0.08),
                                      borderColor:
                                          Theme.of(context).colorScheme.primary,
                                      borderStrokeWidth: 2,
                                    ),
                                  ],
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: _center!,
                                      child: const Icon(
                                        Icons.local_hospital,
                                        color: Colors.red,
                                      ),
                                    ),
                                    ...visible.map(
                                      (d) => Marker(
                                        point: LatLng(
                                          d.donor.latitude!,
                                          d.donor.longitude!,
                                        ),
                                        child: IconButton(
                                          tooltip: d.donor.name,
                                          icon: const Icon(
                                            Icons.person_pin_circle,
                                            color: Colors.red,
                                          ),
                                          onPressed:
                                              () => showModalBottomSheet(
                                                context: context,
                                                builder:
                                                    (_) => SafeArea(
                                                      child: _card(d),
                                                    ),
                                              ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SimpleAttributionWidget(
                                  source: Text('OpenStreetMap contributors'),
                                ),
                              ],
                            ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Wrap(
                        spacing: 12,
                        children: [
                          if (_cursor != null)
                            OutlinedButton(
                              onPressed:
                                  _loadingMore
                                      ? null
                                      : () => _load(append: true),
                              child: Text(
                                _loadingMore ? 'Loading…' : 'Load more donors',
                              ),
                            ),
                          if (widget.requestId != null)
                            OutlinedButton(
                              onPressed:
                                  () => Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder:
                                          (_) => RequestTrackingScreen(
                                            requestId: widget.requestId!,
                                          ),
                                    ),
                                  ),
                              child: Text(
                                AppLocalizations.of(context).trackRequest,
                              ),
                            ),
                          FilledButton(
                            onPressed:
                                _sending || visible.isEmpty
                                    ? null
                                    : () => _notify(visible),
                            child: Text(
                              _sending
                                  ? AppLocalizations.of(context).queuing
                                  : AppLocalizations.of(
                                    context,
                                  ).notifyMatchingDonors,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
    );
  }
}
