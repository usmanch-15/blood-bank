import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../controllers/reward_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../models/reward_model.dart';
import '../../utils/feedback.dart';
import '../../utils/reward_tiers.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import 'reward_catalog_section.dart';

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

  static const _tiers = {
    'bronze': _TierConfig(
      label: 'Bronze',
      icon: Icons.military_tech,
      color: Color(0xFFCD7F32),
    ),
    'silver': _TierConfig(
      label: 'Silver',
      icon: Icons.military_tech,
      color: Color(0xFF94A3B8),
    ),
    'gold': _TierConfig(
      label: 'Gold',
      icon: Icons.military_tech,
      color: Color(0xFFEAB308),
    ),
    'platinum': _TierConfig(
      label: 'Platinum',
      icon: Icons.workspace_premium,
      color: Color(0xFF06B6D4),
    ),
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(dashboardText(context, 'My Rewards', 'میرے انعامات')),
      ),
      body: AmbientBackdrop(
        alignment: AlignmentDirectional.topCenter,
        child: Consumer<RewardController>(
        builder: (context, controller, _) {
          if (controller.isLoading) {
            return Padding(
              padding: dashboardInsets(context),
              child: const PremiumLoading(rows: 3),
            );
          }

          final reward = controller.reward;
          if (controller.error != null) {
            return PremiumErrorState(
              message: controller.error!,
              onRetry: () {
                final uid = FirebaseAuth.instance.currentUser?.uid;
                if (uid != null) controller.loadReward(uid);
              },
            );
          }
          final points = controller.totalPoints;
          final lifetimePoints = controller.reward?.lifetimePoints ?? points;
          final tier = controller.tier;
          final config = _tiers[tier] ?? _tiers['bronze']!;

          return RefreshIndicator(
            onRefresh: () async {
              final uid = FirebaseAuth.instance.currentUser?.uid;
              if (uid != null) await controller.loadReward(uid);
            },
            child: ListView(
              padding: dashboardInsets(context),
              children: [
                _PointsCard(points: points, tier: tier, config: config),
                const SizedBox(height: 12),
                _TierProgressCard(points: lifetimePoints, config: config),
                _HowToEarnCard(),
                RewardCatalogSection(
                  points: points,
                  onBalanceChanged: () async {
                    final uid = FirebaseAuth.instance.currentUser?.uid;
                    if (uid != null) await controller.loadReward(uid);
                  },
                ),
                DashboardHeading(
                  dashboardText(context, 'My Certificates', 'میری اسناد'),
                ),
                if (reward != null && reward.certificates.isNotEmpty) ...[
                  ...reward.certificates.map(
                    (cert) => _CertificateCard(certificate: cert),
                  ),
                ] else ...[
                  _EmptyCertificates(),
                ],
                if (controller.hasMore)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton(
                      onPressed:
                          controller.loadingMore
                              ? null
                              : () async {
                                try {
                                  await controller.loadMore();
                                } catch (e) {
                                  if (context.mounted) {
                                    AppFeedback.error(context, e);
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
                            : l.loadMore,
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
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadowRed,
            blurRadius: 16,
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
                  dashboardText(context, 'Total Points', 'کل پوائنٹس'),
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(config.icon, color: config.color, size: 16),
                    const SizedBox(width: 5),
                    Text(
                      config.label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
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
                fontWeight: FontWeight.w800,
                height: 1,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'pts',
            style: TextStyle(color: Colors.white70, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class _TierProgressCard extends StatelessWidget {
  final int points;
  final _TierConfig config;

  const _TierProgressCard({required this.points, required this.config});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tierProgress = TierProgress.forPoints(points);
    final currentTier = tierProgress.tier.value;

    return AmbientHeroCard(
      accentGlow: config.color.withValues(
        alpha: Theme.of(context).brightness == Brightness.dark ? 0.16 : 0.08,
      ),
      borderColor: config.color.withValues(alpha: 0.28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.trending_up_rounded, color: c.primary, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  dashboardText(context, 'Tier Progress', 'درجے کی پیشرفت'),
                  style: AppTypography.title(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children:
                RewardTier.values.map((rewardTier) {
                  final t = rewardTier.value;
                  final tc = _RewardsScreen._tiers[t]!;
                  final isActive = tierProgress.tier.index >= rewardTier.index;
                  final isCurrent = currentTier == t;
                  return Column(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color:
                              isActive
                                  ? tc.color.withValues(alpha: 0.16)
                                  : c.surfaceContainer,
                          border: Border.all(
                            color:
                                isCurrent
                                    ? tc.color
                                    : (isActive
                                        ? tc.color.withValues(alpha: 0.45)
                                        : c.outlineVariant),
                            width: isCurrent ? 2 : 1,
                          ),
                        ),
                        child: Icon(
                          tc.icon,
                          color: isActive ? tc.color : c.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        tc.label,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight:
                              isCurrent ? FontWeight.w700 : FontWeight.w500,
                          color: isActive ? tc.color : c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  );
                }).toList(),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: tierProgress.fraction,
              minHeight: 9,
              backgroundColor: c.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(config.color),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 15, color: c.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tierProgress.nextTier == null
                      ? dashboardText(
                        context,
                        'You have reached the highest tier!',
                        'آپ اعلیٰ ترین درجے تک پہنچ چکے ہیں!',
                      )
                      : dashboardText(
                        context,
                        '${tierProgress.pointsToNext} more points to ${tierProgress.nextTier!.label}',
                        '${tierProgress.nextTier!.label} کے لیے ${tierProgress.pointsToNext} مزید پوائنٹس',
                      ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HowToEarnCard extends StatelessWidget {
  final _perks = const [
    _Perk(icon: Icons.bloodtype_outlined, label: 'Donate Blood', points: '+50 pts'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final okTone = AppColors.adaptiveSuccess(context);
    return DashboardPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.emoji_events_outlined, color: c.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dashboardText(
                    context,
                    'How to Earn Points',
                    'پوائنٹس کیسے حاصل کریں',
                  ),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ..._perks.map(
            (p) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: c.primaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(p.icon, color: c.onPrimaryContainer, size: 18),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      dashboardText(context, p.label, 'خون عطیہ کریں'),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: okTone.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(
                        AppSpacing.radiusFull,
                      ),
                    ),
                    child: Text(
                      p.points,
                      style: TextStyle(
                        color: okTone,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CertificateCard extends StatelessWidget {
  final Certificate certificate;

  const _CertificateCard({required this.certificate});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DashboardPanel(
      borderColor: c.primary.withValues(alpha: 0.25),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.workspace_premium_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  certificate.title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  certificate.description,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Text(
                  _formatDate(certificate.issuedDate),
                  textDirection: TextDirection.ltr,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            ),
          ),
          if (certificate.imageUrl == null)
            IconButton(
              tooltip: dashboardText(
                context,
                'Generate certificate',
                'سند تیار کریں',
              ),
              icon:
                  context.watch<RewardController>().generating(certificate.id)
                      ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Icon(Icons.description_outlined),
              onPressed:
                  context.watch<RewardController>().generating(certificate.id)
                      ? null
                      : () async {
                        try {
                          await context
                              .read<RewardController>()
                              .generateCertificate(certificate.id);
                        } catch (e) {
                          if (context.mounted) {
                            AppFeedback.error(context, e);
                          }
                        }
                      },
            ),
          if (certificate.imageUrl != null)
            IconButton(
              icon: Icon(Icons.download_rounded, color: c.primary, size: 22),
              onPressed: () async {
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
                            'سند کھولی نہیں جا سکی۔',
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
                'سند ڈاؤن لوڈ کریں',
              ),
            ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }
}

class _EmptyCertificates extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DashboardPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: c.primaryContainer.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.card_membership_outlined,
                size: 30,
                color: c.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              dashboardText(
                context,
                'No certificates yet',
                'ابھی کوئی سند موجود نہیں',
              ),
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              dashboardText(
                context,
                'Donate blood to earn your first certificate!',
                'اپنی پہلی سند حاصل کرنے کے لیے خون عطیہ کریں!',
              ),
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _TierConfig {
  final String label;
  final IconData icon;
  final Color color;
  const _TierConfig({
    required this.label,
    required this.icon,
    required this.color,
  });
}

class _Perk {
  final IconData icon;
  final String label;
  final String points;
  const _Perk({required this.icon, required this.label, required this.points});
}

class _RewardsScreen {
  static const _tiers = _RewardsScreenState._tiers;
}
