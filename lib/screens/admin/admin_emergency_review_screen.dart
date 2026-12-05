import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../models/model_utils.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Emergency review queue: critical/urgent requests wait in pending_review
/// until an admin approves, rejects, flags or asks for clarification.
/// Unreviewed requests are escalated after 2 h by escalateEmergencyReviews.
class AdminEmergencyReviewPage extends StatefulWidget {
  const AdminEmergencyReviewPage({super.key});

  @override
  State<AdminEmergencyReviewPage> createState() => _AdminEmergencyReviewPageState();
}

const _decisions = {
  'approve': 'Approve',
  'reject': 'Reject',
  'flag': 'Flag',
  'clarification': 'Ask for clarification',
};

class _AdminEmergencyReviewPageState extends State<AdminEmergencyReviewPage> {
  final _svc = AdminService();
  String _tab = 'pending_review';
  int _gen = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminPageHeader('Emergency review', subtitle: 'A note is required with every decision', actions: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pending_review', label: Text('Pending')),
              ButtonSegment(value: 'clarification', label: Text('Awaiting reply')),
              ButtonSegment(value: 'flagged', label: Text('Flagged')),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('review-$_tab-$_gen'),
            query: _svc.col('blood_requests').where('reviewStatus', isEqualTo: _tab).orderBy('createdAt', descending: true),
            emptyText: 'Queue is empty',
            itemBuilder: (context, doc) {
              final r = doc.data() ?? const {};
              final created = parseDate(r['createdAt']);
              final overdue = created != null && DateTime.now().difference(created).inHours >= 2;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text('${r['bloodGroup']} · ${r['unitsNeeded'] ?? 1} unit(s)',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        StatusPill(r['urgency']),
                        if (r['isSos'] == true) const StatusPill('sos'),
                        if (overdue && _tab == 'pending_review')
                          const Text('Waiting over 2 h', style: TextStyle(color: AppColors.error)),
                      ]),
                      const SizedBox(height: 6),
                      KV('Patient', '${r['patientName'] ?? '—'} (${r['patientAge'] ?? '?'}, ${r['patientGender'] ?? '?'})'),
                      KV('Hospital', '${r['hospitalName'] ?? '—'} ${r['hospitalAddress'] ?? ''}'),
                      KV('Requester', r['requesterName']),
                      KV('Required by', fmtDateTime(r['requiredBy'])),
                      KV('Created', fmtDateTime(r['createdAt'])),
                      if ((r['notes'] ?? '').toString().isNotEmpty) KV('Notes', r['notes']),
                      if (r['reviewNote'] != null) KV('Last admin note', r['reviewNote']),
                      if (r['clarificationReply'] != null) KV('Requester reply', r['clarificationReply']),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed: () => _review(doc.id),
                          icon: const Icon(Icons.gavel),
                          label: const Text('Review request'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _review(String id) async {
    final r = await showDecisionDialog(context, title: 'Review emergency request', choices: _decisions);
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.reviewEmergencyRequest(id, r.choice, r.note),
        success: 'Decision saved: ${_decisions[r.choice]}');
    if (ok && mounted) setState(() => _gen++);
  }
}
