import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/reward_item_model.dart';
import '../../services/rewards_service.dart';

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
            title: const Text('Redeem reward?'),
            content: Text('Use ${item.costPoints} points for "${item.title}"?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Redeem'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await _service.redeem(item.id);
      await widget.onBalanceChanged();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Reward redeemed.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not redeem reward: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Available rewards',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      StreamBuilder<List<RewardItem>>(
        stream: _catalog,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _messageCard('Could not load rewards: ${snapshot.error}');
          }
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snapshot.data ?? const <RewardItem>[];
          if (items.isEmpty) {
            return _messageCard('No rewards are available yet.');
          }
          final isUrdu = Localizations.localeOf(context).languageCode == 'ur';
          return Column(
            children: [
              for (final item in items)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.card_giftcard),
                    title: Text(item.titleFor(urdu: isUrdu)),
                    subtitle: Text(
                      '${item.description.isEmpty ? '' : '${item.description}\n'}'
                      '${item.costPoints} points'
                      '${item.stock == null ? '' : ' · ${item.stock} left'}',
                    ),
                    isThreeLine: item.description.isNotEmpty,
                    trailing: FilledButton(
                      onPressed:
                          item.blocker(widget.points) == null
                              ? () => _redeem(item)
                              : null,
                      child: Text(
                        item.blocker(widget.points) == null
                            ? 'Redeem'
                            : item.blocker(widget.points)!,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      if (_redemptions != null) ...[
        const SizedBox(height: 16),
        Text(
          'My redemptions',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        StreamBuilder<List<Redemption>>(
          stream: _redemptions,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _messageCard(
                'Could not load redemption history: ${snapshot.error}',
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final redemptions = snapshot.data ?? const <Redemption>[];
            if (redemptions.isEmpty) {
              return _messageCard('You have not redeemed a reward yet.');
            }
            return Column(
              children: [
                for (final redemption in redemptions)
                  Card(
                    child: ListTile(
                      leading: Icon(_statusIcon(redemption.status)),
                      title: Text(redemption.title),
                      subtitle: Text(
                        '${redemption.costPoints} points · ${redemption.status}'
                        '${redemption.createdAt == null ? '' : ' · ${DateFormat.yMMMd().format(redemption.createdAt!)}'}'
                        '${redemption.adminNote.isEmpty ? '' : '\n${redemption.adminNote}'}',
                      ),
                      isThreeLine: redemption.adminNote.isNotEmpty,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ],
  );

  Widget _messageCard(String message) => Card(
    child: Padding(padding: const EdgeInsets.all(16), child: Text(message)),
  );

  IconData _statusIcon(String status) => switch (status) {
    'fulfilled' => Icons.check_circle_outline,
    'cancelled' => Icons.cancel_outlined,
    _ => Icons.hourglass_top,
  };
}
