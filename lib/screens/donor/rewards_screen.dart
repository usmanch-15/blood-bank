import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/reward_tiers.dart';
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

/// Points, tier progress and how to earn. Points are server-awarded.
class RewardsScreen extends StatefulWidget {
  const RewardsScreen({super.key});

  @override
  State<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends State<RewardsScreen> {
  final _db = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<UserModel?>? _stream = _uid == null ? null : _db.streamUser(_uid);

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
    final p = TierProgress.forPoints(user.rewardPoints);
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
                Text('${p.points} points · ${user.totalDonations} confirmed donation${user.totalDonations == 1 ? '' : 's'}'),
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
        const Card(
          child: ListTile(
            leading: Icon(Icons.card_membership),
            title: Text('Donation certificates'),
            subtitle: Text('Coming soon'),
            enabled: false,
          ),
        ),
      ],
    );
  }
}
