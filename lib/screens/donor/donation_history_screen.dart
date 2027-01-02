import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../constants/app_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/donation_model.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/paged_records.dart';
import '../../widgets/status_badge.dart';
import 'certificate_preview_screen.dart';
import 'certificate_verification_screen.dart';

/// Donation History Screen - View all past donations
class DonationHistoryScreen extends StatefulWidget {
  const DonationHistoryScreen({super.key});

  @override
  State<DonationHistoryScreen> createState() => _DonationHistoryScreenState();
}

class _DonationHistoryScreenState extends State<DonationHistoryScreen> {
  final user = FirebaseAuth.instance.currentUser;
  bool _receiver = false;

  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance.collection('users').doc(user?.uid).get().then((
      doc,
    ) {
      if (mounted) {
        setState(() => _receiver = doc.data()?['role'] == 'receiver');
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(AppLocalizations.of(context).donationHistory),
      actions: [
        if (user != null)
          IconButton(
            tooltip: dashboardText(
              context,
              'Verify certificate',
              'سند کی تصدیق کریں',
            ),
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const CertificateVerificationScreen(),
                  ),
                ),
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
      ],
    ),
    body: AmbientBackdrop(
      child:
          user == null
              ? Center(child: Text(AppLocalizations.of(context).pleaseSignIn))
              : PagedRecords(
                query: FirebaseFirestore.instance
                    .collection('donations')
                    .where(
                      _receiver ? 'requesterId' : 'donorId',
                      isEqualTo: user!.uid,
                    )
                    .orderBy('donationDate', descending: true),
                itemBuilder:
                    (context, doc) => Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: _buildDonationCard(
                        DonationModel.fromFirestore(doc.data(), doc.id),
                      ),
                    ),
              ),
    ),
  );

  Widget _buildDonationCard(DonationModel donation) {
    final dateFormat = DateFormat('MMM dd, yyyy');
    final warnTone = AppColors.adaptiveWarning(context);
    final completed = donation.statusLabel == 'completed';

    return DashboardPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BloodTypeBadge(bloodGroup: donation.bloodGroup, fontSize: 14),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateFormat.format(donation.donationDate),
                      style: AppTypography.subheading(context),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      '${_receiver ? donation.donorName.split(' ').first : donation.location} • ${donation.statusLabel}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(context),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: warnTone.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.star_rounded, size: 14, color: warnTone),
                    const SizedBox(width: AppSpacing.xs),
                    Text(
                      '+${donation.pointsEarned} pts',
                      style: AppTypography.caption(
                        context,
                        color: warnTone,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            AppLocalizations.of(context).medicalEligibilityDisclaimer,
            style: AppTypography.caption(context),
          ),
          if (donation.certificateUrl != null) ...[
            const SizedBox(height: 6),
            Text(
              dashboardText(
                context,
                'Certificate available',
                'سند دستیاب ہے',
              ),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.adaptiveSuccess(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          if (!_receiver && completed) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder:
                              (_) =>
                                  CertificatePreviewScreen(donation: donation),
                        ),
                      ),
                  icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                  label: Text(
                    dashboardText(
                      context,
                      'View / share certificate',
                      'سند دیکھیں / شیئر کریں',
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _acknowledge(donation.id),
                  child: Text(
                    AppLocalizations.of(context).acknowledgeDonation,
                  ),
                ),
                TextButton(
                  onPressed: () => _dispute(donation.id),
                  child: Text(AppLocalizations.of(context).disputeDonation),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _acknowledge(String id) async {
    try {
      await WorkflowService.call('acknowledgeDonation', {'donationId': id});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                'Donation acknowledged.',
                'عطیہ کی تصدیق ہو گئی۔',
              ),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    }
  }

  Future<void> _dispute(String id) async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(AppLocalizations.of(context).disputeDonation),
            content: TextField(
              controller: c,
              maxLength: 1000,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).reason,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(AppLocalizations.of(context).cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, c.text.trim()),
                child: Text(AppLocalizations.of(context).submitAction),
              ),
            ],
          ),
    );
    c.dispose();
    if (reason != null && reason.isNotEmpty) {
      try {
        await WorkflowService.call('disputeDonation', {
          'donationId': id,
          'reason': reason,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                dashboardText(
                  context,
                  'Dispute submitted.',
                  'اختلاف جمع کرا دیا گیا۔',
                ),
              ),
            ),
          );
        }
      } catch (e) {
        if (mounted) AppFeedback.error(context, e);
      }
    }
  }
}
