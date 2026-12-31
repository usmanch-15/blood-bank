import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../controllers/auth_controller.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/paged_records.dart';
import '../requests/request_tracking_screen.dart';
import '../requests/request_list_screen.dart';
import '../notification/notification_history_screen.dart';
import '../settings/settings_screen.dart';
import '../maps/nearby_donors_map_screen.dart';
import 'blood_request_form_screen.dart';
import 'sos_emergency_screen.dart';
import '../communication/chat_inbox_screen.dart';

class ReceiverDashboardScreen extends StatefulWidget {
  const ReceiverDashboardScreen({super.key});
  @override
  State<ReceiverDashboardScreen> createState() =>
      _ReceiverDashboardScreenState();
}

class _ReceiverDashboardScreenState extends State<ReceiverDashboardScreen> {
  int _refresh = 0;

  Future<void> _open(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() => _refresh++);
  }

  Future<Map<String, int?>> _loadCounts(String? uid) async {
    if (uid == null) return const {'active': null, 'fulfilled': null};
    try {
      final db = FirebaseFirestore.instance.collection('blood_requests');
      final active =
          await db
              .where('requesterId', isEqualTo: uid)
              .where(
                'status',
                whereIn: ['pending', 'accepted', 'partially_fulfilled'],
              )
              .count()
              .get();
      final fulfilled =
          await db
              .where('requesterId', isEqualTo: uid)
              .where('status', isEqualTo: 'fulfilled')
              .count()
              .get();
      return {'active': active.count, 'fulfilled': fulfilled.count};
    } catch (_) {
      return const {'active': null, 'fulfilled': null};
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = (context.watch<AuthController>().currentUser?.name ?? '').trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final c = Theme.of(context).colorScheme;
    final okTone = AppColors.adaptiveSuccess(context);

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        leading: IconButton(
          tooltip: dashboardText(context, 'Switch mode', 'موڈ تبدیل کریں'),
          onPressed:
              () => Navigator.pushReplacementNamed(context, '/role-select'),
          icon: const Icon(Icons.swap_horiz_rounded),
        ),
        title: Text(dashboardText(context, 'Receiver home', 'وصول کنندہ ہوم')),
        actions: [
          ChatInboxButton(
            uid: uid,
            onPressed: () => _open(const ChatInboxScreen()),
          ),
          IconButton(
            tooltip: dashboardText(context, 'Notifications', 'اطلاعات'),
            onPressed: () => _open(const NotificationHistoryScreen()),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          IconButton(
            tooltip: dashboardText(context, 'Settings', 'ترتیبات'),
            onPressed: () => _open(const SettingsScreen()),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      bottomNavigationBar: FloatingGlassNavBar(
        selectedIndex: 0,
        onDestinationSelected: (i) {
          if (i == 1) _open(const RequestListScreen());
          if (i == 2) _open(const NearbyDonorsMapScreen());
          if (i == 3) _open(const SettingsScreen());
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: dashboardText(context, 'Home', 'ہوم'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.assignment_outlined),
            label: dashboardText(context, 'Requests', 'درخواستیں'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.map_outlined),
            label: dashboardText(context, 'Donors', 'عطیہ دہندگان'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            label: dashboardText(context, 'Settings', 'ترتیبات'),
          ),
        ],
      ),
      body: AmbientBackdrop(
        alignment: AlignmentDirectional.topEnd,
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async => setState(() => _refresh++),
            child: ListView(
              padding: dashboardInsets(context, bottom: 104),
              children: [
                // 1. Emergency blood request primary hero action with soft ambient illumination
                AmbientHeroCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.sm + 2,
                              vertical: AppSpacing.xs + 1,
                            ),
                            decoration: BoxDecoration(
                              color: c.primaryContainer,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusFull,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.favorite_rounded,
                                  size: 14,
                                  color: c.onPrimaryContainer,
                                ),
                                const SizedBox(width: AppSpacing.xs + 2),
                                Text(
                                  dashboardText(
                                    context,
                                    'HERE TO HELP',
                                    'مدد کے لیے حاضر',
                                  ),
                                  style: AppTypography.caption(context).copyWith(
                                    color: c.onPrimaryContainer,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        dashboardText(
                          context,
                          name.isEmpty ? 'Hello' : 'Hello, $name',
                          name.isEmpty ? 'سلام' : 'سلام، $name',
                        ),
                        style: AppTypography.display(context),
                      ),
                      const SizedBox(height: AppSpacing.xs + 2),
                      Text(
                        dashboardText(
                          context,
                          'Connect with compatible donors and track responses in real time.',
                          'موزوں عطیہ دہندگان سے رابطہ کریں اور درخواستوں کی صورتحال دیکھیں۔',
                        ),
                        style: AppTypography.body(
                          context,
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxl - 6),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton.icon(
                          onPressed:
                              () => _open(const BloodRequestFormScreen()),
                          icon: const Icon(Icons.add_rounded),
                          label: Text(
                            dashboardText(
                              context,
                              'Create blood request',
                              'خون کی درخواست بنائیں',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // 2. Request progress summary strip
              FutureBuilder<Map<String, int?>>(
                key: ValueKey('counts_$_refresh'),
                future: _loadCounts(uid),
                builder: (context, snap) {
                  final active = snap.data?['active'];
                  final fulfilled = snap.data?['fulfilled'];
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 460;
                      final width =
                          wide
                              ? (constraints.maxWidth - 12) / 2
                              : constraints.maxWidth;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            SizedBox(
                              width: width,
                              child: MetricStatCard(
                                label: dashboardText(
                                  context,
                                  'Active requests',
                                  'فعال درخواستیں',
                                ),
                                value: active == null ? '—' : '$active',
                                icon: Icons.pending_actions_rounded,
                                onTap: () => _open(const RequestListScreen()),
                              ),
                            ),
                            SizedBox(
                              width: width,
                              child: MetricStatCard(
                                label: dashboardText(
                                  context,
                                  'Fulfilled',
                                  'مکمل درخواستیں',
                                ),
                                value: fulfilled == null ? '—' : '$fulfilled',
                                icon: Icons.check_circle_outline_rounded,
                                accent: okTone,
                                onTap: () => _open(const RequestListScreen()),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),

              // 3. Urgent SOS panel with subtle ambient emergency illumination
              AmbientHeroCard(
                accentGlow: AppTheme.ambientEmergency(context),
                borderColor: c.error.withValues(alpha: 0.38),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: c.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.emergency_outlined,
                            color: c.onErrorContainer,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            dashboardText(
                              context,
                              'Need help urgently?',
                              'فوری مدد درکار ہے؟',
                            ),
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      dashboardText(
                        context,
                        'Send an SOS to nearby donors and follow their responses.',
                        'قریبی عطیہ دہندگان کو فوری اطلاع بھیجیں اور جوابات دیکھیں۔',
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: c.error,
                            foregroundColor: c.onError,
                          ),
                          onPressed: () => _open(const SosEmergencyScreen()),
                          icon: const Icon(Icons.sos_rounded),
                          label: Text(
                            dashboardText(
                              context,
                              'Start SOS',
                              'ایس او ایس شروع کریں',
                            ),
                          ),
                        ),
                        OutlinedButton(
                          onPressed:
                              () => _open(const RequestListScreen(mode: 'sos')),
                          child: Text(
                            dashboardText(
                              context,
                              'SOS status & history',
                              'ایس او ایس کی صورتحال',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 4. Nearby donor discovery action
              DashboardAction(
                title: dashboardText(
                  context,
                  'Find nearby donors',
                  'قریبی عطیہ دہندگان',
                ),
                subtitle: dashboardText(
                  context,
                  'Explore compatible donors on the map.',
                  'نقشے پر موزوں عطیہ دہندگان تلاش کریں۔',
                ),
                icon: Icons.travel_explore_rounded,
                onTap: () => _open(const NearbyDonorsMapScreen()),
              ),

              // 5. Recent requests & active status
              DashboardHeading(
                dashboardText(context, 'Your requests', 'آپ کی درخواستیں'),
                action: dashboardText(context, 'View all', 'سب دیکھیں'),
                onTap: () => _open(const RequestListScreen()),
              ),
              if (uid != null)
                PagedRecords(
                  key: ValueKey(_refresh),
                  shrinkWrap: true,
                  query: FirebaseFirestore.instance
                      .collection('blood_requests')
                      .where('requesterId', isEqualTo: uid)
                      .orderBy('createdAt', descending: true),
                  emptyMessage: dashboardText(
                    context,
                    'No requests yet. Create a request to start finding donors.',
                    'ابھی کوئی درخواست نہیں۔ عطیہ دہندگان تلاش کرنے کے لیے درخواست بنائیں۔',
                  ),
                  itemBuilder:
                      (context, doc) => OpportunityCard(
                        data: doc.data(),
                        action: dashboardText(
                          context,
                          'Track request & donors',
                          'درخواست اور عطیہ دہندگان دیکھیں',
                        ),
                        onTap:
                            () =>
                                _open(RequestTrackingScreen(requestId: doc.id)),
                      ),
                ),
            ],
          ),
        ),
        ),
      ),
    );
  }
}
