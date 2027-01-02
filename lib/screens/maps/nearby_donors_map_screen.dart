import 'dart:async';

import '../../utils/feedback.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../models/user_model.dart';
import '../../services/geo_location_service.dart';
import '../../services/workflow_service.dart';
import '../../widgets/report_misuse_button.dart';
import '../requests/request_tracking_screen.dart';
import '../communication/chat_screen.dart';
import '../communication/voice_call_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../constants/app_constants.dart';
import '../../constants/app_spacing.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_ui.dart';
import '../../widgets/premium_states.dart';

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
  LatLng? _center;
  String? _error, _group;
  String _search = '';
  double _radius = 100;
  final _map = MapController();
  Timer? _searchDebounce;
  static const _radii = [5.0, 10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0];

  bool _hasValidCoordinates(DonorWithDistance d) {
    final lat = d.donor.latitude;
    final lng = d.donor.longitude;
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  void _fitRange() {
    if (_center == null || _list || _loading) return;
    try {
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
    } catch (_) {
      // Map camera controller may not be ready or bounds may be degenerate.
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _map.dispose();
    super.dispose();
  }

  bool _loading = true, _sending = false, _list = false;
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
  }

  Future<void> _loadNotReady() async {
    final id = widget.requestId;
    if (id == null) return;
    try {
      final snap = await FirebaseFirestore.instance.collection('blood_requests').doc(id).collection('notReadyDonors').get();
      if (mounted) setState(() => _notReady.addAll(snap.docs.map((d) => d.id)));
    } catch (_) {}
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
        final lat = UserModel.parseCoordinate(r['latitude']);
        final lng = UserModel.parseCoordinate(r['longitude']);
        if (lat == null || lng == null) {
          throw StateError(
            'The meeting point is private or missing. Open request tracking after acceptance.',
          );
        }
        center = LatLng(lat, lng);
      } else {
        final p = await GeoLocationService().getCurrentLocation();
        if (!p.latitude.isFinite || !p.longitude.isFinite) {
          throw StateError('Unable to determine a valid device location.');
        }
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

  Future<void> _openChat(DonorWithDistance d) async {
    if (widget.requestId == null || _sending) return;
    setState(() => _sending = true);
    try {
      final result = await WorkflowService.call('startPreAcceptChat', {
        'requestId': widget.requestId!,
        'donorId': d.donor.uid,
      });
      if (!mounted) return;
      final conversationId =
          result['conversationId']?.toString() ??
          '${widget.requestId}_${d.donor.uid}';
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder:
              (_) => ChatScreen(
                conversationId: conversationId,
                title: d.donor.name,
              ),
        ),
      );
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _card(DonorWithDistance d) {
    final l = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: c.primaryContainer,
                foregroundColor: c.onPrimaryContainer,
                backgroundImage:
                    (d.donor.profileImageUrl?.isNotEmpty ?? false)
                        ? NetworkImage(d.donor.profileImageUrl!)
                        : null,
                child:
                    (d.donor.profileImageUrl?.isNotEmpty ?? false)
                        ? null
                        : Text(
                          d.donor.bloodGroup ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.donor.name,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l.donorApproximateDistance(d.distanceKm.toStringAsFixed(1)),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              ReportMisuseButton(
                targetUserId: d.donor.uid,
                targetRequestId: widget.requestId,
              ),
            ],
          ),
          if (widget.requestId != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _sending ? null : () => _notify([d]),
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: Text(l.sendRequest),
                ),
                OutlinedButton.icon(
                  onPressed: _sending ? null : () => _openChat(d),
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: Text(l.chat),
                ),
                OutlinedButton.icon(
                  onPressed: () => _callAndAskReady(d),
                  icon: const Icon(Icons.phone_in_talk_rounded, size: 18),
                  label: Text(l.callInApp),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
  Future<void> _callAndAskReady(DonorWithDistance donor) async {
    final connected = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => VoiceCallScreen(requestId: widget.requestId!, calleeId: donor.donor.uid)));
    if (!mounted || connected != true) return;
    final l = AppLocalizations.of(context);
    final ready = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: Text(l.donorReadyQuestion(donor.donor.name)), actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.donorReadyNo)), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.donorReadyYes))]));
    if (ready == false && mounted) {
      await WorkflowService.call('markDonorNotReady', {'requestId': widget.requestId, 'donorId': donor.donor.uid});
      if (mounted) setState(() => _notReady.add(donor.donor.uid));
      return;
    }
    if (ready == true && mounted) {
      try {
        await WorkflowService.call('inviteDonor', {'requestId': widget.requestId, 'donorId': donor.donor.uid});
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).invitationSent)));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).invitationFailed(AppFeedback.message(e)))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final visible =
        _donors
            .where(
              (d) =>
                  !_notReady.contains(d.donor.uid) &&
                  d.distanceKm <= _radius &&
                  d.donor.name.toLowerCase().contains(_search.toLowerCase()),
            )
            .toList();
    final mapMarkers = visible.where(_hasValidCoordinates).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).findNearbyDonors),
        actions: [
          IconButton(
            onPressed: () => setState(() => _list = !_list),
            tooltip:
                _list
                    ? AppLocalizations.of(context).mapViewLabel
                    : AppLocalizations.of(context).listViewLabel,
            icon: Icon(_list ? Icons.map_outlined : Icons.list_rounded),
          ),
          IconButton(
            onPressed: _load,
            tooltip: AppLocalizations.of(context).refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body:
          _loading
              ? const Padding(
                padding: EdgeInsets.all(16),
                child: PremiumLoading(rows: 3),
              )
              : _error != null
              ? PremiumErrorState(onRetry: _load, message: _error)
              : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.sm,
                    ),
                    child: DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            decoration: InputDecoration(
                              labelText:
                                  AppLocalizations.of(context).searchDonorName,
                              prefixIcon: const Icon(Icons.search),
                            ),
                            onChanged: (v) {
                              _searchDebounce?.cancel();
                              _searchDebounce = Timer(
                                const Duration(milliseconds: 250),
                                () {
                                  if (mounted && _search != v) {
                                    setState(() => _search = v);
                                  }
                                },
                              );
                            },
                          ),
                          if (widget.bloodGroup == null) ...[
                            const SizedBox(height: 10),
                            DropdownButtonFormField<String>(
                              initialValue: _group,
                              decoration: InputDecoration(
                                labelText:
                                    AppLocalizations.of(context).anyBloodGroup,
                                prefixIcon: const Icon(Icons.bloodtype_outlined),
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
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  AppLocalizations.of(
                                    context,
                                  ).donorCountWithin(
                                    visible.length,
                                    _radius.round(),
                                  ),
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ),
                              if (widget.bloodGroup != null &&
                                  widget.bloodGroup!.trim().isNotEmpty)
                                Text(
                                  AppLocalizations.of(
                                    context,
                                  ).compatibleWith(widget.bloodGroup!.trim()),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium?.copyWith(
                                    color: c.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          if (visible.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                'Only available, eligible donors who enabled location sharing in Pakistan appear here.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.onSurfaceVariant),
                              ),
                            ),
                          const SizedBox(height: 2),
                          Text(
                            AppLocalizations.of(context).matchingMedicalNote,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: c.onSurfaceVariant),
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
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 6,
                                    ),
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
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      children: [
                        if (!_list) ...[
                          ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: SizedBox(
                              height: (MediaQuery.sizeOf(context).height * 0.28)
                                  .clamp(180.0, 260.0),
                              child:
                                  _center == null
                                      ? const Center(
                                        child: Text('Location unavailable.'),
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
                                            userAgentPackageName:
                                                'com.usmanch.bloodbank',
                                          ),
                                          CircleLayer(
                                            circles: [
                                              CircleMarker(
                                                point: _center!,
                                                radius: _radius * 1000,
                                                useRadiusInMeter: true,
                                                color: c.primary.withValues(
                                                  alpha: 0.08,
                                                ),
                                                borderColor: c.primary,
                                                borderStrokeWidth: 2,
                                              ),
                                            ],
                                          ),
                                          MarkerLayer(
                                            markers: [
                                              Marker(
                                                point: _center!,
                                                width: 44,
                                                height: 44,
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    shape: BoxShape.circle,
                                                    border: Border.all(
                                                      color:
                                                          Colors.red.shade700,
                                                      width: 2.5,
                                                    ),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: Colors.black
                                                            .withValues(
                                                              alpha: 0.2,
                                                            ),
                                                        blurRadius: 6,
                                                      ),
                                                    ],
                                                  ),
                                                  child: Icon(
                                                    Icons
                                                        .local_hospital_rounded,
                                                    color: Colors.red.shade700,
                                                    size: 22,
                                                  ),
                                                ),
                                              ),
                                              ...mapMarkers.map(
                                                (d) => Marker(
                                                  point: LatLng(
                                                    d.donor.latitude!,
                                                    d.donor.longitude!,
                                                  ),
                                                  width: 48,
                                                  height: 48,
                                                  child: Tooltip(
                                                    message: d.donor.name,
                                                    child: GestureDetector(
                                                      onTap:
                                                          () =>
                                                              showModalBottomSheet(
                                                                context:
                                                                    context,
                                                                builder:
                                                                    (
                                                                      _,
                                                                    ) => SafeArea(
                                                                      child: Padding(
                                                                        padding: const EdgeInsets.all(
                                                                          16,
                                                                        ),
                                                                        child: _card(
                                                                          d,
                                                                        ),
                                                                      ),
                                                                    ),
                                                              ),
                                                      child: Container(
                                                        alignment:
                                                            Alignment.center,
                                                        decoration: BoxDecoration(
                                                          color: c.primary,
                                                          shape:
                                                              BoxShape.circle,
                                                          border: Border.all(
                                                            color: Colors.white,
                                                            width: 2,
                                                          ),
                                                          boxShadow: [
                                                            BoxShadow(
                                                              color: Colors
                                                                  .black
                                                                  .withValues(
                                                                    alpha: 0.25,
                                                                  ),
                                                              blurRadius: 6,
                                                              offset:
                                                                  const Offset(
                                                                    0,
                                                                    2,
                                                                  ),
                                                            ),
                                                          ],
                                                        ),
                                                        child: Text(
                                                          (d.donor.bloodGroup ??
                                                                  '•')
                                                              .trim(),
                                                          textDirection:
                                                              TextDirection.ltr,
                                                          style: TextStyle(
                                                            color: c.onPrimary,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SimpleAttributionWidget(
                                            source: Text(
                                              'OpenStreetMap contributors',
                                            ),
                                          ),
                                          PositionedDirectional(
                                            top: AppSpacing.sm,
                                            end: AppSpacing.sm,
                                            child: GlassSurface(
                                              borderRadius: BorderRadius.circular(
                                                AppSpacing.radiusMd,
                                              ),
                                              child: IconButton(
                                                tooltip: dashboardText(
                                                  context,
                                                  'Fit map range',
                                                  'نقشہ مرکز میں لائیں',
                                                ),
                                                onPressed: _fitRange,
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
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        if (visible.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: PremiumEmptyState(
                              title:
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
                                _loadingMore ? 'Loading…' : 'Load more donors',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: GlassSurface(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusXl,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.sm,
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: AppSpacing.sm,
                          runSpacing: AppSpacing.sm,
                          children: [
                            if (_cursor != null)
                              OutlinedButton(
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
                  ),
                ],
              ),
    );
  }
}
