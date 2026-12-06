import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../models/blood_request_model.dart';
import '../../models/commitment_model.dart';
import '../../models/enums.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/chat_service.dart';
import '../../services/functions_service.dart';
import '../../utils/eligibility_checker.dart';
import '../../utils/location_helper.dart';
import '../requests/widgets/donor_travel_panel.dart';
import '../communication/chat_screen.dart';
import 'donor_logic.dart';
import 'donor_navigation.dart';
import 'widgets/donor_widgets.dart';

/// Donor "Requests" hub: For you · Invitations · My responses · Active.
class BloodRequestsHub extends StatefulWidget {
  const BloodRequestsHub({
    super.key,
    required this.user,
    this.embedded = false,
    this.actions,
    this.initialTab = 0,
    this.onOpenProfile,
  });

  final UserModel? user;
  final bool embedded;
  final List<Widget>? actions;
  final int initialTab;

  /// Opens the profile (to enable location sharing).
  final VoidCallback? onOpenProfile;

  @override
  State<BloodRequestsHub> createState() => BloodRequestsHubState();
}

class BloodRequestsHubState extends State<BloodRequestsHub>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 4, vsync: this, initialIndex: widget.initialTab);
  final _fn = FunctionsService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<List<CommitmentModel>>? _commitments =
      _uid == null ? null : _fn.streamMyCommitments(_uid);
  late Stream<List<InviteInfo>>? _invites =
      _uid == null ? null : _fn.streamMyInvites(_uid);

  /// Switch to a tab from outside (e.g. dashboard shortcuts).
  void showTab(int index) => _tabs.animateTo(index);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _retryStreams() {
    final uid = _uid;
    if (uid == null) return;
    setState(() {
      _commitments = _fn.streamMyCommitments(uid);
      _invites = _fn.streamMyInvites(uid);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blood Requests'),
        automaticallyImplyLeading: !widget.embedded,
        actions: widget.actions,
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: 'For you'),
            Tab(text: 'Invitations'),
            Tab(text: 'My responses'),
            Tab(text: 'Active donation'),
          ],
        ),
      ),
      body: _uid == null
          ? const EmptyState(
              icon: Icons.lock_outline, title: 'Please sign in again.')
          : TabBarView(
              controller: _tabs,
              children: [
                _ForYouTab(
                    user: widget.user, onOpenProfile: widget.onOpenProfile),
                _InvitationsTab(stream: _invites!, onRetry: _retryStreams),
                _ResponsesTab(stream: _commitments!, onRetry: _retryStreams),
                _ActiveTab(stream: _commitments!, onRetry: _retryStreams),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- For you

class _ForYouTab extends StatefulWidget {
  const _ForYouTab({required this.user, this.onOpenProfile});
  final UserModel? user;
  final VoidCallback? onOpenProfile;

  @override
  State<_ForYouTab> createState() => _ForYouTabState();
}

class _ForYouTabState extends State<_ForYouTab>
    with AutomaticKeepAliveClientMixin {
  final _fn = FunctionsService();

  double _radius = 10;
  String? _urgency;
  bool _mapView = false;

  ({double lat, double lng})? _deviceLoc;
  bool _locating = false;

  final List<DiscoveredRequest> _items = [];
  String? _cursor;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _generation = 0;

  @override
  bool get wantKeepAlive => true;

  ({double lat, double lng})? get _location {
    final u = widget.user;
    if (u?.approxLat != null && u?.approxLng != null) {
      return (lat: u!.approxLat!, lng: u.approxLng!);
    }
    return _deviceLoc;
  }

  @override
  void initState() {
    super.initState();
    if (_location != null) _load(reset: true);
  }

  @override
  void didUpdateWidget(covariant _ForYouTab old) {
    super.didUpdateWidget(old);
    final o = old.user, n = widget.user;
    final moved = o?.approxLat != n?.approxLat || o?.approxLng != n?.approxLng;
    final groupChanged = o?.bloodGroup != n?.bloodGroup;
    if ((moved || groupChanged) && _location != null) _load(reset: true);
  }

  Future<void> _useDeviceLocation() async {
    setState(() => _locating = true);
    try {
      final loc = await LocationHelper.getApproximateLocation();
      if (!mounted) return;
      if (loc == null) throw Exception('Location unavailable');
      setState(() => _deviceLoc = loc);
      await _load(reset: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', ''))));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _load({required bool reset}) async {
    final loc = _location;
    if (loc == null) return;
    final gen = ++_generation;
    setState(() {
      _error = null;
      if (reset) {
        _loading = true;
        _items.clear();
        _cursor = null;
      } else {
        _loadingMore = true;
      }
    });
    try {
      final res = await _fn.discoverRequests(
        lat: loc.lat,
        lng: loc.lng,
        radiusKm: _radius,
        urgency: _urgency,
        cursor: reset ? null : _cursor,
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        _items.addAll(res.items.map(DiscoveredRequest.fromMap));
        _cursor = res.nextCursor;
      });
    } catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() => _error = friendlyError(e));
    } finally {
      if (mounted && gen == _generation) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _removeLocally(String id) =>
      setState(() => _items.removeWhere((d) => d.request.id == id));

  List<Widget> _actionsFor(DiscoveredRequest d) => [
        TextButton(
          onPressed: () async {
            if (await declineRequestFlow(context, requestId: d.request.id)) {
              _removeLocally(d.request.id);
            }
          },
          child: const Text('Decline'),
        ),
        ElevatedButton(
          onPressed: () async {
            if (await acceptRequestFlow(context,
                requestId: d.request.id, request: d.request)) {
              _removeLocally(d.request.id);
            }
          },
          child: const Text('Accept'),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final user = widget.user;
    if (user == null) return const Center(child: CircularProgressIndicator());

    final notEligible = !EligibilityChecker.isEligible(user.lastDonationDate);
    final loc = _location;

    final filters = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              for (final r in discoveryRadiiKm)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('${r.round()} km'),
                    selected: _radius == r,
                    onSelected: (_) {
                      setState(() => _radius = r);
                      _load(reset: true);
                    },
                  ),
                ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: Row(
            children: [
              for (final e in discoveryUrgencyFilters.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(e.key),
                    selected: _urgency == e.value,
                    onSelected: (_) {
                      setState(() => _urgency = e.value);
                      _load(reset: true);
                    },
                  ),
                ),
              const SizedBox(width: 8),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.list)),
                  ButtonSegment(value: true, icon: Icon(Icons.map)),
                ],
                selected: {_mapView},
                onSelectionChanged: (s) => setState(() => _mapView = s.first),
              ),
            ],
          ),
        ),
      ],
    );

    if (loc == null) {
      return EmptyState(
        icon: Icons.location_off,
        title: 'Where are you?',
        message:
            'We need your approximate location to show compatible requests near you. '
            'Share it in your profile, or use your current location just for this search.',
        action: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: _locating ? null : _useDeviceLocation,
              icon: _locating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              label: const Text('Use current location'),
            ),
            if (widget.onOpenProfile != null)
              OutlinedButton(
                onPressed: widget.onOpenProfile,
                child: const Text('Open profile'),
              ),
          ],
        ),
      );
    }

    Widget content;
    if (_loading) {
      content = const Center(child: CircularProgressIndicator());
    } else if (_error != null && _items.isEmpty) {
      content = ErrorState(
          message: _error!, onRetry: () => _load(reset: true));
    } else if (_items.isEmpty) {
      content = EmptyState(
        icon: Icons.search_off,
        title: 'No matching requests within ${_radius.round()} km',
        message: 'Try a wider radius. We only show requests your blood group can help.',
        action: _radius < discoveryRadiiKm.last
            ? OutlinedButton(
                onPressed: () {
                  final next = discoveryRadiiKm.firstWhere((r) => r > _radius);
                  setState(() => _radius = next);
                  _load(reset: true);
                },
                child: const Text('Search wider'),
              )
            : null,
      );
    } else if (_mapView) {
      content = _RequestsMap(
        key: ValueKey('${loc.lat},${loc.lng},$_radius'),
        center: LatLng(loc.lat, loc.lng),
        radiusKm: _radius,
        items: _items,
        actionsFor: _actionsFor,
      );
    } else {
      content = RefreshIndicator(
        onRefresh: () => _load(reset: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
          children: [
            for (final d in _items)
              RequestCard(
                request: d.request,
                distanceKm: d.distanceKm,
                subtitle: d.request.patientName.isEmpty
                    ? null
                    : 'Patient: ${d.request.patientName}',
                onTap: () => openRequestTracking(context, d.request.id),
                actions: _actionsFor(d),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(_error!,
                    style: const TextStyle(color: AppColors.error)),
              ),
            if (_cursor != null)
              Center(
                child: _loadingMore
                    ? const Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator())
                    : OutlinedButton(
                        onPressed: () => _load(reset: false),
                        child: const Text('Load more'),
                      ),
              ),
          ],
        ),
      );
    }

    return Column(
      children: [
        filters,
        if (notEligible)
          const _Banner(
            icon: Icons.hourglass_top,
            text:
                'You are still in your 90-day rest period, so you cannot accept requests yet.',
          ),
        if (!user.isAvailable)
          const _Banner(
            icon: Icons.pause_circle_outline,
            text: 'You are marked as unavailable. Turn availability on from Home to accept.',
          ),
        Expanded(child: content),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.warning, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

double _zoomForRadius(double km) {
  if (km <= 5) return 12;
  if (km <= 10) return 11;
  if (km <= 25) return 9.8;
  if (km <= 50) return 8.8;
  return 7.8;
}

class _RequestsMap extends StatelessWidget {
  const _RequestsMap({
    super.key,
    required this.center,
    required this.radiusKm,
    required this.items,
    required this.actionsFor,
  });

  final LatLng center;
  final double radiusKm;
  final List<DiscoveredRequest> items;
  final List<Widget> Function(DiscoveredRequest) actionsFor;

  void _showDetails(BuildContext context, DiscoveredRequest d) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: RequestCard(
            request: d.request,
            distanceKm: d.distanceKm,
            onTap: () {
              Navigator.pop(ctx);
              openRequestTracking(context, d.request.id);
            },
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  openRequestTracking(context, d.request.id);
                },
                child: const Text('Details'),
              ),
              ...actionsFor(d).map((w) => w),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final located = items.where((d) => d.request.hasHospitalLocation).toList();
    return Stack(
      children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: center,
            initialZoom: _zoomForRadius(radiusKm),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.bloodbank',
            ),
            CircleLayer(circles: [
              CircleMarker(
                point: center,
                radius: radiusKm * 1000,
                useRadiusInMeter: true,
                color: AppColors.primaryRed.withValues(alpha: 0.06),
                borderColor: AppColors.primaryRed.withValues(alpha: 0.4),
                borderStrokeWidth: 1,
              ),
            ]),
            MarkerLayer(markers: [
              Marker(
                point: center,
                width: 22,
                height: 22,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.secondaryBlue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                  ),
                ),
              ),
              for (final d in located)
                Marker(
                  point: LatLng(d.request.hospitalLat!, d.request.hospitalLng!),
                  width: 44,
                  height: 44,
                  child: GestureDetector(
                    onTap: () => _showDetails(context, d),
                    child: Icon(Icons.location_on,
                        size: 44,
                        color: urgencyColor(d.request.urgencyLevel)),
                  ),
                ),
            ]),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
              onTap: () => launchUrl(
                  Uri.parse('https://openstreetmap.org/copyright')),
            ),
          ],
        ),
        if (located.length < items.length)
          Positioned(
            left: 12,
            right: 12,
            top: 8,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  '${items.length - located.length} request(s) have no map location. Switch to the list to see them.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ------------------------------------------------------------ Invitations

/// Live request doc for an id, rendered with [builder].
class _RequestLoader extends StatefulWidget {
  const _RequestLoader(
      {super.key, required this.requestId, required this.builder});
  final String requestId;
  final Widget Function(BuildContext, BloodRequestModel) builder;

  @override
  State<_RequestLoader> createState() => _RequestLoaderState();
}

class _RequestLoaderState extends State<_RequestLoader> {
  late final Stream<BloodRequestModel?> _stream =
      FirestoreService().streamRequest(widget.requestId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<BloodRequestModel?>(
      stream: _stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.error_outline),
              title: Text('This request could not be loaded.'),
            ),
          );
        }
        if (!snap.hasData) {
          return const Card(
            child: SizedBox(
                height: 80,
                child: Center(child: CircularProgressIndicator())),
          );
        }
        final r = snap.data;
        if (r == null) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.delete_outline),
              title: Text('This request is no longer available.'),
            ),
          );
        }
        return widget.builder(context, r);
      },
    );
  }
}

/// Opens (or creates) the pre-accept chat for an invitation (DATA_CONTRACT v4).
Future<void> _messageRequester(BuildContext context,
    {required String requestId, required String donorId}) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  try {
    final cid = await ChatService()
        .startPreAcceptChat(requestId: requestId, donorId: donorId);
    await nav.push(MaterialPageRoute<void>(
        builder: (_) => ChatScreen(conversationId: cid)));
  } on ServerActionException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not open the chat. Please try again.')));
  }
}

class _InvitationsTab extends StatelessWidget {
  const _InvitationsTab({required this.stream, required this.onRetry});
  final Stream<List<InviteInfo>> stream;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<InviteInfo>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(message: friendlyError(snap.error), onRetry: onRetry);
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final invites = snap.data!;
        if (invites.isEmpty) {
          return const EmptyState(
            icon: Icons.mail_outline,
            title: 'No invitations',
            message:
                'Requesters can invite you directly when your blood group matches. Invitations appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final inv in invites)
              _RequestLoader(
                key: ValueKey(inv.requestId),
                requestId: inv.requestId,
                builder: (context, r) => RequestCard(
                  request: r,
                  subtitle: inv.requesterName.isEmpty
                      ? 'You were invited to donate'
                      : '${inv.requesterName} invited you to donate',
                  onTap: () => openRequestTracking(context, r.id),
                  actions: r.requestStatus.isOpen
                      ? [
                          // v4: ask the requester something before accepting.
                          IconButton(
                            tooltip: 'Message',
                            onPressed: () => _messageRequester(context,
                                requestId: r.id, donorId: inv.donorId),
                            icon: const Icon(Icons.chat_bubble_outline),
                          ),
                          TextButton(
                            onPressed: () => declineRequestFlow(context,
                                requestId: r.id),
                            child: const Text('Decline'),
                          ),
                          ElevatedButton(
                            onPressed: () => acceptRequestFlow(context,
                                requestId: r.id, request: r),
                            child: const Text('Accept'),
                          ),
                        ]
                      : [
                          const Text('This request is closed.',
                              style:
                                  TextStyle(color: AppColors.textSecondary)),
                        ],
                ),
              ),
          ],
        );
      },
    );
  }
}

// ----------------------------------------------------------- My responses

class _ResponsesTab extends StatelessWidget {
  const _ResponsesTab({required this.stream, required this.onRetry});
  final Stream<List<CommitmentModel>> stream;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CommitmentModel>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(message: friendlyError(snap.error), onRetry: onRetry);
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = snap.data!;
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.assignment_outlined,
            title: 'No responses yet',
            message: 'Requests you accept appear here with their status.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            for (final c in items)
              _RequestLoader(
                key: ValueKey(c.requestId),
                requestId: c.requestId,
                builder: (context, r) => RequestCard(
                  request: r,
                  trailing: StatusChip(
                    label: commitmentStatusLabel(c.commitmentStatus),
                    color: commitmentColor(c.commitmentStatus),
                  ),
                  subtitle: c.isActive
                      ? commitmentNextStep(c.commitmentStatus)
                      : null,
                  onTap: () => openRequestTracking(context, c.requestId),
                ),
              ),
          ],
        );
      },
    );
  }
}

// --------------------------------------------------------- Active donation

class _ActiveTab extends StatelessWidget {
  const _ActiveTab({required this.stream, required this.onRetry});
  final Stream<List<CommitmentModel>> stream;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CommitmentModel>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorState(message: friendlyError(snap.error), onRetry: onRetry);
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final active = activeCommitment(snap.data!);
        if (active == null) {
          return const EmptyState(
            icon: Icons.favorite_border,
            title: 'No active donation',
            message:
                'When you accept a request, its steps and the requester\'s contact appear here.',
          );
        }
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            ActiveDonationCard(
                key: ValueKey(active.requestId), commitment: active),
          ],
        );
      },
    );
  }
}

/// The donor's current commitment with its next action.
class ActiveDonationCard extends StatefulWidget {
  const ActiveDonationCard({super.key, required this.commitment});
  final CommitmentModel commitment;

  @override
  State<ActiveDonationCard> createState() => _ActiveDonationCardState();
}

class _ActiveDonationCardState extends State<ActiveDonationCard> {
  final _fn = FunctionsService();
  late final Future<String?> _phone =
      FirestoreService().getRequestContactPhone(widget.commitment.requestId);
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done,
      {String? confirm}) async {
    if (confirm != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(confirm),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Yes')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(friendlyError(e)), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.commitment;
    final s = c.commitmentStatus;
    final step = commitmentStep(s);
    final id = c.requestId;

    return _RequestLoader(
      requestId: id,
      builder: (context, r) => Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BloodGroupBadge(r.bloodGroup),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.hospitalName,
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 16)),
                        if (r.hospitalAddress.isNotEmpty)
                          Text(r.hospitalAddress,
                              style: const TextStyle(
                                  color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  StatusChip(
                      label: commitmentStatusLabel(s),
                      color: commitmentColor(s)),
                ],
              ),
              const SizedBox(height: 16),
              _Steps(step: step),
              const SizedBox(height: 12),
              Text(commitmentNextStep(s),
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 12),
              FutureBuilder<String?>(
                future: _phone,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  final phone = snap.data;
                  if (phone == null || phone.isEmpty) {
                    return const Text(
                        'Contact number will appear here once shared.',
                        style: TextStyle(color: AppColors.textSecondary));
                  }
                  return OutlinedButton.icon(
                    icon: const Icon(Icons.call),
                    label: Text('Call requester ($phone)'),
                    onPressed: () =>
                        launchUrl(Uri(scheme: 'tel', path: phone)),
                  );
                },
              ),
              // v4: "I'm on my way" / live location / "I've arrived".
              DonorTravelPanel(request: r, commitment: c, compact: true),
              const Divider(height: 24),
              if (_busy)
                const Center(child: CircularProgressIndicator())
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => openRequestTracking(context, id),
                      child: const Text('Full details'),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.error),
                      onPressed: () => _run(() => _fn.withdraw(id),
                          'You have withdrawn. Thank you for letting them know.',
                          confirm:
                              'Withdraw from this donation? The unit will be offered to other donors.'),
                      child: const Text('Withdraw'),
                    ),
                    if (s == CommitmentStatus.accepted)
                      ElevatedButton(
                        onPressed: () => _run(() => _fn.agreeToDonate(id),
                            'Great — the requester has been told you are coming.'),
                        child: const Text('I agree to donate'),
                      ),
                    if (s == CommitmentStatus.agreed)
                      ElevatedButton(
                        onPressed: () => _run(() => _fn.markReady(id),
                            'The requester has been asked to confirm.',
                            confirm:
                                'Mark yourself ready? Do this when you are at the hospital or have donated.'),
                        child: const Text("I'm ready / donated"),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.step});
  final int step;

  static const _labels = ['Accepted', 'Agreed', 'Ready', 'Confirmed'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < _labels.length; i++) ...[
          Expanded(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor:
                      i <= step ? AppColors.primaryRed : AppColors.textLight,
                  child: Icon(i < step ? Icons.check : Icons.circle,
                      size: 12, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(_labels[i],
                    style: TextStyle(
                        fontSize: 11,
                        color: i <= step
                            ? AppColors.textPrimary
                            : AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
