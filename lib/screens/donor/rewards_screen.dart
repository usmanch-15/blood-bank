import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../models/reward_item_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/rewards_service.dart';
import '../../utils/reward_tiers.dart';
import 'certificate_verify_screen.dart';
import 'donation_history_screen.dart';
import 'widgets/donor_widgets.dart';

Color tierColor(RewardTier t) {
  switch (t) {
    case RewardTier.bronze:
      return const Color(0xFFCD7F32);
    case RewardTier.silver:
      return const Color(0xFF9E9E9E);
    case RewardTier.gold:
      return const Color(0xFFD4A017);
    case RewardTier.platinum:
      return const Color(0xFF5C6BC0);
  }
}

/// Points, tier progress, rewards catalog + redemptions, certificates and
/// "Verify a certificate". Points are server-awarded; the tier comes from
/// lifetime points, so redeeming never lowers it (contract v4).
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  final _db = FirestoreService();
  final _rewards = RewardsService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<UserModel?>? _stream = _uid == null ? null : _db.streamUser(_uid);
  late final Stream<List<RewardItem>> _catalog = _rewards.streamActiveCatalog();
  late final Stream<List<Redemption>>? _mine =
      _uid == null ? null : _rewards.streamMyRedemptions(_uid);
  String? _redeeming;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rewards')),
      body: _stream == null
          ? const EmptyState(
              icon: Icons.lock_outline, title: 'Please sign in again.')
          : StreamBuilder<UserModel?>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: friendlyError(snap.error),
                    onRetry: () =>
                        setState(() => _stream = _db.streamUser(_uid!)),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final user = snap.data;
                if (user == null) {
                  return const EmptyState(
                      icon: Icons.person_off, title: 'Profile not found');
                }
                return _body(user);
              },
            ),
    );
  }

  Widget _body(UserModel user) {
    final p = TierProgress.forPoints(user.lifetimePoints);
    final color = tierColor(p.tier);
    final next = p.nextTier;
    final donationsToNext = next == null
        ? 0
        : (p.pointsToNext / AppConstants.pointsPerDonation).ceil();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(Icons.workspace_premium, size: 56, color: color),
                Text('${p.tier.label} donor',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: color)),
                const SizedBox(height: 4),
                Text('${user.rewardPoints} points to spend · ${user.totalDonations} confirmed donation${user.totalDonations == 1 ? '' : 's'}'),
                Text('${p.points} lifetime points (decides your tier)',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: p.fraction,
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(8),
                  color: color,
                ),
                const SizedBox(height: 8),
                Text(
                  next == null
                      ? 'You have reached the highest tier. Thank you!'
                      : '${p.pointsToNext} points to ${next.label} '
                          '(about $donationsToNext more donation${donationsToNext == 1 ? '' : 's'})',
                  style: const TextStyle(color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        const Text('How to earn points',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.bloodtype, color: AppColors.primaryRed),
                title: Text(
                    '+${AppConstants.pointsPerDonation} points per confirmed donation'),
                subtitle: Text(
                    'Points are added automatically when the requester confirms they received your blood.'),
              ),
              ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Accepting a request does not earn points'),
                subtitle: Text('Only confirmed donations count.'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Tiers',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        Card(
          child: Column(
            children: [
              for (final t in RewardTier.values)
                ListTile(
                  leading: Icon(Icons.workspace_premium, color: tierColor(t)),
                  title: Text(t.label),
                  subtitle: Text('${t.minPoints}+ points'),
                  trailing: t == p.tier
                      ? const StatusChip(
                          label: 'Current', color: AppColors.success)
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Use your points',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const Text('Redeeming spends points but never lowers your tier.',
            style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 4),
        _catalogSection(user),
        _redemptionsSection(),
        const SizedBox(height: 16),
        const Text('Certificates',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.card_membership, color: AppColors.primaryRed),
                title: const Text('My donation certificates'),
                subtitle: const Text(
                    'Download, print or share a PDF for each confirmed donation.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const DonationHistoryScreen())),
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_2),
                title: const Text('Verify a certificate'),
                subtitle: const Text('Enter or paste a BLOODBANK-CERT code.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const CertificateVerifyScreen())),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _catalogSection(UserModel user) {
    final urdu = Localizations.localeOf(context).languageCode == 'ur';
    return StreamBuilder<List<RewardItem>>(
      stream: _catalog,
      builder: (context, snap) {
        if (snap.hasError) {
          return Card(child: ListTile(title: Text(friendlyError(snap.error))));
        }
        if (!snap.hasData) {
          return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()));
        }
        final items = snap.data!;
        if (items.isEmpty) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.redeem),
              title: Text('No rewards yet'),
              subtitle: Text('Keep donating — rewards will appear here.'),
            ),
          );
        }
        return Card(
          child: Column(
            children: [
              for (final item in items)
                _itemTile(item, user.rewardPoints, urdu),
            ],
          ),
        );
      },
    );
  }

  Widget _itemTile(RewardItem item, int points, bool urdu) {
    final blocker = item.blocker(points);
    final busy = _redeeming == item.id;
    final details = [
      if (item.description.isNotEmpty) item.description,
      '${item.costPoints} points'
          '${item.stock == null ? '' : ' · ${item.stock} left'}',
      ?blocker,
    ].join('\n');
    return ListTile(
      leading: const Icon(Icons.redeem, color: AppColors.primaryRed),
      title: Text(item.titleFor(urdu: urdu)),
      subtitle: Text(details),
      isThreeLine: item.description.isNotEmpty || blocker != null,
      trailing: FilledButton(
        onPressed: blocker != null || _redeeming != null ? null : () => _redeem(item),
        child: busy
            ? const SizedBox(
                width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('Redeem'),
      ),
    );
  }

  Future<void> _redeem(RewardItem item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Redeem "${item.title}"?'),
        content: Text(
            '${item.costPoints} points will be deducted. Your tier stays the same. '
            'An admin will contact you to hand over the reward.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Redeem for ${item.costPoints} points')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _redeeming = item.id);
    try {
      await _rewards.redeem(item.id);
      messenger.showSnackBar(const SnackBar(
          content: Text('Redeemed! You can follow it under "My redemptions".')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(friendlyError(e)), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _redeeming = null);
    }
  }

  Widget _redemptionsSection() {
    final stream = _mine;
    if (stream == null) return const SizedBox.shrink();
    return StreamBuilder<List<Redemption>>(
      stream: stream,
      builder: (context, snap) {
        final list = snap.data ?? const <Redemption>[];
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            const Text('My redemptions',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Card(
              child: Column(
                children: [
                  for (final r in list)
                    ListTile(
                      dense: true,
                      title: Text(r.title),
                      subtitle: Text([
                        '${r.costPoints} points',
                        if (r.createdAt != null)
                          '${r.createdAt!.toLocal().day}/${r.createdAt!.toLocal().month}/${r.createdAt!.toLocal().year}',
                        if (r.refunded) 'points refunded',
                        if (r.adminNote.isNotEmpty) r.adminNote,
                      ].join(' · ')),
                      trailing: StatusChip(
                        label: redemptionStatusLabel(r.status),
                        color: r.status == Redemption.fulfilled
                            ? AppColors.success
                            : r.status == Redemption.cancelled
                                ? AppColors.textSecondary
                                : AppColors.warning,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

String redemptionStatusLabel(String status) {
  switch (status) {
    case Redemption.fulfilled:
      return 'Fulfilled';
    case Redemption.cancelled:
      return 'Cancelled';
    default:
      return 'Pending';
  }
}
