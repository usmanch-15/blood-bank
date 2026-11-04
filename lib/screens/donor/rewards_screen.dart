import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../controllers/reward_controller.dart';
import '../../models/reward_model.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../utils/feedback.dart';
import '../../widgets/responsive_page_content.dart';
import '../../widgets/dashboard_components.dart';

String _localizedRewardText(BuildContext context, String text) {
  const translations = <String, String>{
    'Bronze': 'کانسی',
    'Silver': 'چاندی',
    'Gold': 'سونا',
    'Platinum': 'پلاٹینم',
    'Total Points': 'کل پوائنٹس',
    'pts': 'پوائنٹس',
    'Tier Progress': 'درجہ کی پیش رفت',
    'You have reached the highest tier!': 'آپ اعلیٰ ترین درجے پر پہنچ گئے ہیں!',
    'How to Earn Points': 'پوائنٹس کیسے حاصل کریں',
    'Donate Blood': 'خون عطیہ کریں',
    'First Donation': 'پہلا عطیہ',
    'Blood Donation Certificate': 'خون عطیہ کرنے کا سرٹیفکیٹ',
    'Donation Certificate': 'عطیہ سرٹیفکیٹ',
    'Donation acknowledgement': 'عطیہ کی رسید',
  };
  if (text.startsWith('Blood Group:')) {
    return dashboardText(
      context,
      text,
      'خون کا گروپ: ${text.substring('Blood Group:'.length).trim()}',
    );
  }
  if (text.startsWith('Blood group:')) {
    return dashboardText(
      context,
      text,
      'خون کا گروپ: ${text.substring('Blood group:'.length).trim()}',
    );
  }
  return dashboardText(context, text, translations[text] ?? text);
}

class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        context.read<RewardController>().loadReward(uid);
      }
    });
  }

  // Tier config: color, icon, label, min points
  static const _tiers = {
    'bronze': _TierConfig(
      label: 'Bronze',
      icon: Icons.military_tech,
      color: Color(0xFFCD7F32),
      minPoints: 0,
      nextPoints: 1000,
    ),
    'silver': _TierConfig(
      label: 'Silver',
      icon: Icons.military_tech,
      color: Color(0xFF9E9E9E),
      minPoints: 1000,
      nextPoints: 3000,
    ),
    'gold': _TierConfig(
      label: 'Gold',
      icon: Icons.military_tech,
      color: Color(0xFFFFD700),
      minPoints: 3000,
      nextPoints: 5000,
    ),
    'platinum': _TierConfig(
      label: 'Platinum',
      icon: Icons.workspace_premium,
      color: Color(0xFF00BCD4),
      minPoints: 5000,
      nextPoints: 5000,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(dashboardText(context, 'My Rewards', 'میرے انعامات')),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ResponsivePageContent(
        maxWidth: 840,
        child: Consumer<RewardController>(
          builder: (context, controller, _) {
            if (controller.isLoading) {
              return const Center(
                child: CircularProgressIndicator(color: AppColors.primaryRed),
              );
            }

            final reward = controller.reward;
            if (controller.error != null) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      dashboardText(
                        context,
                        controller.error!,
                        AppLocalizations.of(context).responsesLoadFailed,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        final uid = FirebaseAuth.instance.currentUser?.uid;
                        if (uid != null) controller.loadReward(uid);
                      },
                      child: Text(AppLocalizations.of(context).retry),
                    ),
                  ],
                ),
              );
            }
            final points = controller.totalPoints;
            final tier = controller.tier;
            final config = _tiers[tier] ?? _tiers['bronze']!;

            return RefreshIndicator(
              color: AppColors.primaryRed,
              onRefresh: () async {
                final uid = FirebaseAuth.instance.currentUser?.uid;
                if (uid != null) await controller.loadReward(uid);
              },
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  // ── Points & Tier Card ──
                  _PointsCard(points: points, tier: tier, config: config),
                  const SizedBox(height: 16),

                  // ── Tier Progress ──
                  _TierProgressCard(points: points, tier: tier, config: config),
                  const SizedBox(height: 16),

                  // ── How to Earn ──
                  _HowToEarnCard(),
                  const SizedBox(height: 16),

                  // ── Certificates ──
                  if (reward != null && reward.certificates.isNotEmpty) ...[
                    Text(
                      dashboardText(
                        context,
                        'My Certificates',
                        'میرے سرٹیفکیٹس',
                      ),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...reward.certificates.map(
                      (cert) => _CertificateCard(certificate: cert),
                    ),
                  ] else ...[
                    _EmptyCertificates(),
                  ],
                  if (controller.hasMore)
                    TextButton(
                      onPressed:
                          controller.loadingMore
                              ? null
                              : () async {
                                try {
                                  await controller.loadMore();
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          dashboardText(
                                            context,
                                            'Could not load older certificates: $e',
                                            'پرانے سرٹیفکیٹس لوڈ نہیں ہو سکے۔ دوبارہ کوشش کریں۔',
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                }
                              },
                      child: Text(
                        controller.loadingMore
                            ? dashboardText(
                              context,
                              'Loading…',
                              'لوڈ ہو رہا ہے…',
                            )
                            : dashboardText(
                              context,
                              'Load older certificates',
                              'پرانے سرٹیفکیٹس لوڈ کریں',
                            ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

// ── Points Card ──────────────────────────────────────────────
class _PointsCard extends StatelessWidget {
  final int points;
  final String tier;
  final _TierConfig config;

  const _PointsCard({
    required this.points,
    required this.tier,
    required this.config,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryRed, AppColors.primaryDarkRed],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryRed.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  _localizedRewardText(context, 'Total Points'),
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: Colors.white70),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Icon(config.icon, color: config.color, size: 16),
                    const SizedBox(width: 4),
                    Text(
                      _localizedRewardText(context, config.label),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$points',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 52,
                fontWeight: FontWeight.bold,
                height: 1,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _localizedRewardText(context, 'pts'),
            style: TextStyle(color: Colors.white60, fontSize: 16),
          ),
        ],
      ),
    );
  }
}

// ── Tier Progress Card ────────────────────────────────────────
class _TierProgressCard extends StatelessWidget {
  final int points;
  final String tier;
  final _TierConfig config;

  const _TierProgressCard({
    required this.points,
    required this.tier,
    required this.config,
  });

  @override
  Widget build(BuildContext context) {
    final isPlatinum = tier == 'platinum';
    final progress =
        isPlatinum
            ? 1.0
            : ((points - config.minPoints) /
                    (config.nextPoints - config.minPoints))
                .clamp(0.0, 1.0);
    final remaining = isPlatinum ? 0 : config.nextPoints - points;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.trending_up,
                  color: AppColors.primaryRed,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  _localizedRewardText(context, 'Tier Progress'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children:
                  ['bronze', 'silver', 'gold', 'platinum'].map((t) {
                    final tc = _RewardsScreen._tiers[t]!;
                    final isActive = _tierIndex(tier) >= _tierIndex(t);
                    final isCurrent = tier == t;
                    return Column(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                isActive
                                    ? tc.color.withValues(alpha: 0.15)
                                    : Colors.grey[100],
                            border: Border.all(
                              color:
                                  isCurrent
                                      ? tc.color
                                      : (isActive
                                          ? tc.color.withValues(alpha: 0.4)
                                          : Colors.grey[300]!),
                              width: isCurrent ? 2 : 1,
                            ),
                          ),
                          child: Icon(
                            tc.icon,
                            color: isActive ? tc.color : Colors.grey[400],
                            size: 20,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          _localizedRewardText(context, tc.label),
                          style: Theme.of(
                            context,
                          ).textTheme.labelSmall?.copyWith(
                            fontWeight:
                                isCurrent ? FontWeight.w700 : FontWeight.w500,
                            color: isActive ? tc.color : Colors.grey[400],
                          ),
                        ),
                      ],
                    );
                  }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(config.color),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Icon(Icons.flag_rounded, size: 14, color: Colors.grey[500]),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    isPlatinum
                        ? _localizedRewardText(
                          context,
                          'You have reached the highest tier!',
                        )
                        : dashboardText(
                          context,
                          '$remaining more points to ${_nextTierLabel(tier)}',
                          'اگلے درجے ${_localizedRewardText(context, _nextTierLabel(tier))} کے لیے مزید $remaining پوائنٹس درکار ہیں',
                        ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  int _tierIndex(String t) {
    const order = ['bronze', 'silver', 'gold', 'platinum'];
    return order.indexOf(t);
  }

  String _nextTierLabel(String t) {
    const next = {
      'bronze': 'Silver',
      'silver': 'Gold',
      'gold': 'Platinum',
      'platinum': 'Platinum',
    };
    return next[t] ?? '';
  }
}

// ── How to Earn Card ──────────────────────────────────────────
class _HowToEarnCard extends StatelessWidget {
  final _perks = const [
    _Perk(icon: Icons.bloodtype, label: 'Donate Blood', points: '+50 pts'),
  ];

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.emoji_events,
                  color: AppColors.primaryRed,
                  size: 20,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  _localizedRewardText(context, 'How to Earn Points'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ..._perks.map(
              (perk) => Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      decoration: BoxDecoration(
                        color: AppColors.primaryRed.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusSm,
                        ),
                      ),
                      child: Icon(
                        perk.icon,
                        color: AppColors.primaryRed,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        _localizedRewardText(context, perk.label),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      dashboardText(context, perk.points, '+50 پوائنٹس'),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Certificate Card ──────────────────────────────────────────
class _CertificateCard extends StatelessWidget {
  final Certificate certificate;

  const _CertificateCard({required this.certificate});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: const Icon(
                Icons.workspace_premium,
                color: Colors.white,
                size: 26,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _localizedRewardText(context, certificate.title),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _localizedRewardText(context, certificate.description),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _formatDate(certificate.issuedDate),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            if (certificate.imageUrl == null)
              IconButton(
                tooltip: dashboardText(
                  context,
                  'Generate certificate',
                  'سرٹیفکیٹ بنائیں',
                ),
                icon:
                    context.watch<RewardController>().generating(certificate.id)
                        ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.description_outlined),
                onPressed:
                    context.watch<RewardController>().generating(certificate.id)
                        ? null
                        : () async {
                          try {
                            await AppFeedback.confirmationHaptic();
                            if (!context.mounted) return;
                            await context
                                .read<RewardController>()
                                .generateCertificate(certificate.id);
                          } catch (error) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    dashboardText(
                                      context,
                                      'Unable to create the certificate: $error',
                                      'سرٹیفکیٹ نہیں بن سکا۔ دوبارہ کوشش کریں۔',
                                    ),
                                  ),
                                  action: SnackBarAction(
                                    label: AppLocalizations.of(context).retry,
                                    onPressed:
                                        () => context
                                            .read<RewardController>()
                                            .generateCertificate(
                                              certificate.id,
                                            ),
                                  ),
                                ),
                              );
                            }
                          }
                        },
              ),
            if (certificate.imageUrl != null)
              IconButton(
                icon: const Icon(Icons.download, color: AppColors.primaryRed),
                onPressed: () async {
                  await AppFeedback.selectionHaptic();
                  final url = Uri.parse(certificate.imageUrl!);
                  if (!await launchUrl(
                    url,
                    mode: LaunchMode.externalApplication,
                  )) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            dashboardText(
                              context,
                              'Could not open certificate.',
                              'سرٹیفکیٹ نہیں کھل سکا۔',
                            ),
                          ),
                        ),
                      );
                    }
                  }
                },
                tooltip: dashboardText(
                  context,
                  'Download Certificate',
                  'سرٹیفکیٹ ڈاؤن لوڈ کریں',
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}

// ── Empty Certificates ─────────────────────────────────────────
class _EmptyCertificates extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primaryRed.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.card_membership,
                size: 34,
                color: AppColors.primaryRed.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              dashboardText(
                context,
                'No certificates yet',
                'ابھی کوئی سرٹیفکیٹ نہیں',
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 6),
            Text(
              dashboardText(
                context,
                'Donate blood to earn your first certificate!',
                'اپنا پہلا سرٹیفکیٹ حاصل کرنے کے لیے خون عطیہ کریں!',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Helper structs ─────────────────────────────────────────────
class _TierConfig {
  final String label;
  final IconData icon;
  final Color color;
  final int minPoints;
  final int nextPoints;
  const _TierConfig({
    required this.label,
    required this.icon,
    required this.color,
    required this.minPoints,
    required this.nextPoints,
  });
}

class _Perk {
  final IconData icon;
  final String label;
  final String points;
  const _Perk({required this.icon, required this.label, required this.points});
}

// Allow _PointsCard / _TierProgressCard to access _tiers map
// (moved to top-level for cleanliness in real project)
class _RewardsScreen {
  static const _tiers = _RewardsScreenState._tiers;
}
