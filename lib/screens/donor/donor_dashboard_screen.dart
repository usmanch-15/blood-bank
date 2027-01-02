import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../controllers/auth_controller.dart';
import '../../services/settings_service.dart';
import '../../services/workflow_service.dart';
import '../../utils/eligibility_checker.dart';
import '../../utils/feedback.dart';
import '../../utils/location_helper.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/donor_awareness.dart';
import '../../widgets/premium_states.dart';
import '../../widgets/status_badge.dart';
import '../notification/notification_history_screen.dart';
import '../requests/request_tracking_screen.dart';
import '../settings/settings_screen.dart';
import 'blood_requests_hub.dart';
import 'donor_profile_screen.dart';
import 'donation_history_screen.dart';
import 'rewards_screen.dart';
import 'eligibility_status_screen.dart';
import 'appointments_screen.dart';
import '../communication/chat_inbox_screen.dart';

class DonorDashboardScreen extends StatefulWidget {
  const DonorDashboardScreen({super.key});
  @override
  State<DonorDashboardScreen> createState() => _DonorDashboardScreenState();
}

class _DonorDashboardScreenState extends State<DonorDashboardScreen> {
  late Future<Map<String, dynamic>> _nearby, _invitations;
  late Stream<Map<String, dynamic>> _active;
  late Future<int?> _donations;
  bool _saving = false;
  bool? _optimisticAvailable;
  int _refreshKey = 0;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;
  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<Map<String, dynamic>> _fetch(
    String name, [
    Map<String, dynamic> data = const {},
  ]) async {
    try {
      return await WorkflowService.call(name, data);
    } catch (e) {
      return {'loadError': AppFeedback.message(e)};
    }
  }

  Future<int?> _countDonations() async {
    try {
      return (await FirebaseFirestore.instance
              .collection('donations')
              .where('donorId', isEqualTo: _uid)
              .count()
              .get())
          .count;
    } catch (_) {
      return null;
    }
  }

  void _reload() {
    _active = _watchActive().asBroadcastStream();
    _nearby = _fetch('discoverRequests', {'radiusKm': 25});
    _invitations = _fetch('donorInvitations');
    _donations = _countDonations();
  }

  Stream<Map<String, dynamic>> _watchActive() async* {
    yield await _loadActive();
    yield* Stream.periodic(
      const Duration(seconds: 30),
    ).asyncMap((_) => _loadActive());
  }

  Future<Map<String, dynamic>> _loadActive() async {
    String? cursor;
    do {
      final page = await WorkflowService.call('participantRequests', {
        'mode': 'active',
        if (cursor != null) 'cursor': cursor,
      });
      // An expired legacy page can be empty while a later page is active.
      cursor = page['cursor'] as String?;
      if ((page['items'] as List).isNotEmpty || cursor == null) return page;
    } while (true);
  }

  Future<void> _refresh() async {
    setState(() {
      _refreshKey++;
      _reload();
    });
  }

  Future<void> _go(Widget page) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    if (mounted) _refresh();
  }

  Future<void> _profile() async {
    try {
      final doc =
          await FirebaseFirestore.instance.collection('users').doc(_uid).get();
      if (mounted && doc.exists) {
        await _go(DonorProfileScreen(userData: doc.data()!));
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    }
  }

  void _requests([int tab = 0]) => _go(BloodRequestsHub(initialIndex: tab));
  Future<void> _enableLocationSharing() async {
    setState(() => _saving = true);
    try {
      await SettingsService().setLocationSharing(true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Location sharing enabled. You can now appear on nearby donor searches.',
              'مقام کی اشتراک فعال ہو گئی۔ اب آپ قریبی عطیہ دہندگان کی تلاش میں نظر آ سکتے ہیں۔',
            ),
          ),
        ),
      );
      _refresh();
    } catch (e) {
      if (!mounted) return;
      if (e is LocationOutsidePakistan) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                'Location sharing currently supports locations inside Pakistan.',
                'مقام کی اشتراک فی الحال صرف پاکستان کے اندر دستیاب ہے۔',
              ),
            ),
          ),
        );
      } else {
        AppFeedback.error(context, e);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _availability(bool value) async {
    setState(() {
      _saving = true;
      _optimisticAvailable = value;
    });
    try {
      await FirebaseFirestore.instance.collection('users').doc(_uid).update({
        'isAvailable': value,
        'availabilityUpdatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        setState(() => _optimisticAvailable = null);
        _refresh();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _optimisticAvailable = null);
        AppFeedback.error(context, e);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _preview(
    Future<Map<String, dynamic>> future, {
    required bool invitations,
  }) => FutureBuilder<Map<String, dynamic>>(
    future: future,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const PremiumLoading(rows: 1);
      }
      if (snap.hasError || snap.data?['loadError'] != null) {
        return DashboardErrorPanel(
          message:
              snap.data?['loadError'] as String? ??
              AppFeedback.message(snap.error!),
          onRetry: _refresh,
        );
      }
      final items = (snap.data?['items'] as List? ?? []);
      if (items.isEmpty) {
        return DashboardPanel(
          child: Row(
            children: [
              Icon(
                invitations
                    ? Icons.mark_email_read_outlined
                    : Icons.travel_explore,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  dashboardText(
                    context,
                    invitations
                        ? 'No pending invitations. We will let you know when someone asks for your help.'
                        : 'No matches within 25 km. Check your availability and location, or expand your search.',
                    invitations
                        ? 'ابھی کوئی دعوت نہیں۔ نئی دعوت آنے پر اطلاع ملے گی۔'
                        : '۲۵ کلومیٹر میں کوئی درخواست نہیں۔ اپنی دستیابی اور مقام دیکھیں یا تلاش کا دائرہ بڑھائیں۔',
                  ),
                ),
              ),
            ],
          ),
        );
      }
      return Column(
        children:
            items.take(invitations ? 1 : 2).map((item) {
              final d = Map<String, dynamic>.from(item);
              return OpportunityCard(
                data: d,
                onTap:
                    () => _go(
                      RequestTrackingScreen(requestId: d['id'] as String),
                    ),
              );
            }).toList(),
      );
    },
  );
  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().currentUser;
    final c = Theme.of(context).colorScheme;
    final name = (user?.name ?? '').trim();
    final isAvailable = _optimisticAvailable ?? (user?.isAvailable ?? false);
    final isEligible = EligibilityChecker.isEligibleForDonation(
      user?.lastDonationDate,
    );
    final daysLeft = EligibilityChecker.daysUntilEligible(
      user?.lastDonationDate,
    );
    final okTone = AppColors.adaptiveSuccess(context);
    final warnTone = AppColors.adaptiveWarning(context);

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        leading: IconButton(
          tooltip: dashboardText(context, 'Switch mode', 'موڈ تبدیل کریں'),
          onPressed:
              () => Navigator.pushReplacementNamed(context, '/role-select'),
          icon: const Icon(Icons.swap_horiz_rounded),
        ),
        title: Text(dashboardText(context, 'Donor home', 'عطیہ دہندہ ہوم')),
        actions: [
          ChatInboxButton(
            uid: FirebaseAuth.instance.currentUser?.uid,
            onPressed: () => _go(const ChatInboxScreen()),
          ),
          IconButton(
            tooltip: dashboardText(context, 'Notifications', 'اطلاعات'),
            onPressed: () => _go(const NotificationHistoryScreen()),
            icon: const Icon(Icons.notifications_none_rounded),
          ),
          IconButton(
            tooltip: dashboardText(context, 'Settings', 'ترتیبات'),
            onPressed: () => _go(const SettingsScreen()),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      bottomNavigationBar: FloatingGlassNavBar(
        selectedIndex: 0,
        onDestinationSelected: (i) {
          if (i == 1) _requests();
          if (i == 2) _go(const DonationHistoryScreen());
          if (i == 3) _profile();
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home_rounded),
            label: dashboardText(context, 'Home', 'ہوم'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.bloodtype_outlined),
            label: dashboardText(context, 'Requests', 'درخواستیں'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.history),
            label: dashboardText(context, 'History', 'تاریخ'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: dashboardText(context, 'Profile', 'پروفائل'),
          ),
        ],
      ),
      body: AmbientBackdrop(
        alignment: AlignmentDirectional.topEnd,
        child: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: dashboardInsets(context, bottom: 104),
              children: [
                // 1. Personalized welcome hero with ambient light & Blood group priority
                AmbientHeroCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              gradient: AppColors.primaryGradient,
                              borderRadius: BorderRadius.circular(
                                AppSpacing.radiusLg,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.shadowRed,
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Center(
                              child: Text(
                                user?.bloodGroup ?? '—',
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.lg),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dashboardText(
                                    context,
                                    name.isEmpty
                                        ? 'Welcome back'
                                        : 'Hello, $name',
                                    name.isEmpty ? 'خوش آمدید' : 'سلام، $name',
                                  ),
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  dashboardText(
                                    context,
                                    'Your next act of kindness starts here.',
                                    'آپ کی مدد کا اگلا قدم یہیں سے شروع ہوتا ہے۔',
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          StatusBadge(
                            status: BadgeStatus.custom,
                            customLabel:
                                isAvailable
                                    ? dashboardText(
                                      context,
                                      'Available to donate',
                                      'عطیہ کے لیے دستیاب',
                                    )
                                    : dashboardText(
                                      context,
                                      'Currently paused',
                                      'فی الحال غیر دستیاب',
                                    ),
                            customColor:
                                isAvailable ? okTone : c.onSurfaceVariant,
                            icon:
                                isAvailable
                                    ? Icons.check_circle_rounded
                                    : Icons.pause_circle_outline_rounded,
                          ),
                          StatusBadge(
                            status: BadgeStatus.custom,
                            customLabel:
                                isEligible
                                    ? dashboardText(
                                      context,
                                      'Eligible now',
                                      'ابھی اہل ہیں',
                                    )
                                    : dashboardText(
                                      context,
                                      'Wait ${daysLeft ?? 0}d',
                                      '${daysLeft ?? 0} دن باقی',
                                    ),
                            customColor: isEligible ? okTone : warnTone,
                            icon:
                                isEligible
                                    ? Icons.health_and_safety_rounded
                                    : Icons.schedule_rounded,
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.xxl),
                      // 2. Donor availability switch
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          dashboardText(
                            context,
                            'Available to donate',
                            'عطیہ دینے کے لیے دستیاب',
                          ),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          dashboardText(
                            context,
                            'Let nearby receivers know you can help.',
                            'قریبی ضرورت مندوں کو اپنی دستیابی بتائیں۔',
                          ),
                        ),
                        value: isAvailable,
                        onChanged:
                            _saving || user == null ? null : _availability,
                      ),
                      if (user != null &&
                          user.isAvailable &&
                          (!user.locationSharingEnabled ||
                              user.latitude == null ||
                              user.longitude == null))
                        Container(
                          margin: const EdgeInsets.only(top: AppSpacing.sm),
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: c.primaryContainer.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(
                              AppSpacing.radiusMd,
                            ),
                            border: Border.all(
                              color: c.primary.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.location_off_outlined,
                                color: c.primary,
                                size: 20,
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  dashboardText(
                                    context,
                                    'Share your approximate location to appear on the nearby donor map.',
                                    'قریبی عطیہ دہندگان کے نقشے پر نظر آنے کے لیے اپنا تقریبی مقام شیئر کریں۔',
                                  ),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              TextButton(
                                onPressed:
                                    _saving ? null : _enableLocationSharing,
                                child: Text(
                                  dashboardText(context, 'Enable', 'فعال کریں'),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

              // 3. Donation impact summary (Fintech KPI strip)
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 520;
                  final itemWidth =
                      wide
                          ? (constraints.maxWidth - 24) / 3
                          : (constraints.maxWidth - 12) / 2;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: itemWidth,
                          child: FutureBuilder<int?>(
                            future: _donations,
                            builder:
                                (context, snap) => MetricStatCard(
                                  label: dashboardText(
                                    context,
                                    'Donations',
                                    'عطیات',
                                  ),
                                  value:
                                      snap.connectionState !=
                                              ConnectionState.done
                                          ? '…'
                                          : '${snap.data ?? 0}',
                                  icon: Icons.bloodtype_outlined,
                                  onTap:
                                      () => _go(const DonationHistoryScreen()),
                                ),
                          ),
                        ),
                        SizedBox(
                          width: itemWidth,
                          child: MetricStatCard(
                            label: dashboardText(context, 'Points', 'پوائنٹس'),
                            value: '${user?.rewardPoints ?? 0}',
                            icon: Icons.stars_rounded,
                            accent: AppColors.adaptiveWarning(context),
                            onTap: () => _go(const RewardsScreen()),
                          ),
                        ),
                        SizedBox(
                          width: wide ? itemWidth : constraints.maxWidth,
                          child: MetricStatCard(
                            label: dashboardText(
                              context,
                              'Eligibility',
                              'اہلیت',
                            ),
                            value:
                                isEligible
                                    ? dashboardText(context, 'Ready', 'تیار')
                                    : '${daysLeft ?? 0}d',
                            icon: Icons.health_and_safety_outlined,
                            accent: isEligible ? okTone : warnTone,
                            onTap: () => _go(const EligibilityStatusScreen()),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // 4. Active donation / next step
              DashboardHeading(
                dashboardText(context, 'Your next step', 'آپ کا اگلا قدم'),
                action: dashboardText(context, 'View all', 'سب دیکھیں'),
                onTap: () => _requests(3),
              ),
              StreamBuilder<Map<String, dynamic>>(
                stream: _active,
                builder: (context, snap) {
                  if (snap.hasError) {
                    return DashboardErrorPanel(
                      message: AppFeedback.message(snap.error!),
                      onRetry: _refresh,
                    );
                  }
                  if (!snap.hasData) return const PremiumLoading(rows: 1);
                  if ((snap.data!['items'] as List).isEmpty) {
                    return DashboardAction(
                      title: dashboardText(
                        context,
                        'Ready for your next donation?',
                        'اگلے عطیے کے لیے تیار ہیں؟',
                      ),
                      subtitle: dashboardText(
                        context,
                        'Review a request and confirm when you can help.',
                        'درخواست دیکھیں اور دستیابی کی تصدیق کریں۔',
                      ),
                      icon: Icons.volunteer_activism_outlined,
                      onTap: () => _requests(),
                    );
                  }
                  return Column(
                    children:
                        (snap.data!['items'] as List)
                            .take(3)
                            .map(
                              (doc) => OpportunityCard(
                                data: Map<String, dynamic>.from(doc),
                                action: dashboardText(
                                  context,
                                  'Continue active donation',
                                  'جاری عطیہ دیکھیں',
                                ),
                                onTap:
                                    () => _go(
                                      RequestTrackingScreen(
                                        requestId: doc['id'] as String,
                                      ),
                                    ),
                              ),
                            )
                            .toList(),
                  );
                },
              ),

              // 5. Direct invitations & Nearby emergency requests
              DashboardHeading(
                dashboardText(
                  context,
                  'Direct invitations',
                  'براہ راست دعوتیں',
                ),
                action: dashboardText(context, 'View all', 'سب دیکھیں'),
                onTap: () => _requests(1),
              ),
              _preview(_invitations, invitations: true),
              DashboardHeading(
                dashboardText(
                  context,
                  'Blood needed nearby',
                  'قریب خون کی ضرورت',
                ),
                action: dashboardText(context, 'Explore', 'تلاش کریں'),
                onTap: () => _requests(),
              ),
              _preview(_nearby, invitations: false),
              if (user?.role == 'donor')
                DonorAwareness(
                  key: ValueKey(_refreshKey),
                  onAction: (action) {
                    if (action == 'profile') {
                      _profile();
                    } else if (action == 'history') {
                      _go(const DonationHistoryScreen());
                    } else {
                      _requests();
                    }
                  },
                ),

              // 6. Quick actions & Recent contribution
              DashboardHeading(
                dashboardText(context, 'Quick actions', 'فوری اقدامات'),
              ),
              DashboardAction(
                title: dashboardText(
                  context,
                  'Rewards & certificates',
                  'انعامات اور اسناد',
                ),
                subtitle: dashboardText(
                  context,
                  'View tier progress, redeem rewards, or download certificates.',
                  'انعامات حاصل کریں یا عطیہ کی سند ڈاؤن لوڈ کریں۔',
                ),
                icon: Icons.workspace_premium_outlined,
                onTap: () => _go(const RewardsScreen()),
              ),
              DashboardAction(
                title: dashboardText(
                  context,
                  'Recorded eligibility & next date',
                  'ریکارڈ شدہ اہلیت اور اگلی تاریخ',
                ),
                subtitle: dashboardText(
                  context,
                  'Check your donation readiness and next eligible date.',
                  'اپنی عطیہ کی اہلیت اور اگلی تاریخ دیکھیں۔',
                ),
                icon: Icons.health_and_safety_outlined,
                onTap: () => _go(const EligibilityStatusScreen()),
              ),
              DashboardAction(
                title: dashboardText(
                  context,
                  'Schedule donation appointment',
                  'عطیہ دینے کا وقت طے کریں',
                ),
                subtitle: dashboardText(
                  context,
                  'Book a convenient time at a nearby blood center.',
                  'قریبی بلڈ سینٹر میں وقت طے کریں۔',
                ),
                icon: Icons.event_available_outlined,
                onTap: () => _go(const AppointmentsScreen()),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: c.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        dashboardText(
                          context,
                          'Donation eligibility is confirmed by healthcare staff before donation.',
                          'عطیہ دینے سے پہلے طبی عملہ اہلیت کی تصدیق کرتا ہے۔',
                        ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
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
