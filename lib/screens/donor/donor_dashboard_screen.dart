import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../../models/commitment_model.dart';
import '../../models/user_model.dart';
import '../../services/app_mode_service.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../services/functions_service.dart';
import '../../utils/eligibility_checker.dart';
import '../../utils/reward_tiers.dart';
import '../auth/auth_gate.dart';
import '../communication/chat_inbox_screen.dart';
import '../settings/settings_screen.dart';
import 'blood_requests_hub.dart';
import 'donation_history_screen.dart';
import 'donor_logic.dart';
import 'donor_navigation.dart';
import 'donor_profile_screen.dart';
import 'eligibility_status_screen.dart';
import 'rewards_screen.dart';
import 'schedule_donation_screen.dart' show UpcomingAppointmentCard;
import 'widgets/awareness_banners.dart';
import 'widgets/donor_widgets.dart';

/// Donor home with bottom tabs: Home · Requests · History · Profile.
class DonorDashboardScreen extends StatefulWidget {
  const DonorDashboardScreen({super.key});

  @override
  State<DonorDashboardScreen> createState() => _DonorDashboardScreenState();
}

class _DonorDashboardScreenState extends State<DonorDashboardScreen> {
  final _db = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<UserModel?>? _userStream =
      _uid == null ? null : _db.streamUser(_uid);

  final _hubKey = GlobalKey<BloodRequestsHubState>();
  final _profileKey = GlobalKey<DonorProfileScreenState>();
  int _tab = 0;

  /// Tabs are built on first visit (avoids network calls for unseen tabs).
  final Set<int> _visited = {0};

  void _select(int tab) => setState(() {
        _tab = tab;
        _visited.add(tab);
      });

  List<Widget> _actions(String uid) => [
        IconButton(
          tooltip: context.l10n.t('mode.switchToReceiver'),
          icon: const Icon(Icons.swap_horiz),
          onPressed: _switchMode,
        ),
        ChatInboxButton(uid: uid),
        NotificationBell(uid: uid),
        IconButton(
          tooltip: context.l10n.t('settings.title'),
          icon: const Icon(Icons.settings_outlined),
          onPressed: _openSettings,
        ),
      ];

  Future<void> _openSettings() async {
    final ok = await _profileKey.currentState?.confirmDiscard() ?? true;
    if (!ok || !mounted) return;
    await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
  }

  Future<void> _switchMode() async {
    final ok = await _profileKey.currentState?.confirmDiscard() ?? true;
    if (!ok || !mounted) return;
    await AppModeService.switchMode(context, to: AppMode.receiver);
  }

  void _goTo(int tab, {int? hubTab}) {
    _select(tab);
    if (hubTab != null) {
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _hubKey.currentState?.showTab(hubTab));
    }
  }

  Future<void> _onBack() async {
    if (_tab == 3) {
      final ok = await _profileKey.currentState?.confirmDiscard() ?? true;
      if (!ok || !mounted) return;
    }
    _select(0);
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null || _userStream == null) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.lock_outline,
          title: context.l10n.t('donor.signedOut'),
          action: ElevatedButton(
            onPressed: () => AppRoutes.restart(context),
            child: Text(context.l10n.t('auth.signIn')),
          ),
        ),
      );
    }

    return StreamBuilder<UserModel?>(
      stream: _userStream,
      builder: (context, snap) {
        final user = snap.data;
        final actions = _actions(uid);

        if (snap.hasError && user == null) {
          return Scaffold(
            appBar: AppBar(
                title: Text(context.l10n.t('app.name')),
                automaticallyImplyLeading: false),
            body: ErrorState(
              message: context.l10n.m(friendlyError(snap.error)),
              onRetry: () => setState(() => _userStream = _db.streamUser(uid)),
            ),
          );
        }
        if (snap.connectionState == ConnectionState.active && user == null) {
          return Scaffold(
            appBar: AppBar(
                title: Text(context.l10n.t('app.name')),
                automaticallyImplyLeading: false),
            body: EmptyState(
              icon: Icons.person_off,
              title: context.l10n.t('donor.profileNotFound'),
              message: context.l10n.t('donor.profileNotFound.body'),
              action: ElevatedButton(
                onPressed: () async {
                  await AuthService().signOut();
                  if (context.mounted) AppRoutes.restart(context);
                },
                child: Text(context.l10n.t('signOut.action')),
              ),
            ),
          );
        }

        return PopScope(
          canPop: _tab == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _onBack();
          },
          child: Scaffold(
            body: IndexedStack(
              index: _tab,
              children: [
                _HomeTab(
                  user: user,
                  uid: uid,
                  actions: actions,
                  onOpenTab: _goTo,
                ),
                if (_visited.contains(1))
                  BloodRequestsHub(
                    key: _hubKey,
                    user: user,
                    embedded: true,
                    actions: actions,
                    onOpenProfile: () => _goTo(3),
                  )
                else
                  const SizedBox.shrink(),
                if (_visited.contains(2))
                  DonationHistoryScreen(embedded: true, actions: actions)
                else
                  const SizedBox.shrink(),
                if (_visited.contains(3))
                  DonorProfileScreen(
                      key: _profileKey,
                      user: user,
                      embedded: true,
                      actions: actions)
                else
                  const SizedBox.shrink(),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: _select,
              destinations: [
                NavigationDestination(
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon: const Icon(Icons.home),
                    label: context.l10n.t('nav.home')),
                NavigationDestination(
                    icon: const Icon(Icons.bloodtype_outlined),
                    selectedIcon: const Icon(Icons.bloodtype),
                    label: context.l10n.t('nav.requests')),
                NavigationDestination(
                    icon: const Icon(Icons.history),
                    label: context.l10n.t('nav.history')),
                NavigationDestination(
                    icon: const Icon(Icons.person_outline),
                    selectedIcon: const Icon(Icons.person),
                    label: context.l10n.t('nav.profile')),
              ],
            ),
          ),
        );
      },
    );
  }
}

// --------------------------------------------------------------------- Home

class _HomeTab extends StatefulWidget {
  const _HomeTab({
    required this.user,
    required this.uid,
    required this.actions,
    required this.onOpenTab,
  });

  final UserModel? user;
  final String uid;
  final List<Widget> actions;
  final void Function(int tab, {int? hubTab}) onOpenTab;

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  final _db = FirestoreService();
  final _fn = FunctionsService();
  late final Stream<List<CommitmentModel>> _commitments =
      _fn.streamMyCommitments(widget.uid);
  late final Stream<List<InviteInfo>> _invites =
      _fn.streamMyInvites(widget.uid);

  Future<PagedResult>? _nearby;
  String? _nearbyKey;
  bool _savingAvailability = false;

  void _ensureNearby(UserModel u) {
    final lat = u.approxLat, lng = u.approxLng;
    if (lat == null || lng == null) {
      _nearby = null;
      _nearbyKey = null;
      return;
    }
    final key = '$lat,$lng,${u.bloodGroup}';
    if (key == _nearbyKey) return;
    _nearbyKey = key;
    _nearby = _fn.discoverRequests(lat: lat, lng: lng, radiusKm: 25, limit: 3);
  }

  Future<void> _setAvailable(bool value) async {
    setState(() => _savingAvailability = true);
    try {
      await _db.updateUser(widget.uid, {'isAvailable': value});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                '${context.l10n.t('donor.availabilityFailed')} ${context.l10n.m(friendlyError(e))}')));
      }
    } finally {
      if (mounted) setState(() => _savingAvailability = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.t('app.name')),
        automaticallyImplyLeading: false,
        actions: widget.actions,
      ),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : _body(user),
    );
  }

  Widget _body(UserModel user) {
    final l = context.l10n;
    _ensureNearby(user);
    final eligible = EligibilityChecker.isEligible(user.lastDonationDate);
    final daysLeft = EligibilityChecker.daysUntilEligible(user.lastDonationDate);
    final tier = TierProgress.forPoints(user.lifetimePoints);

    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _nearbyKey = null);
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Greeting + blood group
          Row(
            children: [
              BloodGroupBadge(user.bloodGroup, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        user.name.trim().isEmpty
                            ? l.m(greetingFor(DateTime.now()))
                            : l.t('donor.greeting', {
                                'greeting': l.m(greetingFor(DateTime.now())),
                                'name': firstName(user.name),
                              }),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.bold)),
                    Text(
                      user.bloodGroup == null
                          ? l.t('donor.setBloodGroup')
                          : l.t('donor.bloodGroupIs', {'group': user.bloodGroup}),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Admin awareness banners (hidden when none are live)
          const AwarenessBanners(),

          // Availability + eligibility
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: user.isAvailable,
                  onChanged: _savingAvailability ? null : _setAvailable,
                  title: Text(l.t('settings.available')),
                  subtitle: Text(user.isAvailable
                      ? l.t('settings.available.on')
                      : l.t('settings.available.off')),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    eligible ? Icons.check_circle : Icons.hourglass_top,
                    color: eligible ? AppColors.success : AppColors.warning,
                  ),
                  title: Text(eligible
                      ? l.t('donor.eligible')
                      : l.tp('donor.nextDonationIn', daysLeft)),
                  subtitle: Text(l.t('donor.basedOnRule')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const EligibilityStatusScreen())),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          UpcomingAppointmentCard(uid: user.uid),
          _NextStepCard(stream: _commitments, onOpenHub: widget.onOpenTab),
          _InvitesPreview(stream: _invites, onOpenTab: widget.onOpenTab),

          // Nearby
          const SizedBox(height: 8),
          _sectionHeader(l.t('donor.nearby'),
              onMore: () => widget.onOpenTab(1, hubTab: 0)),
          _nearbyPreview(user),

          // Stats
          const SizedBox(height: 16),
          _sectionHeader(l.t('donor.contribution')),
          Card(
            child: InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const RewardsScreen())),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Expanded(
                            child: _stat('${user.totalDonations}',
                                l.t('donor.stat.donations'))),
                        Expanded(
                            child: _stat('${user.rewardPoints}',
                                l.t('donor.stat.points'))),
                        Expanded(
                            child: _stat(l.rewardTier(tier.tier),
                                l.t('donor.stat.tier'),
                            color: tierColor(tier.tier))),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: tier.fraction,
                      minHeight: 6,
                      semanticsLabel: l.t('donor.tierProgress'),
                      borderRadius: BorderRadius.circular(6),
                      color: tierColor(tier.tier),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tier.nextTier == null
                          ? l.t('donor.topTier')
                          : l.t('donor.pointsToNext', {
                              'points': tier.pointsToNext,
                              'tier': l.rewardTier(tier.nextTier!),
                            }),
                      style: TextStyle(
                          fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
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

  Widget _sectionHeader(String title, {VoidCallback? onMore}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            if (onMore != null)
              TextButton(
                  onPressed: onMore,
                  child: Text(context.l10n.t('common.viewAll'))),
          ],
        ),
      );

  Widget _stat(String value, String label, {Color? color}) => Column(
        children: [
          Text(value,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color ?? AppColors.primaryRed)),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      );

  Widget _nearbyPreview(UserModel user) {
    final l = context.l10n;
    final future = _nearby;
    if (future == null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.location_off),
          title: Text(l.t('settings.shareLocation')),
          subtitle: Text(l.t('donor.shareLocation.subtitle')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => widget.onOpenTab(3),
        ),
      );
    }
    return FutureBuilder<PagedResult>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Card(
              child: SizedBox(
                  height: 72,
                  child: Center(child: CircularProgressIndicator())));
        }
        if (snap.hasError) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_off),
              title: Text(l.t('donor.nearbyFailed')),
              subtitle: Text(l.m(friendlyError(snap.error))),
              trailing: IconButton(
                tooltip: l.t('common.retry'),
                icon: const Icon(Icons.refresh),
                onPressed: () => setState(() => _nearbyKey = null),
              ),
            ),
          );
        }
        final items = snap.data!.items.map(DiscoveredRequest.fromMap).toList();
        if (items.isEmpty) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.check_circle_outline,
                  color: AppColors.success),
              title: Text(l.t('donor.nearbyEmpty', {'km': 25})),
              subtitle: Text(l.t('donor.nearbyEmpty.body')),
            ),
          );
        }
        return Column(
          children: [
            for (final d in items)
              RequestCard(
                request: d.request,
                distanceKm: d.distanceKm,
                onTap: () => openRequestTracking(context, d.request.id),
              ),
          ],
        );
      },
    );
  }
}

class _NextStepCard extends StatelessWidget {
  const _NextStepCard({required this.stream, required this.onOpenHub});
  final Stream<List<CommitmentModel>> stream;
  final void Function(int tab, {int? hubTab}) onOpenHub;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CommitmentModel>>(
      stream: stream,
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final active = activeCommitment(snap.data!);
        if (active == null) return const SizedBox.shrink();
        final s = active.commitmentStatus;
        final l = context.l10n;
        return Card(
          color: AppColors.primaryRed.withValues(alpha: 0.06),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
                color: AppColors.primaryRed.withValues(alpha: 0.3)),
          ),
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: const Icon(Icons.directions_run,
                color: AppColors.primaryRed),
            title: Text(l.t('donor.nextStep'),
                style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                StatusChip(
                    label: l.commitmentStatus(s),
                    color: commitmentColor(s)),
                const SizedBox(height: 4),
                Text(l.m(commitmentNextStep(s))),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => openRequestTracking(context, active.requestId),
          ),
        );
      },
    );
  }
}

class _InvitesPreview extends StatelessWidget {
  const _InvitesPreview({required this.stream, required this.onOpenTab});
  final Stream<List<InviteInfo>> stream;
  final void Function(int tab, {int? hubTab}) onOpenTab;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<InviteInfo>>(
      stream: stream,
      builder: (context, snap) {
        final invites = snap.data ?? const <InviteInfo>[];
        if (invites.isEmpty) return const SizedBox.shrink();
        final first = invites.first;
        final l = context.l10n;
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          child: ListTile(
            leading: Badge(
              label: Text('${invites.length}'),
              child: const Icon(Icons.mail, color: AppColors.primaryRed),
            ),
            title: Text(l.tp('donor.invitations', invites.length)),
            subtitle: Text(first.requesterName.isEmpty
                ? l.t('donor.invitedBySomeone')
                : l.t('donor.invitedBy', {'name': first.requesterName})),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => onOpenTab(1, hubTab: 1),
          ),
        );
      },
    );
  }
}
