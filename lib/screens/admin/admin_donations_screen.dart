import 'package:flutter/material.dart';

import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Confirmed donations (server-written) with dispute information. Disputes
/// are handled as misuse reports linked by requestId (see Reports).
class AdminDonationsPage extends StatefulWidget {
  const AdminDonationsPage({super.key});

  @override
  State<AdminDonationsPage> createState() => _AdminDonationsPageState();
}

class _AdminDonationsPageState extends State<AdminDonationsPage> {
  final _svc = AdminService();
  bool _disputedOnly = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminPageHeader('Donations', actions: [
          FilterChip(
            label: const Text('Disputed only'),
            selected: _disputedOnly,
            onSelected: (v) => setState(() => _disputedOnly = v),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('don-$_disputedOnly'),
            query: _disputedOnly
                ? _svc.col('donations').where('status', isEqualTo: 'disputed')
                : _svc.col('donations').orderBy('donationDate', descending: true),
            emptyText: _disputedOnly ? 'No disputed donations' : 'No donations yet',
            itemBuilder: (context, doc) {
              final d = doc.data() ?? const {};
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${d['bloodGroup'] ?? '?'}', style: const TextStyle(fontSize: 12))),
                  title: Text('${d['hospitalName'] ?? '—'} · ${fmtDate(d['donationDate'])}'),
                  subtitle: Text('Donor ${d['donorId']} → requester ${d['requesterId']} · ${d['pointsEarned'] ?? 0} pts'),
                  trailing: StatusPill(d['status'] ?? 'completed'),
                  onTap: () => _details(doc.id, d),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _details(String id, Map<String, dynamic> d) async {
    final reports = await _svc
        .col('misuse_reports')
        .where('requestId', isEqualTo: d['requestId'] ?? '-')
        .limit(10)
        .get()
        .then((s) => s.docs.map((e) => e.data()).toList(), onError: (_) => <Map<String, dynamic>>[]);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Donation'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              KV('Donation ID', id),
              KV('Request ID', d['requestId']),
              KV('Donor ID', d['donorId']),
              KV('Requester ID', d['requesterId']),
              KV('Blood group', d['bloodGroup']),
              KV('Hospital', d['hospitalName']),
              KV('Date', fmtDateTime(d['donationDate'])),
              KV('Points', d['pointsEarned']),
              KV('Status', humanize(d['status'] ?? 'completed')),
              if (d['disputeReason'] != null) KV('Dispute reason', d['disputeReason']),
              if (d['disputedAt'] != null) KV('Disputed at', fmtDateTime(d['disputedAt'])),
              const Divider(),
              Text('Related reports (${reports.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
              for (final r in reports)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${humanize(r['reportType'])}: ${r['title'] ?? ''}'),
                  subtitle: Text('${r['description'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: StatusPill(r['status']),
                ),
            ]),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))],
      ),
    );
  }
}
