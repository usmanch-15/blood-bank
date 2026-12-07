import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../constants/app_colors.dart';
import '../../services/auth_service.dart';
import 'admin_audit_log_screen.dart';
import 'admin_banners_screen.dart';
import 'admin_broadcasts_screen.dart';
import 'admin_donations_screen.dart';
import 'admin_emergency_review_screen.dart';
import 'admin_export_screen.dart';
import 'admin_hospitals_screen.dart';
import 'admin_login_screen.dart';
import 'admin_logic.dart';
import 'admin_requests_screen.dart';
import 'admin_rewards_screen.dart';
import 'admin_users_screen.dart';
import 'analytics_dashboard_screen.dart';
import 'donor_verification_screen.dart';
import 'misuse_reports_screen.dart';

/// Admin web panel shell (spec 6.10): NavigationRail on wide screens, a
/// drawer on narrow ones. Reached via AuthGate (admin role) or '/admin'
/// (wrapped in AdminGuard).
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key, this.initial = AdminSection.dashboard});
  final AdminSection initial;

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

IconData _iconFor(AdminSection s) {
  switch (s) {
    case AdminSection.dashboard:
      return Icons.dashboard_outlined;
    case AdminSection.users:
      return Icons.people_outline;
    case AdminSection.emergency:
      return Icons.emergency_outlined;
    case AdminSection.requests:
      return Icons.bloodtype_outlined;
    case AdminSection.donations:
      return Icons.volunteer_activism_outlined;
    case AdminSection.verification:
      return Icons.verified_user_outlined;
    case AdminSection.reports:
      return Icons.report_outlined;
    case AdminSection.rewards:
      return Icons.redeem_outlined;
    case AdminSection.broadcasts:
      return Icons.campaign_outlined;
    case AdminSection.banners:
      return Icons.view_carousel_outlined;
    case AdminSection.hospitals:
      return Icons.local_hospital_outlined;
    case AdminSection.analytics:
      return Icons.insights_outlined;
    case AdminSection.audit:
      return Icons.history;
    case AdminSection.export:
      return Icons.download_outlined;
  }
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  late AdminSection _section = widget.initial;

  Widget _page(AdminSection s) {
    switch (s) {
      case AdminSection.dashboard:
        return AdminAnalyticsPage(key: const ValueKey('dash'), detailed: false, onOpen: _go);
      case AdminSection.users:
        return const AdminUsersPage();
      case AdminSection.emergency:
        return const AdminEmergencyReviewPage();
      case AdminSection.requests:
        return const AdminRequestsPage();
      case AdminSection.donations:
        return const AdminDonationsPage();
      case AdminSection.verification:
        return const AdminVerificationPage();
      case AdminSection.reports:
        return const AdminReportsPage();
      case AdminSection.rewards:
        return const AdminRewardsPage();
      case AdminSection.broadcasts:
        return const AdminBroadcastsPage();
      case AdminSection.banners:
        return const AdminBannersPage();
      case AdminSection.hospitals:
        return const AdminHospitalsPage();
      case AdminSection.analytics:
        return AdminAnalyticsPage(key: const ValueKey('analytics'), detailed: true, onOpen: _go);
      case AdminSection.audit:
        return const AdminAuditLogPage();
      case AdminSection.export:
        return const AdminExportPage();
    }
  }

  void _go(AdminSection s) => setState(() => _section = s);

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(c.l10n.t('admin.signOutTitle')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(c.l10n.t('signOut.stay'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(c.l10n.t('signOut.action'))),
        ],
      ),
    );
    if (ok != true) return;
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil(kAdminLoginRoute, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final l = context.l10n;
    String label(AdminSection s) => l.t('admin.section.${s.name}');
    final body = KeyedSubtree(key: ValueKey(_section), child: _page(_section));
    final appBar = AppBar(
      title: Text(wide ? l.t('admin.panelTitleWithSection', {'section': label(_section)}) : label(_section)),
      backgroundColor: AppColors.primaryDarkRed,
      foregroundColor: Colors.white,
      centerTitle: false,
      automaticallyImplyLeading: !wide,
      actions: [
        IconButton(tooltip: l.t('signOut.action'), icon: const Icon(Icons.logout), onPressed: _signOut),
      ],
    );
    if (wide) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height - kToolbarHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    extended: MediaQuery.sizeOf(context).width >= 1200,
                    labelType: MediaQuery.sizeOf(context).width >= 1200
                        ? NavigationRailLabelType.none
                        : NavigationRailLabelType.all,
                    selectedIndex: _section.index,
                    onDestinationSelected: (i) => _go(AdminSection.values[i]),
                    destinations: [
                      for (final s in AdminSection.values)
                        NavigationRailDestination(icon: Icon(_iconFor(s)), label: Text(label(s))),
                    ],
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: appBar,
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.admin_panel_settings, color: AppColors.primaryRed),
                title: Text(l.t('admin.panelTitle'), style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              const Divider(),
              for (final s in AdminSection.values)
                ListTile(
                  leading: Icon(_iconFor(s)),
                  title: Text(label(s)),
                  selected: s == _section,
                  onTap: () {
                    Navigator.pop(context);
                    _go(s);
                  },
                ),
              const Divider(),
              ListTile(leading: const Icon(Icons.logout), title: Text(l.t('signOut.action')), onTap: _signOut),
            ],
          ),
        ),
      ),
      body: body,
    );
  }
}
