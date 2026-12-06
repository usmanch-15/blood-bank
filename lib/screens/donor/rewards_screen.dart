import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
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
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('rewards.title'))),
      body: _stream == null
          ? EmptyState(
              icon: Icons.lock_outline, title: l.t('history.signInAgain'))
          : StreamBuilder<UserModel?>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: l.m(friendlyError(snap.error)),
                    onRetry: () =>
                        setState(() => _stream = _db.streamUser(_uid!)),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final user = snap.data;
                if (user == null) {
                  return EmptyState(
                      icon: Icons.person_off, title: l.t('rewards.profileNotFound'));
                }
                return _body(user);
              },
            ),
    );
  }

  Widget _body(UserModel user) {
    final l = context.l10n;
    final brightness = Theme.of(context).brightness;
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
                Icon(Icons.workspace_premium,
                    size: 56, color: color, semanticLabel: l.rewardTier(p.tier)),
                Text(l.t('rewards.tierDonor', {'tier': l.rewardTier(p.tier)}),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: AppColors.readableOn(color, brightness))),
                const SizedBox(height: 4),
                Text(
                    '${l.t('rewards.toSpend', {'points': user.rewardPoints})} · '
                    '${l.tp('rewards.confirmedDonations', user.totalDonations)}',
                    textAlign: TextAlign.center),
                Text(l.t('rewards.lifetime', {'points': p.points}),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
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
                      ? l.t('rewards.topTier')
                      : '${l.t('rewards.pointsToNext', {'points': p.pointsToNext, 'tier': l.rewardTier(next)})} '
                          '${l.tp('rewards.aboutMore', donationsToNext)}',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(l.t('rewards.howToEarn'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.bloodtype, color: AppColors.primaryRed),
                title: Text(l.t('rewards.perDonation',
                    {'points': AppConstants.pointsPerDonation})),
                subtitle: Text(l.t('rewards.perDonation.subtitle')),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l.t('rewards.acceptNoPoints')),
                subtitle: Text(l.t('rewards.acceptNoPoints.subtitle')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(l.t('rewards.tiers'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        Card(
          child: Column(
            children: [
              for (final t in RewardTier.values)
                ListTile(
                  leading: Icon(Icons.workspace_premium, color: tierColor(t)),
                  title: Text(l.rewardTier(t)),
                  subtitle: Text(l.t('rewards.minPoints', {'points': t.minPoints})),
                  trailing: t == p.tier
                      ? StatusChip(
                          label: l.t('rewards.current'), color: AppColors.success)
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(l.t('rewards.usePoints'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        Text(l.t('rewards.usePoints.subtitle'),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        _catalogSection(user),
        _redemptionsSection(),
        const SizedBox(height: 16),
        Text(l.t('rewards.certificates'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.card_membership, color: AppColors.primaryRed),
                title: Text(l.t('rewards.myCertificates')),
                subtitle: Text(l.t('rewards.myCertificates.subtitle')),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const DonationHistoryScreen())),
              ),
              ListTile(
                leading: const Icon(Icons.qr_code_2),
                title: Text(l.t('rewards.verifyCertificate')),
                subtitle: Text(l.t('rewards.verifyCertificate.subtitle')),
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
    final l = context.l10n;
    final urdu = l.isUrdu;
    return StreamBuilder<List<RewardItem>>(
      stream: _catalog,
      builder: (context, snap) {
        if (snap.hasError) {
          return Card(child: ListTile(title: Text(l.m(friendlyError(snap.error)))));
        }
        if (!snap.hasData) {
          return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()));
        }
        final items = snap.data!;
        if (items.isEmpty) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.redeem),
              title: Text(l.t('rewards.noRewards')),
              subtitle: Text(l.t('rewards.noRewards.subtitle')),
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
    final l = context.l10n;
    final blocker = _blockerText(l, item, points);
    final busy = _redeeming == item.id;
    final details = [
      if (item.description.isNotEmpty) item.description,
      '${l.tp('common.pointsCount', item.costPoints)}'
          '${item.stock == null ? '' : ' · ${l.t('rewards.stockLeft', {'count': item.stock})}'}',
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
            : Text(l.t('rewards.redeem')),
      ),
    );
  }

  /// Localised form of [RewardItem.blocker] (same rules).
  static String? _blockerText(AppLocalizations l, RewardItem item, int points) {
    if (item.blocker(points) == null) return null;
    if (!item.active) return l.t('rewards.blocker.unavailable');
    if (!item.inStock) return l.t('rewards.blocker.outOfStock');
    return l.tp('rewards.blocker.needsMore', item.costPoints - points);
  }

  Future<void> _redeem(RewardItem item) async {
    final l = context.l10n;
    final title = item.titleFor(urdu: l.isUrdu);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.t('rewards.redeemTitle', {'title': title})),
        content: Text(l.t('rewards.redeemBody', {'points': item.costPoints})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.t('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.t('rewards.redeemFor', {'points': item.costPoints}))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _redeeming = item.id);
    try {
      await _rewards.redeem(item.id);
      messenger.showSnackBar(SnackBar(content: Text(l.t('rewards.redeemed'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(l.m(friendlyError(e))), backgroundColor: AppColors.error));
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
        final l = context.l10n;
        final list = snap.data ?? const <Redemption>[];
        if (list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Text(l.t('rewards.myRedemptions'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            Card(
              child: Column(
                children: [
                  for (final r in list)
                    ListTile(
                      dense: true,
                      title: Text(r.title),
                      subtitle: Text([
                        l.tp('common.pointsCount', r.costPoints),
                        if (r.createdAt != null)
                          '${r.createdAt!.toLocal().day}/${r.createdAt!.toLocal().month}/${r.createdAt!.toLocal().year}',
                        if (r.refunded) l.t('rewards.refunded'),
                        if (r.adminNote.isNotEmpty) r.adminNote,
                      ].join(' · ')),
                      trailing: StatusChip(
                        label: l.t('rewards.redemption.${_redemptionKey(r.status)}'),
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

String _redemptionKey(String status) => status == Redemption.fulfilled ||
        status == Redemption.cancelled
    ? status
    : Redemption.pending;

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
