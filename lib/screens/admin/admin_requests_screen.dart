import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// All blood requests, newest first. Status is filtered server-side; blood
/// group, urgency and text search filter the loaded pages. Open requests can
/// be closed (fulfilled outside the app) or cancelled by an admin.
class AdminRequestsPage extends StatefulWidget {
  const AdminRequestsPage({super.key});

  @override
  State<AdminRequestsPage> createState() => _AdminRequestsPageState();
}

class _AdminRequestsPageState extends State<AdminRequestsPage> {
  final _svc = AdminService();
  final _search = TextEditingController();
  String? _status;
  String? _bloodGroup;
  String? _urgency;
  int _gen = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Query<Map<String, dynamic>> get _query {
    Query<Map<String, dynamic>> q = _svc.col('blood_requests');
    if (_status != null) q = q.where('status', isEqualTo: _status);
    return q.orderBy('createdAt', descending: true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminPageHeader('Blood requests', actions: [
          FilterDropdown(label: 'Status', value: _status, values: kRequestStatuses, onChanged: (v) => setState(() => _status = v)),
          FilterDropdown(label: 'Blood group', value: _bloodGroup, values: kBloodGroups, humanizeValues: false, onChanged: (v) => setState(() => _bloodGroup = v)),
          FilterDropdown(label: 'Urgency', value: _urgency, values: kUrgencies, onChanged: (v) => setState(() => _urgency = v)),
          SizedBox(
            width: 220,
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Patient / hospital', isDense: true, prefixIcon: Icon(Icons.search)),
            ),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('req-$_status-$_gen'),
            query: _query,
            filter: (r) => requestMatches(r, bloodGroup: _bloodGroup, urgency: _urgency, search: _search.text),
            emptyText: 'No requests match these filters',
            itemBuilder: (context, doc) {
              final r = doc.data() ?? const {};
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${r['bloodGroup'] ?? '?'}', style: const TextStyle(fontSize: 12))),
                  title: Text('${r['patientName'] ?? '—'} · ${r['hospitalName'] ?? '—'}'),
                  subtitle: Text('${humanize(r['urgency'])} · ${r['unitsFulfilled'] ?? 0}/${r['unitsNeeded'] ?? 1} units · ${fmtDateTime(r['createdAt'])}'
                      '${r['isSos'] == true ? ' · SOS' : ''}'),
                  trailing: Wrap(spacing: 6, children: [
                    if (r['reviewStatus'] != null && r['reviewStatus'] != 'not_required') StatusPill(r['reviewStatus']),
                    StatusPill(r['status']),
                  ]),
                  onTap: () => _details(doc.id, r),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _details(String id, Map<String, dynamic> r) async {
    final open = const ['pending', 'accepted', 'partially_fulfilled'].contains(r['status']);
    final act = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Request ${r['bloodGroup']} for ${r['patientName'] ?? '—'}'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              KV('Request ID', id),
              KV('Requester', '${r['requesterName'] ?? '—'} (${r['requesterId']})'),
              KV('Patient', '${r['patientName']} (${r['patientAge'] ?? '?'}, ${r['patientGender'] ?? '?'})'),
              KV('Hospital', '${r['hospitalName']} ${r['hospitalAddress'] ?? ''}'),
              KV('Urgency', humanize(r['urgency'])),
              KV('Units', '${r['unitsFulfilled'] ?? 0} of ${r['unitsNeeded'] ?? 1} fulfilled'),
              KV('Status', humanize(r['status'])),
              KV('Review', humanize(r['reviewStatus'] ?? 'not_required')),
              KV('Required by', fmtDateTime(r['requiredBy'])),
              KV('Created', fmtDateTime(r['createdAt'])),
              KV('Updated', fmtDateTime(r['updatedAt'])),
              KV('Notes', r['notes']),
              if (r['adminNote'] != null) KV('Admin note', r['adminNote']),
            ]),
          ),
        ),
        actions: [
          if (open) TextButton(onPressed: () => Navigator.pop(c, 'action'), child: const Text('Close or cancel…')),
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
        ],
      ),
    );
    if (act != 'action' || !mounted) return;
    final d = await showDecisionDialog(context,
        title: 'Close or cancel this request',
        choices: const {'close': 'Close (fulfilled elsewhere)', 'cancel': 'Cancel request'},
        confirmLabel: 'Apply');
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.requestAction(id, d.choice, d.note),
        success: d.choice == 'close' ? 'Request closed' : 'Request cancelled');
    if (ok && mounted) setState(() => _gen++);
  }
}
