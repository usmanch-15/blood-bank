import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../models/donation_model.dart';
import '../../models/enums.dart';
import '../../services/firestore_service.dart';
import 'donor_logic.dart';
import 'donor_navigation.dart';
import 'widgets/donor_widgets.dart';

/// Confirmed donations (`donations` where donorId == me), newest first.
class DonationHistoryScreen extends StatefulWidget {
  const DonationHistoryScreen({super.key, this.embedded = false, this.actions});

  /// True when shown as a dashboard tab (no back arrow).
  final bool embedded;
  final List<Widget>? actions;

  @override
  State<DonationHistoryScreen> createState() => _DonationHistoryScreenState();
}

class _DonationHistoryScreenState extends State<DonationHistoryScreen> {
  final _db = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<List<DonationModel>>? _stream =
      _uid == null ? null : _db.streamDonationHistory(_uid);

  Color _statusColor(DonationStatus s) {
    switch (s) {
      case DonationStatus.completed:
        return AppColors.success;
      case DonationStatus.accepted:
        return AppColors.info;
      case DonationStatus.cancelled:
        return AppColors.textSecondary;
      case DonationStatus.disputed:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Donation History'),
        automaticallyImplyLeading: !widget.embedded,
        actions: widget.actions,
      ),
      body: _stream == null
          ? const EmptyState(
              icon: Icons.lock_outline, title: 'Please sign in again.')
          : StreamBuilder<List<DonationModel>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: friendlyError(snap.error),
                    onRetry: () => setState(
                        () => _stream = _db.streamDonationHistory(_uid!)),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data!;
                if (items.isEmpty) {
                  return const EmptyState(
                    icon: Icons.volunteer_activism,
                    title: 'No donations yet',
                    message:
                        'When a requester confirms they received your blood, the donation appears here and you earn 50 points.',
                  );
                }
                final confirmed = items
                    .where((d) => d.donationStatus == DonationStatus.completed)
                    .toList();
                final points =
                    confirmed.fold<int>(0, (sum, d) => sum + d.pointsEarned);
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _stat('${confirmed.length}', 'Confirmed'),
                            _stat('$points', 'Points earned'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final d in items) _tile(d),
                  ],
                );
              },
            ),
    );
  }

  Widget _stat(String value, String label) => Column(
        children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryRed)),
          Text(label, style: const TextStyle(color: AppColors.textSecondary)),
        ],
      );

  Widget _tile(DonationModel d) {
    final s = d.donationStatus;
    final requestId = d.requestId;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: BloodGroupBadge(d.bloodGroup, size: 40),
        title: Text(d.hospitalName.isEmpty ? 'Donation' : d.hospitalName),
        subtitle: Text(
          '${DateFormat('d MMM yyyy').format(d.donationDate.toLocal())}'
          '${s == DonationStatus.completed ? ' · +${d.pointsEarned} points' : ''}',
        ),
        trailing: StatusChip(
            label: donationStatusLabel(s), color: _statusColor(s)),
        onTap: requestId == null
            ? null
            : () => openRequestTracking(context, requestId),
      ),
    );
  }
}
