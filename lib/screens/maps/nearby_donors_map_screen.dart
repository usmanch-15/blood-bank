import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../models/blood_request_model.dart';
import '../../models/misuse_report_model.dart';
import '../../services/firestore_service.dart';
import '../../services/functions_service.dart';
import '../../utils/geo_utils.dart';
import '../../utils/location_helper.dart';
import '../../widgets/osm_map.dart';
import '../../services/chat_service.dart';
import '../communication/chat_screen.dart';
import '../communication/voice_call_screen.dart';
import '../receiver/blood_request_form_screen.dart';
import '../requests/request_tracking_logic.dart';
import 'hospital_location_picker_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';

/// Search radii offered on the map (km): 5 km up to 1,000 km (spec 6.4).
const List<int> donorSearchRadiiKm = [5, 10, 25, 50, 100, 250, 500, 1000];

/// Rough zoom that fits a circle of [radiusKm] on a phone screen.
double zoomForRadiusKm(num radiusKm) {
  if (radiusKm <= 5) return 12;
  if (radiusKm <= 10) return 11;
  if (radiusKm <= 25) return 9.8;
  if (radiusKm <= 50) return 8.8;
  if (radiusKm <= 100) return 7.8;
  if (radiusKm <= 250) return 6.5;
  if (radiusKm <= 500) return 5.5;
  return 4.8;
}

/// Donor returned by the `findDonors` callable (approximate location only).
class NearbyDonor {
  NearbyDonor({
    required this.uid,
    required this.name,
    required this.bloodGroup,
    required this.point,
    required this.distanceKm,
    this.verified = false,
  });

  final String uid;
  final String name;
  final String bloodGroup;
  final LatLng? point;
  final double? distanceKm;
  final bool verified;

  /// Re-rounds coordinates to 2 decimals (≈1 km) so an exact location is
  /// never drawn even if the server sent more precision.
  factory NearbyDonor.fromMap(Map<String, dynamic> m) {
    final lat = (m['approxLat'] as num?)?.toDouble();
    final lng = (m['approxLng'] as num?)?.toDouble();
    return NearbyDonor(
      uid: (m['uid'] ?? '').toString(),
      name: (m['name'] ?? 'Donor').toString(),
      bloodGroup: (m['bloodGroup'] ?? '').toString(),
      point: GeoUtils.isValidLatLng(lat, lng)
          ? LatLng(GeoUtils.roundCoordinate(lat!), GeoUtils.roundCoordinate(lng!))
          : null,
      distanceKm: (m['distanceKm'] as num?)?.toDouble(),
      verified: m['verified'] == true,
    );
  }

  /// "~3 km away" — rounded up so it never looks more precise than it is.
  String get distanceLabel {
    final d = distanceKm;
    if (d == null) return 'Distance unknown';
    if (d < 1) return 'Less than 1 km away';
    return '~${d.ceil()} km away';
  }

  /// Localised [distanceLabel].
  String localizedDistance(AppLocalizations l) {
    final d = distanceKm;
    if (d == null) return l.t('maps.distanceUnknown');
    if (d < 1) return l.t('maps.lessThan1km');
    return l.t('maps.kmAway', {'km': d.ceil()});
  }

  /// Name, or the localised "Donor" when the server sent none.
  String displayName(AppLocalizations l) => l.m(name);
}

/// Find compatible, available donors around the hospital / current location
/// (spec 6.7). Shows approximate positions only.
class NearbyDonorsMapScreen extends StatefulWidget {
  const NearbyDonorsMapScreen({
    super.key,
    this.requestId,
    this.bloodGroup,
    this.showAppBar = true,
  });

  /// When set, donors are searched for this request (blood group, urgency
  /// and hospital location) and "Send request" invites to it directly.
  final String? requestId;
  final String? bloodGroup;

  /// False when embedded as a dashboard tab.
  final bool showAppBar;

  @override
  State<NearbyDonorsMapScreen> createState() => _NearbyDonorsMapScreenState();
}

class _NearbyDonorsMapScreenState extends State<NearbyDonorsMapScreen> {
  final _functions = FunctionsService();
  final _firestore = FirestoreService();
  final _mapController = MapController();

  LatLng? _center;
  /// Empty means "your location" (shown localised).
  String _centerLabel = '';
  String? _locationError;
  bool _locating = true;

  int _radiusKm = donorSearchRadiiKm.first;
  String? _bloodGroup;
  String _urgency = 'normal';
  BloodRequestModel? _request;

  List<NearbyDonor> _donors = const [];
  String? _nextCursor;
  bool _loading = false;
  bool _loadingMore = false;
  bool _searched = false;
  String? _error;
  final Set<String> _invited = {};
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    _bloodGroup = widget.bloodGroup;
    _init();
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final rid = widget.requestId;
    if (rid != null) {
      try {
        final r = await _firestore.streamRequest(rid).first;
        if (!mounted) return;
        if (r != null) {
          _request = r;
          _bloodGroup ??= r.bloodGroup;
          _urgency = r.urgency;
          if (r.hasHospitalLocation) {
            _center = LatLng(r.hospitalLat!, r.hospitalLng!);
            _centerLabel = r.hospitalName;
          }
        }
      } catch (_) {
        // Fall back to device location / manual group selection.
      }
    }
    if (_bloodGroup == null) {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        try {
          final me = await _firestore.getUser(uid);
          if (!mounted) return;
          _bloodGroup = me?.bloodGroup;
        } catch (_) {}
      }
    }
    if (_center == null) {
      await _locate(search: false);
    } else {
      if (mounted) setState(() => _locating = false);
    }
    if (mounted) _search();
  }

  Future<void> _locate({bool search = true}) async {
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final p = await LocationHelper.getCurrentLocation();
      if (!mounted) return;
      if (p == null) throw Exception('Could not get your location.');
      setState(() {
        _center = LatLng(p.latitude, p.longitude);
        _centerLabel = '';
      });
      _moveMap();
      if (search) _search();
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationError =
          context.l10n.m(e.toString().replaceFirst('Exception: ', '')));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickArea() async {
    final c = _center;
    final l = context.l10n;
    final picked = await Navigator.of(context).push<HospitalLocation>(
      MaterialPageRoute(
        builder: (_) => HospitalLocationPickerScreen(
          title: l.t('maps.chooseSearchArea'),
          nameLabel: l.t('maps.placeName'),
          initial: c == null
              ? null
              : HospitalLocation(
                  name: _centerLabel.isEmpty ? l.t('maps.you') : _centerLabel,
                  address: '',
                  lat: c.latitude,
                  lng: c.longitude),
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      _center = picked.latLng;
      _centerLabel = picked.name;
      _locationError = null;
    });
    _moveMap();
    _search();
  }

  void _moveMap() {
    final c = _center;
    if (c != null && _mapReady) {
      _mapController.move(c, zoomForRadiusKm(_radiusKm));
    }
  }

  Future<void> _search({bool more = false}) async {
    final c = _center;
    final group = _bloodGroup;
    if (c == null || group == null) return;
    if (more && (_nextCursor == null || _loadingMore)) return;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final res = await _functions.findDonors(
        lat: c.latitude,
        lng: c.longitude,
        bloodGroup: group,
        radiusKm: _radiusKm.toDouble(),
        urgency: _urgency,
        requestId: widget.requestId,
        cursor: more ? _nextCursor : null,
      );
      if (!mounted) return;
      final found = res.items.map(NearbyDonor.fromMap).toList();
      setState(() {
        _donors = more ? [..._donors, ...found] : found;
        _nextCursor = res.nextCursor;
        _searched = true;
      });
    } on ServerActionException catch (e) {
      if (mounted) setState(() => _error = context.l10n.m(e.message));
    } catch (_) {
      if (mounted) {
        setState(() => _error = context.l10n.t('maps.searchFailed'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  // --------------------------------------------------------------- actions

  Future<void> _sendRequest(NearbyDonor d) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final name = d.displayName(l);
    String? requestId = widget.requestId;
    if (requestId == null) {
      requestId = await _chooseMyRequest(d);
      if (requestId == null || !mounted) return;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.t('maps.askTitle', {'name': name})),
          content: Text(_request?.patientName.isNotEmpty == true
              ? l.t('maps.askBodyPatient',
                  {'name': name, 'patient': _request!.patientName})
              : l.t('maps.askBodyYour', {'name': name})),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.t('maps.goBack'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.t('maps.sendRequest'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      await _functions.inviteDonor(requestId: requestId, donorId: d.uid);
      if (!mounted) return;
      setState(() => _invited.add(d.uid));
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.requestSentTo', {'name': name}))));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.sendFailed'))));
    }
  }

  /// Lets the receiver pick one of their open requests; null if cancelled.
  Future<String?> _chooseMyRequest(NearbyDonor d, {String? title}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final l = context.l10n;
    List<BloodRequestModel> open;
    try {
      final all = await _firestore.streamMyRequests(uid).first;
      open = all.where((r) => isAcceptingDonors(r)).toList();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.t('maps.loadRequestsFailed'))));
      }
      return null;
    }
    if (!mounted) return null;
    if (open.isEmpty) {
      final create = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.t('maps.noOpenRequest')),
          content: Text(l.t('maps.noOpenRequestBody')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l.t('common.close'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l.t('maps.createRequest'))),
          ],
        ),
      );
      if (create == true && mounted) {
        Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const BloodRequestFormScreen()));
      }
      return null;
    }
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
              child: Text(
                  title ??
                      l.t('maps.whichRequest', {'name': d.displayName(l)}),
                  style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final r in open)
              ListTile(
                leading: BloodGroupBadge(bloodGroup: r.bloodGroup, size: 36),
                title: Text(r.patientName.isEmpty
                    ? l.t('maps.requestFallback')
                    : r.patientName),
                subtitle: Text(l.t('maps.requestSubtitle', {
                  'hospital': r.hospitalName,
                  'units': l.tp('maps.unitsOpen', r.unitsRemaining),
                })),
                onTap: () => Navigator.pop(ctx, r.id),
              ),
          ],
        ),
      ),
    );
  }

  /// Spec 6.4: hide this donor from the search for [widget.requestId] and
  /// release their commitment on it, if any. Server allows one mark per 5 s.
  Future<void> _markNotReady(NearbyDonor d) async {
    final requestId = widget.requestId;
    if (requestId == null) return;
    final l = context.l10n;
    final name = d.displayName(l);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('maps.notReadyTitle', {'name': name})),
        content: Text(l.t('maps.notReadyBody', {'name': name})),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.t('maps.goBack'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.t('maps.markNotReady'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _functions.markDonorNotReady(requestId: requestId, donorId: d.uid);
      if (!mounted) return;
      setState(() => _donors = _donors.where((x) => x.uid != d.uid).toList());
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.markedNotReady', {'name': name}))));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.markFailed'))));
    }
  }

  /// v4: opens (or reuses) a pre-accept chat with [d] for one of my open
  /// requests. Returns (requestId, conversationId) or null.
  Future<(String, String)?> _preAcceptChat(NearbyDonor d) async {
    final l = context.l10n;
    final requestId = widget.requestId ??
        await _chooseMyRequest(d,
            title: l.t('maps.contactWhich', {'name': d.displayName(l)}));
    if (requestId == null || !mounted) return null;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final cid = await ChatService()
          .startPreAcceptChat(requestId: requestId, donorId: d.uid);
      return (requestId, cid);
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.chatFailed'))));
    }
    return null;
  }

  Future<void> _messageDonor(NearbyDonor d) async {
    final chat = await _preAcceptChat(d);
    if (chat == null || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => ChatScreen(conversationId: chat.$2)));
  }

  Future<void> _callDonor(NearbyDonor d) async {
    final chat = await _preAcceptChat(d);
    if (chat == null || !mounted) return;
    await startVoiceCall(context,
        requestId: chat.$1, calleeId: d.uid, calleeName: d.name);
  }

  Future<void> _report(NearbyDonor d) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _ReportDialog(name: d.displayName(context.l10n)),
    );
    if (result == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    try {
      await _firestore.createMisuseReport(MisuseReportModel(
        id: '',
        reporterId: uid,
        reportedUserId: d.uid,
        requestId: widget.requestId,
        reportType: result.$1,
        title: 'Report about donor ${d.name}', // l10n-ignore: stored for admins
        description: result.$2,
      ));
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.reportSent'))));
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('maps.reportFailed'))));
    }
  }

  void _showDonor(NearbyDonor d) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
          child: _DonorTile(
            donor: d,
            invited: _invited.contains(d.uid),
            onSend: () {
              Navigator.pop(ctx);
              _sendRequest(d);
            },
            onReport: () {
              Navigator.pop(ctx);
              _report(d);
            },
            onMessage: () {
              Navigator.pop(ctx);
              _messageDonor(d);
            },
            onCall: () {
              Navigator.pop(ctx);
              _callDonor(d);
            },
            onNotReady: widget.requestId == null
                ? null
                : () {
                    Navigator.pop(ctx);
                    _markNotReady(d);
                  },
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        _filters(),
        Expanded(child: _content()),
      ],
    );
    if (!widget.showAppBar) return body;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.t('receiver.title.donors'))),
      body: body,
    );
  }

  Widget _filters() {
    final l = context.l10n;
    return Material(
      color: Colors.white,
      elevation: 1,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(child: Text(l.t('maps.patientGroup'))),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _bloodGroup,
                  hint: Text(l.t('maps.choose')),
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final g in AppConstants.bloodGroups)
                      DropdownMenuItem(value: g, child: Text(g)),
                  ],
                  onChanged: (g) {
                    setState(() => _bloodGroup = g);
                    _search();
                  },
                ),
                const Spacer(),
                IconButton(
                  tooltip: l.t('maps.useMyLocation'),
                  onPressed: _locating ? null : () => _locate(),
                  icon: const Icon(Icons.my_location),
                ),
                IconButton(
                  tooltip: l.t('maps.chooseAreaOnMap'),
                  onPressed: _pickArea,
                  icon: const Icon(Icons.edit_location_alt_outlined),
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final km in donorSearchRadiiKm)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: ChoiceChip(
                        label: Text(l.t('common.km', {'km': km})),
                        selected: _radiusKm == km,
                        onSelected: (_) {
                          setState(() => _radiusKm = km);
                          _moveMap();
                          _search();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    final c = _center;
    final l = context.l10n;
    if (c == null) {
      if (_locating) {
        return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(l.t('maps.finding')),
          ]),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ExcludeSemantics(
                child: Icon(Icons.location_off_outlined,
                    size: 48, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Text(
                _locationError ?? l.t('maps.locationUnavailable'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                l.t('maps.allowLocation'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 12, alignment: WrapAlignment.center, children: [
                OutlinedButton.icon(
                  onPressed: () => _locate(),
                  icon: const Icon(Icons.refresh),
                  label: Text(l.t('common.tryAgain')),
                ),
                FilledButton.icon(
                  onPressed: _pickArea,
                  icon: const Icon(Icons.map_outlined),
                  label: Text(l.t('maps.chooseOnMap')),
                ),
              ]),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: c,
            initialZoom: zoomForRadiusKm(_radiusKm),
            onMapReady: () => _mapReady = true,
          ),
          children: [
            OsmMap.tileLayer(),
            CircleLayer(circles: [
              CircleMarker(
                point: c,
                radius: _radiusKm * 1000.0,
                useRadiusInMeter: true,
                color: AppColors.primaryRed.withValues(alpha: 0.08),
                borderColor: AppColors.primaryRed.withValues(alpha: 0.6),
                borderStrokeWidth: 2,
              ),
            ]),
            MarkerLayer(markers: [
              Marker(
                point: c,
                width: 44,
                height: 44,
                alignment: Alignment.topCenter,
                child: Tooltip(
                  message: _centerLabel.isEmpty ? l.t('maps.you') : _centerLabel,
                  child: const MapPin(color: AppColors.secondaryBlue),
                ),
              ),
              for (final d in _donors)
                if (d.point != null)
                  Marker(
                    point: d.point!,
                    // 48 px tap target around the 40 px badge.
                    width: 48,
                    height: 48,
                    child: Semantics(
                      button: true,
                      label: l.t('maps.donorMarker', {
                        'group': d.bloodGroup,
                        'distance': d.localizedDistance(l),
                      }),
                      excludeSemantics: true,
                      onTap: () => _showDonor(d),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _showDonor(d),
                        child: Center(
                            child: BloodGroupBadge(bloodGroup: d.bloodGroup)),
                      ),
                    ),
                  ),
            ]),
            OsmMap.attribution(),
          ],
        ),
        if (_loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),
        DraggableScrollableSheet(
          initialChildSize: 0.3,
          minChildSize: 0.12,
          maxChildSize: 0.85,
          builder: (context, scroll) => Material(
            elevation: 8,
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: _list(scroll),
          ),
        ),
      ],
    );
  }

  Widget _list(ScrollController scroll) {
    final l = context.l10n;
    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 4),
      child: Column(
        children: [
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
                color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  _bloodGroup == null
                      ? l.t('maps.chooseGroup')
                      : _searched
                          ? l.tp('maps.donorsFound', _donors.length, {
                              'plus': _nextCursor != null ? '+' : '',
                              'km': _radiusKm,
                            })
                          : l.t('maps.searching'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          Text(
            l.t('maps.approxNote'),
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );

    final items = <Widget>[header];
    if (_error != null) {
      items.add(ListTile(
        leading: const ExcludeSemantics(
            child: Icon(Icons.error_outline, color: AppColors.error)),
        title: Text(_error!),
        trailing: TextButton(
            onPressed: () => _search(), child: Text(l.t('common.retry'))),
      ));
    } else if (_searched && _donors.isEmpty && !_loading) {
      items.add(Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _radiusKm < donorSearchRadiiKm.last
              ? l.t('maps.noneInArea')
              : l.t('maps.noneWithin', {'km': donorSearchRadiiKm.last}),
          textAlign: TextAlign.center,
        ),
      ));
    }
    for (final d in _donors) {
      items.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: _DonorTile(
          donor: d,
          invited: _invited.contains(d.uid),
          onSend: () => _sendRequest(d),
          onReport: () => _report(d),
          onMessage: () => _messageDonor(d),
          onCall: () => _callDonor(d),
          onNotReady: widget.requestId == null ? null : () => _markNotReady(d),
          onTap: d.point == null
              ? null
              : () => _mapController.move(d.point!, 13),
        ),
      ));
    }
    if (_nextCursor != null) {
      items.add(Padding(
        padding: const EdgeInsets.all(8),
        child: Center(
          child: _loadingMore
              ? const CircularProgressIndicator()
              : TextButton(
                  onPressed: () => _search(more: true),
                  child: Text(l.t('maps.loadMore'))),
        ),
      ));
    }
    items.add(const SizedBox(height: 24));
    return ListView(controller: scroll, padding: EdgeInsets.zero, children: items);
  }
}

class _DonorTile extends StatelessWidget {
  const _DonorTile({
    required this.donor,
    required this.invited,
    required this.onSend,
    required this.onReport,
    this.onTap,
    this.onNotReady,
    this.onMessage,
    this.onCall,
  });

  final NearbyDonor donor;
  final bool invited;
  final VoidCallback onSend;
  final VoidCallback onReport;
  final VoidCallback? onTap;

  /// Only when the screen was opened for a specific request (spec 6.4).
  final VoidCallback? onNotReady;

  /// v4: chat / in-app call before the donor accepts.
  final VoidCallback? onMessage;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        leading: Semantics(
          label: l.t('maps.bloodGroupLabel', {'group': donor.bloodGroup}),
          excludeSemantics: true,
          child: BloodGroupBadge(bloodGroup: donor.bloodGroup),
        ),
        title: Row(
          children: [
            Flexible(
                child: Text(donor.displayName(l),
                    overflow: TextOverflow.ellipsis)),
            if (donor.verified) ...[
              const SizedBox(width: 4),
              Tooltip(
                message: l.t('maps.verifiedDonor'),
                child: Icon(Icons.verified,
                    size: 16,
                    color: AppColors.info,
                    semanticLabel: l.t('maps.verifiedDonor')),
              ),
            ],
          ],
        ),
        subtitle: Text(donor.localizedDistance(l)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onMessage != null)
              IconButton(
                tooltip: l.t('chat.messageLabel'),
                onPressed: onMessage,
                icon: const Icon(Icons.chat_bubble_outline),
              ),
            invited
                ? Tooltip(
                    message: l.t('maps.requestSent'),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Icon(Icons.check_circle,
                          color: AppColors.success,
                          semanticLabel: l.t('maps.requestSent')),
                    ),
                  )
                : IconButton(
                    tooltip: l.t('maps.sendRequest'),
                    onPressed: onSend,
                    icon: const Icon(Icons.send, color: AppColors.primaryRed),
                  ),
            PopupMenuButton<String>(
              tooltip: l.t('common.more'),
              onSelected: (v) {
                if (v == 'report') onReport();
                if (v == 'not_ready') onNotReady?.call();
                if (v == 'call') onCall?.call();
                if (v == 'message') onMessage?.call();
              },
              itemBuilder: (_) => [
                if (onCall != null)
                  PopupMenuItem(
                      value: 'call', child: Text(l.t('call.voiceCall'))),
                if (onMessage != null)
                  PopupMenuItem(
                      value: 'message', child: Text(l.t('chat.messageLabel'))),
                if (onNotReady != null)
                  PopupMenuItem(
                      value: 'not_ready', child: Text(l.t('maps.markNotReady'))),
                PopupMenuItem(
                    value: 'report', child: Text(l.t('maps.reportDonor'))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.name});
  final String name;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  String _type = 'fake_profile';
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.t('chat.reportTitle', {'name': widget.name})),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: InputDecoration(labelText: l.t('maps.reason')),
              items: [
                for (final t in MisuseReportModel.reportTypes)
                  DropdownMenuItem(value: t, child: Text(l.reportType(t))),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'other'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: l.t('maps.whatHappened'),
                errorText: _error,
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.t('common.cancel'))),
        FilledButton(
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.length < 10) {
              setState(() => _error = l.t('maps.describeProblem'));
              return;
            }
            Navigator.pop(context, (_type, text));
          },
          child: Text(l.t('chat.sendReport')),
        ),
      ],
    );
  }
}
