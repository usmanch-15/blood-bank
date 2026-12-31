import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../utils/feedback.dart';
import '../../../widgets/dashboard_components.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminFlaggedReportsScreen extends StatefulWidget {
  const AdminFlaggedReportsScreen({super.key});

  @override
  State<AdminFlaggedReportsScreen> createState() =>
      _AdminFlaggedReportsScreenState();
}

class _AdminFlaggedReportsScreenState extends State<AdminFlaggedReportsScreen> {
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream:
          FirebaseFirestore.instance
              .collection('misuse_reports')
              .orderBy('reportedAt', descending: true)
              .limit(50)
              .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return PremiumErrorState(
            message: AppFeedback.message(snap.error!),
            onRetry: () => setState(() {}),
          );
        }
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: PremiumLoading(rows: 4),
          );
        }
        final docs = snap.data!.docs;
        if (docs.isEmpty) {
          return PremiumEmptyState(
            icon: Icons.flag_outlined,
            title: dashboardText(context, 'No reports.', 'کوئی رپورٹ نہیں۔'),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(24),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final v = docs[index].data();
            final status = (v['status'] ?? 'open').toString();
            final target =
                v['targetRequestId']?.toString() ??
                v['targetUserId']?.toString() ??
                docs[index].id;
            final reason = (v['reason'] ?? '').toString();
            return AdminPanelCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          target,
                          style: t.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (reason.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            reason,
                            style: t.bodySmall?.copyWith(
                              color: c.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AdminStatusPill(status: status),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
