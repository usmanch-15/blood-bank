import 'package:cloud_firestore/cloud_firestore.dart';
import '../../widgets/paged_records.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';

import '../../models/donation_model.dart';
import '../../l10n/app_localizations.dart';
import 'certificate_preview_screen.dart';
import 'certificate_verification_screen.dart';
import '../../services/workflow_service.dart';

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
            tooltip: 'Verify certificate',
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const CertificateVerificationScreen(),
                  ),
                ),
            icon: const Icon(Icons.qr_code_scanner),
          ),
      ],
    ),
    body:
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
                  (context, doc) => _buildDonationCard(
                    DonationModel.fromFirestore(doc.data(), doc.id),
                  ),
            ),
  );

  Widget _buildDonationCard(DonationModel donation) {
    final dateFormat = DateFormat('MMM dd, yyyy');

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppColors.primaryRed.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bloodtype,
                color: AppColors.primaryRed,
                size: 30,
              ),
            ),
            const SizedBox(width: 15),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dateFormat.format(donation.donationDate),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${_receiver ? donation.donorName.split(' ').first : donation.location} • ${donation.statusLabel}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppLocalizations.of(context).medicalEligibilityDisclaimer,
                  ),
                  if (donation.certificateUrl != null)
                    const Text('Certificate available'),
                  if (!_receiver && donation.statusLabel == 'completed')
                    TextButton.icon(
                      onPressed:
                          () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder:
                                  (_) => CertificatePreviewScreen(
                                    donation: donation,
                                  ),
                            ),
                          ),
                      icon: const Icon(Icons.workspace_premium_outlined),
                      label: const Text('View / share certificate'),
                    ),
                  if (!_receiver && donation.statusLabel == 'completed')
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () => _acknowledge(donation.id),
                          child: Text(
                            AppLocalizations.of(context).acknowledgeDonation,
                          ),
                        ),
                        TextButton(
                          onPressed: () => _dispute(donation.id),
                          child: Text(
                            AppLocalizations.of(context).disputeDonation,
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.star,
                        size: 14,
                        color: AppColors.warning,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${donation.pointsEarned} points earned',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primaryRed,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                donation.bloodGroup,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acknowledge(String id) async =>
      WorkflowService.call('acknowledgeDonation', {'donationId': id});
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
      await WorkflowService.call('disputeDonation', {
        'donationId': id,
        'reason': reason,
      });
    }
  }
}
