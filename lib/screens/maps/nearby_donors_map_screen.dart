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

/// Search radii offered on the map (km).
const List<int> donorSearchRadiiKm = [5, 10, 25, 50];

/// Rough zoom that fits a circle of [radiusKm] on a phone screen.
double zoomForRadiusKm(num radiusKm) {
  if (radiusKm <= 5) return 12;
  if (radiusKm <= 10) return 11;
  if (radiusKm <= 25) return 9.8;
  return 8.8;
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
  String _centerLabel = 'You';
  String? _locationError;
  bool _locating = true;

  int _radiusKm = 10;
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
        _centerLabel = 'You';
      });
      _moveMap();
      if (search) _search();
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationError = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickArea() async {
    final c = _center;
    final picked = await Navigator.of(context).push<HospitalLocation>(
      MaterialPageRoute(
        builder: (_) => HospitalLocationPickerScreen(
          title: 'Choose search area',
          nameLabel: 'Place name',
          initial: c == null
              ? null
              : HospitalLocation(
                  name: _centerLabel, address: '', lat: c.latitude, lng: c.longitude),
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
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not search donors. Check your connection and try again.');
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
    String? requestId = widget.requestId;
    if (requestId == null) {
      requestId = await _chooseMyRequest(d);
      if (requestId == null || !mounted) return;
    } else {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Ask ${d.name} to donate?'),
          content: Text('${d.name} will get a notification about '
              '${_request?.patientName.isNotEmpty == true ? "${_request!.patientName}'s" : 'your'} request.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Go back')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send request')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      await _functions.inviteDonor(requestId: requestId, donorId: d.uid);
      if (!mounted) return;
      setState(() => _invited.add(d.uid));
      messenger.showSnackBar(SnackBar(content: Text('Request sent to ${d.name}.')));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not send the request. Please try again.')));
    }
  }

  /// Lets the receiver pick one of their open requests; null if cancelled.
  Future<String?> _chooseMyRequest(NearbyDonor d, {String? title}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    List<BloodRequestModel> open;
    try {
      final all = await _firestore.streamMyRequests(uid).first;
      open = all.where((r) => isAcceptingDonors(r)).toList();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not load your requests.')));
      }
      return null;
    }
    if (!mounted) return null;
    if (open.isEmpty) {
      final create = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No open request'),
          content: const Text(
              'Create a blood request first (approved and not expired), then invite donors to it.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Close')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create request')),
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
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(title ?? 'Send which request to ${d.name}?',
                  style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final r in open)
              ListTile(
                leading: BloodGroupBadge(bloodGroup: r.bloodGroup, size: 36),
                title: Text(r.patientName.isEmpty ? 'Request' : r.patientName),
                subtitle: Text('${r.hospitalName} · ${r.unitsRemaining} unit(s) open'),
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
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Mark ${d.name} as not ready?'),
        content: Text('${d.name} will no longer appear in donor search for this '
            'request, and any commitment they made to it is released.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Go back')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Mark not ready')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _functions.markDonorNotReady(requestId: requestId, donorId: d.uid);
      if (!mounted) return;
      setState(() => _donors = _donors.where((x) => x.uid != d.uid).toList());
      messenger.showSnackBar(SnackBar(content: Text('${d.name} marked as not ready.')));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not mark the donor. Please try again.')));
    }
  }

  /// v4: opens (or reuses) a pre-accept chat with [d] for one of my open
  /// requests. Returns (requestId, conversationId) or null.
  Future<(String, String)?> _preAcceptChat(NearbyDonor d) async {
    final requestId = widget.requestId ??
        await _chooseMyRequest(d, title: 'Contact ${d.name} about which request?');
    if (requestId == null || !mounted) return null;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final cid = await ChatService()
          .startPreAcceptChat(requestId: requestId, donorId: d.uid);
      return (requestId, cid);
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not open the chat. Please try again.')));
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
      builder: (_) => _ReportDialog(name: d.name),
    );
    if (result == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _firestore.createMisuseReport(MisuseReportModel(
        id: '',
        reporterId: uid,
        reportedUserId: d.uid,
        requestId: widget.requestId,
        reportType: result.$1,
        title: 'Report about donor ${d.name}',
        description: result.$2,
      ));
      messenger.showSnackBar(const SnackBar(
          content: Text('Report sent. An admin will review it.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not send the report. Please try again.')));
    }
  }

  void _showDonor(NearbyDonor d) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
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
      appBar: AppBar(title: const Text('Nearby donors')),
      body: body,
    );
  }

  Widget _filters() {
    return Material(
      color: Colors.white,
      elevation: 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Patient group:'),
                const SizedBox(width: 8),
                DropdownButton<String>(
                  value: _bloodGroup,
                  hint: const Text('Choose'),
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
                  tooltip: 'Use my location',
                  onPressed: _locating ? null : () => _locate(),
                  icon: const Icon(Icons.my_location),
                ),
                IconButton(
                  tooltip: 'Choose area on map',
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
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text('$km km'),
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
    if (c == null) {
      if (_locating) {
        return const Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Finding your location…'),
          ]),
        );
      }
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.location_off_outlined, size: 48, color: AppColors.textSecondary),
              const SizedBox(height: 12),
              Text(
                _locationError ?? 'Location unavailable.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Allow location access, or choose the area on the map instead.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 12, alignment: WrapAlignment.center, children: [
                OutlinedButton.icon(
                  onPressed: () => _locate(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
                FilledButton.icon(
                  onPressed: _pickArea,
                  icon: const Icon(Icons.map_outlined),
                  label: const Text('Choose on map'),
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
                  message: _centerLabel,
                  child: const MapPin(color: AppColors.secondaryBlue),
                ),
              ),
              for (final d in _donors)
                if (d.point != null)
                  Marker(
                    point: d.point!,
                    width: 40,
                    height: 40,
                    child: GestureDetector(
                      onTap: () => _showDonor(d),
                      child: BloodGroupBadge(bloodGroup: d.bloodGroup),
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
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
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
                      ? 'Choose the patient blood group'
                      : _searched
                          ? '${_donors.length}${_nextCursor != null ? '+' : ''} compatible donor${_donors.length == 1 ? '' : 's'} within $_radiusKm km'
                          : 'Searching…',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const Text(
            'Locations are approximate (about 1 km) to protect donor privacy.',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ),
    );

    final items = <Widget>[header];
    if (_error != null) {
      items.add(ListTile(
        leading: const Icon(Icons.error_outline, color: AppColors.error),
        title: Text(_error!),
        trailing: TextButton(onPressed: () => _search(), child: const Text('Retry')),
      ));
    } else if (_searched && _donors.isEmpty && !_loading) {
      items.add(Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          _radiusKm < donorSearchRadiiKm.last
              ? 'No available donors in this area. Try a larger radius.'
              : 'No available donors found within ${donorSearchRadiiKm.last} km. '
                  'Consider an SOS alert or contacting a blood bank.',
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
                  child: const Text('Load more donors')),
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
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        onTap: onTap,
        leading: BloodGroupBadge(bloodGroup: donor.bloodGroup),
        title: Row(
          children: [
            Flexible(child: Text(donor.name, overflow: TextOverflow.ellipsis)),
            if (donor.verified) ...[
              const SizedBox(width: 4),
              const Tooltip(
                message: 'Verified donor',
                child: Icon(Icons.verified, size: 16, color: AppColors.info),
              ),
            ],
          ],
        ),
        subtitle: Text(donor.distanceLabel),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onMessage != null)
              IconButton(
                tooltip: 'Message',
                onPressed: onMessage,
                icon: const Icon(Icons.chat_bubble_outline),
              ),
            invited
                ? const Tooltip(
                    message: 'Request sent',
                    child: Icon(Icons.check_circle, color: AppColors.success),
                  )
                : IconButton(
                    tooltip: 'Send request',
                    onPressed: onSend,
                    icon: const Icon(Icons.send, color: AppColors.primaryRed),
                  ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) {
                if (v == 'report') onReport();
                if (v == 'not_ready') onNotReady?.call();
                if (v == 'call') onCall?.call();
                if (v == 'message') onMessage?.call();
              },
              itemBuilder: (_) => [
                if (onCall != null)
                  const PopupMenuItem(value: 'call', child: Text('Voice call')),
                if (onMessage != null)
                  const PopupMenuItem(value: 'message', child: Text('Message')),
                if (onNotReady != null)
                  const PopupMenuItem(value: 'not_ready', child: Text('Mark not ready')),
                const PopupMenuItem(value: 'report', child: Text('Report donor')),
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
  static const _labels = {
    'fraud': 'Fraud / asking for money',
    'fake_profile': 'Fake profile',
    'harassment': 'Harassment',
    'misuse': 'Misuse of the app',
    'other': 'Other',
  };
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
    return AlertDialog(
      title: Text('Report ${widget.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: [
                for (final t in MisuseReportModel.reportTypes)
                  DropdownMenuItem(value: t, child: Text(_labels[t] ?? t)),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'other'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: 'What happened?',
                errorText: _error,
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            final text = _ctrl.text.trim();
            if (text.length < 10) {
              setState(() => _error = 'Please describe the problem (at least 10 characters).');
              return;
            }
            Navigator.pop(context, (_type, text));
          },
          child: const Text('Send report'),
        ),
      ],
    );
  }
}
