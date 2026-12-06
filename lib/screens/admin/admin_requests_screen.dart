import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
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
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.requests.title'), actions: [
          FilterDropdown(label: l.t('admin.filter.status'), value: _status, values: kRequestStatuses, onChanged: (v) => setState(() => _status = v)),
          FilterDropdown(label: l.t('admin.filter.bloodGroup'), value: _bloodGroup, values: kBloodGroups, humanizeValues: false, onChanged: (v) => setState(() => _bloodGroup = v)),
          FilterDropdown(label: l.t('admin.filter.urgency'), value: _urgency, values: kUrgencies, onChanged: (v) => setState(() => _urgency = v)),
          SizedBox(
            width: 220,
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l.t('admin.requests.search'), isDense: true, prefixIcon: const Icon(Icons.search)),
            ),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('req-$_status-$_gen'),
            query: _query,
            filter: (r) => requestMatches(r, bloodGroup: _bloodGroup, urgency: _urgency, search: _search.text),
            emptyText: l.t('admin.requests.empty'),
            itemBuilder: (context, doc) {
              final r = doc.data() ?? const {};
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${r['bloodGroup'] ?? '?'}', style: const TextStyle(fontSize: 12))),
                  title: Text('${r['patientName'] ?? '—'} · ${r['hospitalName'] ?? '—'}'),
                  subtitle: Text(l.t('admin.requests.subtitle', {
                        'urgency': adminValueLabel(context, r['urgency']),
                        'done': r['unitsFulfilled'] ?? 0,
                        'needed': r['unitsNeeded'] ?? 1,
                        'date': fmtDateTime(r['createdAt']),
                      }) +
                      (r['isSos'] == true ? ' · SOS' : '')),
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
    final l = context.l10n;
    final act = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.t('admin.requests.dialogTitle', {'group': r['bloodGroup'], 'patient': r['patientName'] ?? '—'})),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              KV(l.t('admin.kv.requestId'), id),
              KV(l.t('admin.kv.requester'), '${r['requesterName'] ?? '—'} (${r['requesterId']})'),
              KV(l.t('admin.kv.patient'), '${r['patientName']} (${r['patientAge'] ?? '?'}, ${adminValueLabel(context, r['patientGender'] ?? '?')})'),
              KV(l.t('admin.kv.hospital'), '${r['hospitalName']} ${r['hospitalAddress'] ?? ''}'),
              KV(l.t('admin.kv.urgency'), adminValueLabel(context, r['urgency'])),
              KV(l.t('admin.kv.units'), l.t('admin.kv.unitsValue', {'done': r['unitsFulfilled'] ?? 0, 'needed': r['unitsNeeded'] ?? 1})),
              KV(l.t('admin.kv.status'), adminValueLabel(context, r['status'])),
              KV(l.t('admin.kv.review'), adminValueLabel(context, r['reviewStatus'] ?? 'not_required')),
              KV(l.t('admin.kv.requiredBy'), fmtDateTime(r['requiredBy'])),
              KV(l.t('admin.kv.created'), fmtDateTime(r['createdAt'])),
              KV(l.t('admin.kv.updated'), fmtDateTime(r['updatedAt'])),
              KV(l.t('admin.kv.notes'), r['notes']),
              if (r['adminNote'] != null) KV(l.t('admin.kv.adminNote'), r['adminNote']),
            ]),
          ),
        ),
        actions: [
          if (open) TextButton(onPressed: () => Navigator.pop(c, 'action'), child: Text(l.t('admin.requests.closeOrCancel'))),
          FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.t('common.done'))),
        ],
      ),
    );
    if (act != 'action' || !mounted) return;
    final d = await showDecisionDialog(context,
        title: l.t('admin.requests.closeOrCancelTitle'),
        choices: {'close': l.t('admin.requests.close'), 'cancel': l.t('admin.requests.cancel')},
        confirmLabel: l.t('admin.decision.apply'));
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.requestAction(id, d.choice, d.note),
        success: l.t(d.choice == 'close' ? 'admin.requests.closed' : 'admin.requests.cancelled'));
    if (ok && mounted) setState(() => _gen++);
  }
}
