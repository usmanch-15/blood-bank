import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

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
    return Column(
      children: [
        AdminPageHeader('Reports', actions: [
          FilterDropdown(label: 'Status', value: _status, values: _reportStatuses, onChanged: (v) => setState(() => _status = v)),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('rep-$_status-$_gen'),
            query: _query,
            emptyText: 'No reports',
            itemBuilder: (context, doc) {
              final r = doc.data() ?? const {};
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.report_outlined),
                  title: Text('${humanize(r['reportType'])}: ${r['title'] ?? ''}'),
                  subtitle: Text('${fmtDateTime(r['createdAt'])} · by ${r['reporterId']}'),
                  trailing: StatusPill(r['status']),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    KV('Description', r['description']),
                    KV('Reported user', r['reportedUserId']),
                    KV('Request', r['requestId']),
                    if (r['conversationId'] != null) KV('Conversation', r['conversationId']),
                    KV('Evidence', r['evidence']),
                    KV('Admin notes', r['adminNotes']),
                    KV('Reviewed', fmtDateTime(r['reviewedAt'])),
                    if (r['donationId'] != null) KV('Donation', r['donationId']),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Wrap(spacing: 8, children: [
                        if (r['reportType'] == 'donation_dispute' && r['donationId'] is String
                            && !['resolved', 'dismissed'].contains(r['status']))
                          OutlinedButton.icon(
                            onPressed: () async {
                              final ok = await resolveDonationDispute(context, r['donationId'] as String);
                              if (ok && mounted) setState(() => _gen++);
                            },
                            icon: const Icon(Icons.gavel),
                            label: const Text('Resolve dispute'),
                          ),
                        FilledButton.icon(
                          onPressed: () => _update(doc.id, (r['status'] ?? 'pending').toString()),
                          icon: const Icon(Icons.edit_note),
                          label: const Text('Update status'),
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
    final d = await showDecisionDialog(
      context,
      title: 'Update report',
      choices: {for (final s in _reportStatuses) s: humanize(s)},
      initial: current == 'pending' ? 'investigating' : current,
      noteLabel: 'Admin note (required, shared with the reporter)',
      confirmLabel: 'Save status',
    );
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.updateReport(id, d.choice, d.note),
        success: 'Report marked ${humanize(d.choice).toLowerCase()}');
    if (ok && mounted) setState(() => _gen++);
  }
}
