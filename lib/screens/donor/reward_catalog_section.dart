import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/reward_item_model.dart';
import '../../services/rewards_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';

class RewardCatalogSection extends StatefulWidget {
  const RewardCatalogSection({
    required this.points,
    required this.onBalanceChanged,
    super.key,
  });

  final int points;
  final Future<void> Function() onBalanceChanged;

  @override
  State<RewardCatalogSection> createState() => _RewardCatalogSectionState();
}

class _RewardCatalogSectionState extends State<RewardCatalogSection> {
  final RewardsService _service = RewardsService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late final Stream<List<RewardItem>> _catalog = _service.streamActiveCatalog();
  late final Stream<List<Redemption>>? _redemptions =
      _uid == null ? null : _service.streamMyRedemptions(_uid);

  Future<void> _redeem(RewardItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(
              dashboardText(context, 'Redeem reward?', 'انعام حاصل کریں؟'),
            ),
            content: Text(
              dashboardText(
                context,
                'Use ${item.costPoints} points for "${item.title}"?',
                '"${item.title}" کے لیے ${item.costPoints} پوائنٹس استعمال کریں؟',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(dashboardText(context, 'Cancel', 'منسوخ')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(dashboardText(context, 'Redeem', 'حاصل کریں')),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _service.redeem(item.id);
      await widget.onBalanceChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Reward redeemed.',
              'انعام کامیابی سے حاصل کر لیا گیا۔',
            ),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      AppFeedback.error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DashboardHeading(
          dashboardText(context, 'Available rewards', 'دستیاب انعامات'),
        ),
        StreamBuilder<List<RewardItem>>(
          stream: _catalog,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return DashboardErrorPanel(
                message: AppFeedback.message(snapshot.error!),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const PremiumLoading(rows: 1);
            }
            final items = snapshot.data ?? const <RewardItem>[];
            if (items.isEmpty) {
              return _messageCard(
                dashboardText(
                  context,
                  'No rewards are available yet.',
                  'ابھی کوئی انعام دستیاب نہیں۔',
                ),
              );
            }
            final isUrdu = Localizations.localeOf(context).languageCode == 'ur';
            return Column(
              children: [
                for (final item in items)
                  DashboardPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: c.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.card_giftcard_rounded,
                                color: c.onPrimaryContainer,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.titleFor(urdu: isUrdu),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  if (item.description.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      item.description,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(color: c.onSurfaceVariant),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    '${item.costPoints} pts'
                                    '${item.stock == null ? '' : ' · ${item.stock} left'}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelMedium?.copyWith(
                                      color: c.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed:
                                item.blocker(widget.points) == null
                                    ? () => _redeem(item)
                                    : null,
                            child: Text(
                              item.blocker(widget.points) ??
                                  dashboardText(
                                    context,
                                    'Redeem',
                                    'حاصل کریں',
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
        if (_redemptions != null) ...[
          DashboardHeading(
            dashboardText(context, 'My redemptions', 'میرے حاصل کردہ انعامات'),
          ),
          StreamBuilder<List<Redemption>>(
            stream: _redemptions,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return DashboardErrorPanel(
                  message: AppFeedback.message(snapshot.error!),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const PremiumLoading(rows: 1);
              }
              final redemptions = snapshot.data ?? const <Redemption>[];
              if (redemptions.isEmpty) {
                return _messageCard(
                  dashboardText(
                    context,
                    'You have not redeemed a reward yet.',
                    'آپ نے ابھی تک کوئی انعام حاصل نہیں کیا۔',
                  ),
                );
              }
              return Column(
                children: [
                  for (final redemption in redemptions)
                    DashboardPanel(
                      child: Row(
                        children: [
                          Icon(_statusIcon(redemption.status), color: c.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  redemption.title,
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${redemption.costPoints} pts · ${redemption.status}'
                                  '${redemption.createdAt == null ? '' : ' · ${DateFormat.yMMMd().format(redemption.createdAt!)}'}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: c.onSurfaceVariant),
                                ),
                                if (redemption.adminNote.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    redemption.adminNote,
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _messageCard(String message) => DashboardPanel(
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  IconData _statusIcon(String status) => switch (status) {
    'fulfilled' => Icons.check_circle_outline_rounded,
    'cancelled' => Icons.cancel_outlined,
    _ => Icons.hourglass_top_rounded,
  };
}
