import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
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

/// Decision value -> l10n key.
const _decisions = {
  'approve': 'admin.review.approve',
  'reject': 'admin.review.reject',
  'flag': 'admin.review.flag',
  'clarification': 'admin.review.clarification',
};

class _AdminEmergencyReviewPageState extends State<AdminEmergencyReviewPage> {
  final _svc = AdminService();
  String _tab = 'pending_review';
  int _gen = 0;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.section.emergency'), subtitle: l.t('admin.review.noteHint'), actions: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'pending_review', label: Text(l.t('admin.review.tab.pending'))),
              ButtonSegment(value: 'clarification', label: Text(l.t('admin.review.tab.awaiting'))),
              ButtonSegment(value: 'flagged', label: Text(l.t('admin.review.tab.flagged'))),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('review-$_tab-$_gen'),
            query: _svc.col('blood_requests').where('reviewStatus', isEqualTo: _tab).orderBy('createdAt', descending: true),
            emptyText: l.t('admin.review.empty'),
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
                        Text(
                            l.t('admin.review.units', {
                              'group': r['bloodGroup'],
                              'units': l.tp('common.unitsCount', (r['unitsNeeded'] as num?) ?? 1),
                            }),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        StatusPill(r['urgency']),
                        if (r['isSos'] == true) const StatusPill('sos'),
                        if (overdue && _tab == 'pending_review')
                          Text(l.t('admin.review.overdue'),
                              style: TextStyle(color: AppColors.readableOn(AppColors.error, Theme.of(context).brightness))),
                      ]),
                      const SizedBox(height: 6),
                      KV(l.t('admin.kv.patient'), '${r['patientName'] ?? '—'} (${r['patientAge'] ?? '?'}, ${adminValueLabel(context, r['patientGender'] ?? '?')})'),
                      KV(l.t('admin.kv.hospital'), '${r['hospitalName'] ?? '—'} ${r['hospitalAddress'] ?? ''}'),
                      KV(l.t('admin.kv.requester'), r['requesterName']),
                      KV(l.t('admin.kv.requiredBy'), fmtDateTime(r['requiredBy'])),
                      KV(l.t('admin.kv.created'), fmtDateTime(r['createdAt'])),
                      if ((r['notes'] ?? '').toString().isNotEmpty) KV(l.t('admin.kv.notes'), r['notes']),
                      if (r['reviewNote'] != null) KV(l.t('admin.kv.lastAdminNote'), r['reviewNote']),
                      if (r['clarificationReply'] != null) KV(l.t('admin.kv.requesterReply'), r['clarificationReply']),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton.icon(
                          onPressed: () => _review(doc.id),
                          icon: const Icon(Icons.gavel),
                          label: Text(l.t('admin.review.button')),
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
    final l = context.l10n;
    final choices = {for (final e in _decisions.entries) e.key: l.t(e.value)};
    final r = await showDecisionDialog(context, title: l.t('admin.review.dialogTitle'), choices: choices);
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.reviewEmergencyRequest(id, r.choice, r.note),
        success: l.t('admin.decisionSaved', {'decision': choices[r.choice]}));
    if (ok && mounted) setState(() => _gen++);
  }
}
