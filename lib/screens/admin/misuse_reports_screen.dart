import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/admin_service.dart';
import 'admin_donations_screen.dart' show resolveDonationDispute;
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

const _reportStatuses = ['pending', 'investigating', 'resolved', 'dismissed'];

/// Misuse reports and donation disputes: change status with an admin note.
class AdminReportsPage extends StatefulWidget {
  const AdminReportsPage({super.key});

  @override
  State<AdminReportsPage> createState() => _AdminReportsPageState();
}

class _AdminReportsPageState extends State<AdminReportsPage> {
  final _svc = AdminService();
  String? _status = 'pending';
  int _gen = 0;

  Query<Map<String, dynamic>> get _query {
    Query<Map<String, dynamic>> q = _svc.col('misuse_reports');
    if (_status != null) q = q.where('status', isEqualTo: _status);
    return q.orderBy('createdAt', descending: true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.section.reports'), actions: [
          FilterDropdown(label: l.t('admin.filter.status'), value: _status, values: _reportStatuses, onChanged: (v) => setState(() => _status = v)),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('rep-$_status-$_gen'),
            query: _query,
            emptyText: l.t('admin.reports.empty'),
            itemBuilder: (context, doc) {
              final r = doc.data() ?? const {};
              return Card(
                child: ExpansionTile(
                  leading: const ExcludeSemantics(child: Icon(Icons.report_outlined)),
                  title: Text('${adminValueLabel(context, r['reportType'])}: ${r['title'] ?? ''}'),
                  subtitle: Text(l.t('admin.reports.subtitle', {'date': fmtDateTime(r['createdAt']), 'reporter': r['reporterId']})),
                  trailing: StatusPill(r['status']),
                  childrenPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
                  children: [
                    KV(l.t('admin.kv.description'), r['description']),
                    KV(l.t('admin.kv.reportedUser'), r['reportedUserId']),
                    KV(l.t('admin.kv.request'), r['requestId']),
                    if (r['conversationId'] != null) KV(l.t('admin.kv.conversation'), r['conversationId']),
                    KV(l.t('admin.kv.evidence'), r['evidence']),
                    KV(l.t('admin.kv.adminNotes'), r['adminNotes']),
                    KV(l.t('admin.kv.reviewed'), fmtDateTime(r['reviewedAt'])),
                    if (r['donationId'] != null) KV(l.t('admin.kv.donation'), r['donationId']),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Wrap(spacing: 8, children: [
                        if (r['reportType'] == 'donation_dispute' && r['donationId'] is String
                            && !['resolved', 'dismissed'].contains(r['status']))
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await resolveDonationDispute(context, r['donationId'] as String);
                              if (ok && mounted) setState(() => _gen++);
                            },
                            icon: const Icon(Icons.gavel),
                            label: Text(l.t('admin.reports.resolveDispute')),
                          ),
                        FilledButton.icon(
                          onPressed: () => _update(doc.id, (r['status'] ?? 'pending').toString()),
                          icon: const Icon(Icons.edit_note),
                          label: Text(l.t('admin.reports.updateStatus')),
                        ),
                      ]),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _update(String id, String current) async {
    final l = context.l10n;
    final choices = {for (final s in _reportStatuses) s: adminValueLabel(context, s)};
    final d = await showDecisionDialog(
      context,
      title: l.t('admin.reports.updateTitle'),
      choices: choices,
      initial: current == 'pending' ? 'investigating' : current,
      noteLabel: l.t('admin.reports.noteLabel'),
      confirmLabel: l.t('admin.reports.saveStatus'),
    );
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.updateReport(id, d.choice, d.note),
        success: l.t('admin.reports.marked', {'status': choices[d.choice]}));
    if (ok && mounted) setState(() => _gen++);
  }
}
