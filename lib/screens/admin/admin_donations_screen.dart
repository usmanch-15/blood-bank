import 'package:flutter/material.dart';

import '../../services/admin_service.dart';
import '../../services/rewards_service.dart';
import '../donor/certificate_verify_screen.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Donations (server-written) with dispute information, the linked
/// `donation_dispute` report, a certificate check and dispute resolution.
class AdminDonationsPage extends StatefulWidget {
  const AdminDonationsPage({super.key});

  @override
  State<AdminDonationsPage> createState() => _AdminDonationsPageState();
}

class _AdminDonationsPageState extends State<AdminDonationsPage> {
  final _svc = AdminService();
  final _rewards = RewardsService();
  bool _disputedOnly = false;
  int _gen = 0;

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
            key: ValueKey('don-$_disputedOnly-$_gen'),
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
    final reportId = d['disputeReportId'] as String?;
    final related = await _svc
        .col('misuse_reports')
        .where('requestId', isEqualTo: d['requestId'] ?? '-')
        .limit(10)
        .get()
        .then((s) => {for (final e in s.docs) e.id: e.data()}, onError: (_) => <String, Map<String, dynamic>>{});
    if (reportId != null && !related.containsKey(reportId)) {
      final r = await _svc.col('misuse_reports').doc(reportId).get().then((s) => s.data(), onError: (_) => null);
      if (r != null) related[reportId] = r;
    }
    final cert = await _rewards.verifyCertificate(id).then<CertificateVerification?>((v) => v, onError: (_) => null);
    if (!mounted) return;
    final disputed = d['status'] == 'disputed';
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Donation'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              KV('Donation ID', id),
              KV('Certificate code', 'BLOODBANK-CERT:$id'),
              KV('Request ID', d['requestId']),
              KV('Donor', '${d['donorName'] ?? ''} (${d['donorId']})'),
              KV('Requester ID', d['requesterId']),
              KV('Blood group', d['bloodGroup']),
              KV('Hospital', d['hospitalName']),
              KV('Date', fmtDateTime(d['donationDate'])),
              KV('Points', '${d['pointsEarned'] ?? 0}${d['pointsReversed'] == true ? ' (reversed)' : ''}'),
              KV('Status', humanize(d['status'] ?? 'completed')),
              if (d['acknowledgedAt'] != null) KV('Acknowledged', fmtDateTime(d['acknowledgedAt'])),
              if (d['disputedAt'] != null) ...[
                const Divider(),
                const Text('Dispute', style: TextStyle(fontWeight: FontWeight.bold)),
                KV('Raised by', '${humanize(d['disputedByRole'])} (${d['disputedBy'] ?? '—'})'),
                KV('Reason', humanize(d['disputeReason'])),
                KV('Details', d['disputeDetails']),
                KV('Disputed at', fmtDateTime(d['disputedAt'])),
                KV('Report', reportId),
                if (d['disputeResolvedAt'] != null) ...[
                  KV('Outcome', humanize(d['disputeOutcome'])),
                  KV('Resolved at', fmtDateTime(d['disputeResolvedAt'])),
                  KV('Admin note', d['disputeResolutionNote']),
                ],
              ],
              const Divider(),
              const Text('Certificate check', style: TextStyle(fontWeight: FontWeight.bold)),
              if (cert == null) const Text('Could not verify right now.') else CertificateVerificationCard(result: cert),
              const Divider(),
              Text('Related reports (${related.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
              for (final e in related.entries)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(e.key == reportId ? Icons.link : Icons.report_outlined),
                  title: Text('${humanize(e.value['reportType'])}: ${e.value['title'] ?? ''}'),
                  subtitle: Text('${e.key} · ${e.value['description'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: StatusPill(e.value['status']),
                ),
            ]),
          ),
        ),
        actions: [
          if (disputed)
            OutlinedButton(
              onPressed: () {
                Navigator.pop(c);
                _resolve(id);
              },
              child: const Text('Resolve dispute'),
            ),
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Done')),
        ],
      ),
    );
  }

  Future<void> _resolve(String id) async {
    final ok = await resolveDonationDispute(context, id, _rewards);
    if (ok && mounted) setState(() => _gen++);
  }
}

/// Admin decision on a disputed donation (adminResolveDispute). Shared with
/// the Reports page for `donation_dispute` reports.
Future<bool> resolveDonationDispute(BuildContext context, String donationId, [RewardsService? svc]) async {
  final d = await showDecisionDialog(
    context,
    title: 'Resolve donation dispute',
    choices: const {
      'completed': 'Keep as completed',
      'cancelled': 'Cancel donation (removes 50 points)',
    },
    noteLabel: 'Admin note (required, shared with donor and requester)',
    confirmLabel: 'Save decision',
  );
  if (d == null || !context.mounted) return false;
  return runAdminAction(
    context,
    () => (svc ?? RewardsService()).resolveDispute(donationId, d.choice, d.note),
    success: d.choice == 'cancelled' ? 'Donation cancelled and points reversed' : 'Donation kept as completed',
  );
}
