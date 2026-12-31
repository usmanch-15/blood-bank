import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../constants/app_spacing.dart';
import '../../../services/auth_service.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/premium_states.dart';
import '../../auth/login_screen.dart';
import '../../settings/my_reports_screen.dart';
import 'admin_analytics_g2_screen.dart';
import 'admin_audit_screen.dart';
import 'admin_awareness_banners.dart';
import 'admin_web_donations.dart';
import 'admin_web_flagged_reports.dart';
import 'admin_web_hospitals.dart';
import 'admin_web_notifications.dart';
import 'admin_web_reports.dart';
import 'admin_web_requests.dart';
import 'admin_web_review_screens.dart';
import 'admin_web_rewards.dart';
import 'admin_web_users.dart';
import 'widgets/admin_console_ui.dart';

/// Admin Console sidebar and surface tokens.
class _T {
  static const ink = Color(0xFF12141C);
  static const inkPanel = Color(0xFF1B1E29);
  static const inkBorder = Color(0xFF262A38);
  static const crimson = AppColors.primaryRed;
  static const crimsonDeep = AppColors.primaryRedDeep;
  static const slate400 = Color(0xFF9CA3AF);
  static const emerald = AppColors.secondaryGreen;
  static const azure = AppColors.secondaryBlue;
}

class AdminWebDashboard extends StatefulWidget {
  const AdminWebDashboard({super.key});

  @override
  State<AdminWebDashboard> createState() => _AdminWebDashboardState();
}

class _AdminWebDashboardState extends State<AdminWebDashboard>
    with SingleTickerProviderStateMixin {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _selectedIndex = 0;
  late final AnimationController _sectionController;

  late final List<Widget> _screens;

  static const _sections = [
    ('Dashboard', Icons.space_dashboard_rounded),
    ('Users', Icons.people_alt_rounded),
    ('Blood Requests', Icons.bloodtype_rounded),
    ('Analytics', Icons.insights_rounded),
    ('Donations', Icons.favorite_rounded),
    ('Reports', Icons.flag_rounded),
    ('Emergency Review', Icons.warning_amber_rounded),
    ('Verification Review', Icons.verified_user_rounded),
    ('Flagged / Reports', Icons.report_problem_rounded),
    ('Notifications', Icons.notifications_rounded),
    ('Support', Icons.support_agent),
    ('Audit & Export', Icons.history),
    ('Awareness Banners', Icons.campaign_outlined),
    ('Hospitals & Drives', Icons.local_hospital_outlined),
    ('Rewards & Redemptions', Icons.redeem),
  ];

  @override
  void initState() {
    super.initState();
    _sectionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    )..forward();
    _screens = [
      const _DashboardHome(),
      AdminWebUsers(),
      AdminWebRequests(),
      const AdminAnalyticsG2Screen(),
      AdminWebDonations(),
      AdminWebReports(),
      const AdminEmergencyReviewScreen(),
      const AdminVerificationReviewScreen(),
      const AdminFlaggedReportsScreen(),
      AdminWebNotifications(),
      const MyReportsScreen(admin: true),
      const AdminAuditScreen(),
      const AdminAwarenessBanners(),
      const AdminWebHospitals(),
      const AdminWebRewards(),
    ];
  }

  @override
  void dispose() {
    _sectionController.dispose();
    super.dispose();
  }

  void _logout() async {
    await AuthService().signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width > 900;

    return Scaffold(
      key: _scaffoldKey,
      drawer:
          isWide
              ? null
              : Drawer(
                backgroundColor: _T.ink,
                child: SafeArea(
                  child: _Sidebar(
                    selectedIndex: _selectedIndex,
                    sections: _sections,
                    onTap: (i) {
                      Navigator.pop(context);
                      _selectSection(i);
                    },
                    onLogout: _logout,
                  ),
                ),
              ),
      body:
          isWide
              ? Row(
                children: [
                  _Sidebar(
                    selectedIndex: _selectedIndex,
                    sections: _sections,
                    onTap: _selectSection,
                    onLogout: _logout,
                  ),
                  Expanded(
                    child: Column(
                      children: [
                        _TopBar(title: _sections[_selectedIndex].$1),
                        Expanded(child: _animatedScreen),
                      ],
                    ),
                  ),
                ],
              )
              : Column(
                children: [
                  _TopBar(
                    title: _sections[_selectedIndex].$1,
                    compact: true,
                    onOpenMenu: () => _scaffoldKey.currentState?.openDrawer(),
                    onLogout: _logout,
                  ),
                  Expanded(child: _animatedScreen),
                ],
              ),
    );
  }

  Widget get _animatedScreen => FadeTransition(
    opacity: CurvedAnimation(parent: _sectionController, curve: Curves.easeOut),
    child: SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.02, 0),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(parent: _sectionController, curve: Curves.easeOutCubic),
      ),
      child: _screens[_selectedIndex],
    ),
  );

  void _selectSection(int index) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
    _sectionController
      ..reset()
      ..forward();
  }
}

// ─── Sidebar ────────────────────────────────────────────────────────────
class _Sidebar extends StatelessWidget {
  final int selectedIndex;
  final List<(String, IconData)> sections;
  final ValueChanged<int> onTap;
  final VoidCallback onLogout;

  const _Sidebar({
    required this.selectedIndex,
    required this.sections,
    required this.onTap,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final email = FirebaseAuth.instance.currentUser?.email ?? 'admin';
    final initial = email.isNotEmpty ? email[0].toUpperCase() : 'A';

    return Container(
      width: 248,
      color: _T.ink,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Brand mark ──
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [_T.crimson, _T.crimsonDeep],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Center(
                    child: Text(
                      'BC',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Blood Connect',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const Text(
                        'ADMIN CONSOLE',
                        style: TextStyle(
                          color: _T.slate400,
                          fontWeight: FontWeight.w600,
                          fontSize: 10,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(color: _T.inkBorder, height: 1),
          const SizedBox(height: 12),

          // Nav items
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'MENU',
              style: TextStyle(
                color: _T.slate400,
                fontWeight: FontWeight.w700,
                fontSize: 10,
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: List.generate(sections.length, (i) {
                  final selected = selectedIndex == i;
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 2,
                    ),
                    child: Material(
                      color: selected ? _T.inkPanel : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        hoverColor: _T.inkPanel.withValues(alpha: 0.6),
                        onTap: () => onTap(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 150),
                                width: 3,
                                height: 16,
                                decoration: BoxDecoration(
                                  color:
                                      selected
                                          ? _T.crimson
                                          : Colors.transparent,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 11),
                              Icon(
                                sections[i].$2,
                                size: 19,
                                color: selected ? Colors.white : _T.slate400,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  sections[i].$1,
                                  style: TextStyle(
                                    color:
                                        selected ? Colors.white : _T.slate400,
                                    fontWeight:
                                        selected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                              if (sections[i].$1 == 'Emergency Review' ||
                                  sections[i].$1 == 'Verification Review' ||
                                  sections[i].$1 == 'Flagged / Reports')
                                _AdminPendingBadge(kind: sections[i].$1),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),

          const Divider(color: _T.inkBorder, height: 1),

          // Account footer
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: _T.crimson.withValues(alpha: 0.18),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: _T.crimson,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    email,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Sign out',
                  icon: const Icon(
                    Icons.logout_rounded,
                    size: 18,
                    color: _T.slate400,
                  ),
                  onPressed: onLogout,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Top bar ────────────────────────────────────────────────────────────
class _TopBar extends StatelessWidget {
  final String title;
  final bool compact;
  final VoidCallback? onOpenMenu;
  final VoidCallback? onLogout;

  const _TopBar({
    required this.title,
    this.compact = false,
    this.onOpenMenu,
    this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final liveColor = AppColors.adaptiveSuccess(context);
    return AdminGlassBar(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxl,
        vertical: AppSpacing.sm,
      ),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
          if (compact) ...[
            IconButton(
              tooltip: 'Open menu',
              onPressed: onOpenMenu,
              icon: const Icon(Icons.menu_rounded),
            ),
            const SizedBox(width: 4),
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [_T.crimson, _T.crimsonDeep],
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Center(
                child: Text(
                  'BC',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Admin Console',
                  style: t.labelSmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: liveColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: liveColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Live data',
                  style: t.labelSmall?.copyWith(
                    color: liveColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (compact) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Sign out',
              icon: Icon(Icons.logout_rounded, color: c.onSurfaceVariant),
              onPressed: onLogout,
            ),
          ],
        ],
        ),
      ),
    );
  }
}

// ─── Section header helper ────────────────────────────────────────────
Widget _sectionHeader(
  BuildContext context,
  String eyebrow,
  String title, {
  bool live = false,
}) {
  final c = Theme.of(context).colorScheme;
  final t = Theme.of(context).textTheme;
  final liveColor = AppColors.adaptiveSuccess(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                eyebrow,
                style: t.labelSmall?.copyWith(
                  color: c.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
        if (live)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: liveColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Live',
                style: t.labelSmall?.copyWith(
                  color: liveColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class _DashboardHome extends StatefulWidget {
  const _DashboardHome();

  @override
  State<_DashboardHome> createState() => _DashboardHomeState();
}

class _DashboardHomeState extends State<_DashboardHome> {
  Future<Map<String, int>> _fetchStats() async {
    final db = FirebaseFirestore.instance;

    final users = await db.collection('users').count().get();
    final requests = await db.collection('blood_requests').count().get();
    final donations = await db.collection('donations').count().get();

    return {
      'users': users.count ?? 0,
      'requests': requests.count ?? 0,
      'donations': donations.count ?? 0,
      'activeUsers': users.count ?? 0,
    };
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminAmbientHero(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(context, 'OVERVIEW', 'At a glance', live: true),
                FutureBuilder<Map<String, int>>(
                  future: _fetchStats(),
                  builder: (context, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const PremiumLoading(rows: 2);
                    }
                    if (snap.hasError) {
                      return PremiumErrorState(
                        message: AppFeedback.message(snap.error!),
                        onRetry: () => setState(() {}),
                      );
                    }
                    final data =
                        snap.data ??
                        {
                          'users': 0,
                          'requests': 0,
                          'donations': 0,
                          'activeUsers': 0,
                        };

                    return Wrap(
                      spacing: 16,
                      runSpacing: 16,
                      children: [
                        AdminMetricCard(
                          label: 'Total Users',
                          value: '${data['users']}',
                          icon: Icons.people_alt_rounded,
                          color: _T.azure,
                        ),
                        AdminMetricCard(
                          label: 'Blood Requests',
                          value: '${data['requests']}',
                          icon: Icons.bloodtype_rounded,
                          color: _T.crimson,
                        ),
                        AdminMetricCard(
                          label: 'Donations',
                          value: '${data['donations']}',
                          icon: Icons.favorite_rounded,
                          color: _T.emerald,
                        ),
                        AdminMetricCard(
                          label: 'Active Users',
                          value: '${data['activeUsers']}',
                          icon: Icons.verified_user_rounded,
                          color: _T.emerald,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),
          _sectionHeader(
            context,
            'ACTIVITY',
            'Recent blood requests',
            live: true,
          ),

          _ListPanel(
            stream:
                FirebaseFirestore.instance
                    .collection('blood_requests')
                    .orderBy('createdAt', descending: true)
                    .limit(5)
                    .snapshots(),
            emptyText: 'No blood requests yet.',
            rowBuilder: (doc) {
              final d = doc.data() as Map<String, dynamic>;
              final status = (d['status'] ?? 'pending').toString();
              return _PanelRow(
                leadingText: d['bloodGroup'] ?? '?',
                leadingColor: _T.crimson,
                title: d['patientName'] ?? 'Unknown',
                subtitle: d['hospitalName'] ?? '',
                trailing: AdminStatusPill(status: status),
              );
            },
          ),

          const SizedBox(height: 36),
          _sectionHeader(context, 'DIRECTORY', 'Recent users', live: true),

          _ListPanel(
            stream:
                FirebaseFirestore.instance
                    .collection('users')
                    .orderBy('createdAt', descending: true)
                    .limit(5)
                    .snapshots(),
            emptyText: 'No users yet.',
            rowBuilder: (doc) {
              final d = doc.data() as Map<String, dynamic>;
              final status = (d['status'] ?? 'pending').toString();
              final name = (d['name'] ?? 'U').toString();
              return _PanelRow(
                leadingText: name.isNotEmpty ? name[0].toUpperCase() : 'U',
                leadingColor: _T.azure,
                title: d['name'] ?? 'Unknown',
                subtitle: d['email'] ?? '',
                trailing: AdminStatusPill(status: status),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ─── Reusable list panel ────────────────────────────────────────────────
class _ListPanel extends StatelessWidget {
  final Stream<QuerySnapshot> stream;
  final String emptyText;
  final _PanelRow Function(QueryDocumentSnapshot doc) rowBuilder;

  const _ListPanel({
    required this.stream,
    required this.emptyText,
    required this.rowBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return AdminPanelCard(
      padding: EdgeInsets.zero,
      child: StreamBuilder<QuerySnapshot>(
        stream: stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                AppFeedback.message(snap.error!),
                style: t.bodyMedium?.copyWith(color: c.error),
              ),
            );
          }
          if (snap.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: PremiumLoading(rows: 3),
            );
          }
          final docs = snap.data?.docs ?? [];
          if (docs.isEmpty) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                emptyText,
                style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
              ),
            );
          }
          return Column(
            children: List.generate(docs.length, (i) {
              final row = rowBuilder(docs[i]);
              return Column(
                children: [
                  row,
                  if (i != docs.length - 1)
                    Divider(
                      height: 1,
                      color: c.outlineVariant.withValues(alpha: 0.65),
                    ),
                ],
              );
            }),
          );
        },
      ),
    );
  }
}

class _PanelRow extends StatelessWidget {
  final String leadingText;
  final Color leadingColor;
  final String title;
  final String subtitle;
  final Widget trailing;

  const _PanelRow({
    required this.leadingText,
    required this.leadingColor,
    required this.title,
    required this.subtitle,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: leadingColor.withValues(alpha: 0.12),
            child: Text(
              leadingText,
              style: TextStyle(
                color: leadingColor,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

class _AdminPendingBadge extends StatelessWidget {
  final String kind;
  const _AdminPendingBadge({required this.kind});
  Stream<QuerySnapshot<Map<String, dynamic>>> _stream() {
    final db = FirebaseFirestore.instance;
    if (kind == 'Emergency Review') {
      return db
          .collection('blood_requests')
          .where('reviewStatus', isEqualTo: 'pending_review')
          .limit(100)
          .snapshots();
    }
    if (kind == 'Verification Review') {
      return db
          .collection('verification_requests')
          .where('status', isEqualTo: 'pending')
          .limit(100)
          .snapshots();
    }
    return db
        .collection('misuse_reports')
        .where('status', isEqualTo: 'pending')
        .limit(100)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream(),
        builder: (context, snap) {
          if (!snap.hasData || snap.hasError || snap.data!.docs.isEmpty) {
            return const SizedBox.shrink();
          }
          return Container(
            constraints: const BoxConstraints(minWidth: 20),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: _T.crimson,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${snap.data!.docs.length}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          );
        },
      );
}
