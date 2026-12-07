import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../models/blood_request_model.dart';
import '../../models/user_model.dart';
import '../../services/app_mode_service.dart';
import '../../services/firestore_service.dart';
import '../../widgets/osm_map.dart';
import '../communication/chat_inbox_screen.dart';
import '../maps/nearby_donors_map_screen.dart';
import '../requests/request_tracking_logic.dart';
import '../requests/request_tracking_screen.dart';
import '../settings/settings_screen.dart';
import 'blood_request_form_screen.dart';
import 'receiver_logic.dart';
import 'sos_emergency_screen.dart';
import 'sos_status_screen.dart';

/// Receiver home with tabs: Home, Requests, Donors (map), Settings.
class ReceiverDashboardScreen extends StatefulWidget {
  const ReceiverDashboardScreen({super.key});

  @override
  State<ReceiverDashboardScreen> createState() => _ReceiverDashboardScreenState();
}

class _ReceiverDashboardScreenState extends State<ReceiverDashboardScreen> {
  final _firestore = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late final Stream<List<BloodRequestModel>> _myRequests = _uid == null
      ? Stream.value(const <BloodRequestModel>[])
      : _firestore.streamMyRequests(_uid);
  late final Stream<UserModel?> _me =
      _uid == null ? Stream.value(null) : _firestore.streamUser(_uid);

  int _tab = 0;

  /// Tabs are built on first visit (the map asks for location).
  final Set<int> _visited = {0};
  bool _switching = false;

  static const _titleKeys = ['app.name', 'receiver.title.requests', 'receiver.title.donors', 'settings.title'];

  void _goTab(int i) => setState(() {
        _tab = i;
        _visited.add(i);
      });

  Future<void> _switchMode() async {
    if (_switching) return;
    setState(() => _switching = true);
    await AppModeService.switchMode(context, to: AppMode.donor);
    if (mounted) setState(() => _switching = false);
  }

  void _openForm() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const BloodRequestFormScreen()));

  void _openSos() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const SosEmergencyScreen()));

  void _openSosStatus(String id) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SosStatusScreen(sosId: id, requestId: id)));

  void _openRequest(String id) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => RequestTrackingScreen(requestId: id)));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l.t(_titleKeys[_tab])),
        actions: [
          if (_uid != null) ChatInboxButton(uid: _uid),
          IconButton(
            tooltip: l.t('mode.switchToDonor'),
            onPressed: _switching ? null : _switchMode,
            icon: const Icon(Icons.swap_horiz),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          _visited.contains(0) ? _homeTab() : const SizedBox.shrink(),
          _visited.contains(1) ? _requestsTab() : const SizedBox.shrink(),
          _visited.contains(2)
              ? const NearbyDonorsMapScreen(showAppBar: false)
              : const SizedBox.shrink(),
          _visited.contains(3) ? _settingsTab() : const SizedBox.shrink(),
        ],
      ),
      floatingActionButton: _tab == 1
          ? FloatingActionButton.extended(
              onPressed: _openForm,
              icon: const Icon(Icons.add),
              label: Text(l.t('receiver.newRequest')),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _goTab,
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: l.t('nav.home')),
          NavigationDestination(
              icon: const Icon(Icons.assignment_outlined),
              selectedIcon: const Icon(Icons.assignment),
              label: l.t('nav.requests')),
          NavigationDestination(
              icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map), label: l.t('nav.donors')),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: l.t('nav.settings')),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ home

  Widget _homeTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StreamBuilder<UserModel?>(
          stream: _me,
          builder: (context, snap) {
            final name = snap.data?.name.trim() ?? '';
            final first = name.isEmpty ? '' : name.split(' ').first;
            return Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(first.isEmpty ? context.l10n.t('rx.hello') : context.l10n.t('rx.helloName', {'name': first}),
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(context.l10n.t('rx.tagline'),
                      style: const TextStyle(color: Colors.white70)),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        // Active SOS: lets the receiver get back to the SOS status screen.
        StreamBuilder<List<BloodRequestModel>>(
          stream: _myRequests,
          builder: (context, snap) {
            final active = activeSosRequests(snap.data ?? const []);
            final l = context.l10n;
            return Column(
              children: [
                for (final r in active)
                  Card(
                    color: AppColors.warning,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: const Icon(Icons.sos, color: Colors.black87, size: 32),
                      title: Text(l.t('rx.sosActiveTitle'),
                          style: const TextStyle(
                              color: Colors.black87, fontWeight: FontWeight.bold)),
                      subtitle: Text(
                          l.t('rx.sosActiveBody',
                              {'group': r.bloodGroup, 'hospital': r.hospitalName}),
                          style: const TextStyle(color: Colors.black87)),
                      trailing: const Icon(Icons.chevron_right, color: Colors.black87),
                      onTap: () => _openSosStatus(r.id),
                    ),
                  ),
              ],
            );
          },
        ),
        Card(
          color: AppColors.primaryDarkRed,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _openSos,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(Icons.sos, color: Colors.white, size: 40),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.l10n.t('rx.sosTitle'),
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        Text(context.l10n.t('rx.sosSubtitle'),
                            style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ActionCard(
                icon: Icons.add_circle_outline,
                title: context.l10n.t('rx.createRequest'),
                onTap: _openForm,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ActionCard(
                icon: Icons.person_search_outlined,
                title: context.l10n.t('rx.findDonors'),
                onTap: () => _goTab(2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: Text(context.l10n.t('rx.activeRequests'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            ),
            TextButton(onPressed: () => _goTab(1), child: Text(context.l10n.t('common.viewAll'))),
          ],
        ),
        StreamBuilder<List<BloodRequestModel>>(
          stream: _myRequests,
          builder: (context, snap) {
            if (snap.hasError) {
              return _EmptyState(
                icon: Icons.error_outline,
                text: context.l10n.t('rx.loadError'),
              );
            }
            if (!snap.hasData) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final active = snap.data!
                .where((r) => r.requestStatus.isOpen && !isRequestExpired(r))
                .take(3)
                .toList();
            if (active.isEmpty) {
              return _EmptyState(
                icon: Icons.bloodtype_outlined,
                text: context.l10n.t('rx.noActive'),
                action: TextButton(onPressed: _openForm, child: Text(context.l10n.t('rx.createARequest'))),
              );
            }
            return Column(
              children: [
                for (final r in active) _RequestCard(request: r, onTap: () => _openRequest(r.id)),
              ],
            );
          },
        ),
      ],
    );
  }

  // -------------------------------------------------------------- requests

  Widget _requestsTab() {
    return StreamBuilder<List<BloodRequestModel>>(
      stream: _myRequests,
      builder: (context, snap) {
        if (snap.hasError) {
          return _EmptyState(
            icon: Icons.error_outline,
            text: context.l10n.t('rx.loadError'),
          );
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final list = snap.data!;
        if (list.isEmpty) {
          return Center(
            child: _EmptyState(
              icon: Icons.assignment_outlined,
              text: context.l10n.t('rx.noRequests'),
              action: FilledButton.icon(
                onPressed: _openForm,
                icon: const Icon(Icons.add),
                label: Text(context.l10n.t('rx.createRequest')),
              ),
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 96),
          itemCount: list.length,
          itemBuilder: (_, i) => _RequestCard(request: list[i], onTap: () => _openRequest(list[i].id)),
        );
      },
    );
  }

  // -------------------------------------------------------------- settings

  Widget _settingsTab() => const SettingsScreen(embedded: true);
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.icon, required this.title, required this.onTap});
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(icon, color: AppColors.primaryRed, size: 32),
              const SizedBox(height: 8),
              Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.onTap});
  final BloodRequestModel request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final l = context.l10n;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: BloodGroupBadge(bloodGroup: r.bloodGroup, size: 44),
        title: Text(
          '${r.patientName.isEmpty ? l.t('rx.request') : r.patientName}${r.isSos ? ' · SOS' : ''}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.hospitalName, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              l.t('rx.unitsBy', {
                'done': r.unitsFulfilled,
                'needed': r.unitsNeeded,
                'date': DateFormat('d MMM, h:mm a', l.localeName).format(r.requiredBy),
              }),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            RequestStatusChip(request: r),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 48, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}
