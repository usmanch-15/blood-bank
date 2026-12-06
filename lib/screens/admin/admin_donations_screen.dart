import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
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
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.section.donations'), actions: [
          FilterChip(
            label: Text(l.t('admin.donations.disputedOnly')),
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
            emptyText: l.t(_disputedOnly ? 'admin.donations.emptyDisputed' : 'admin.donations.empty'),
            itemBuilder: (context, doc) {
              final d = doc.data() ?? const {};
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${d['bloodGroup'] ?? '?'}', style: const TextStyle(fontSize: 12))),
                  title: Text('${d['hospitalName'] ?? '—'} · ${fmtDate(d['donationDate'])}'),
                  subtitle: Text(l.t('admin.donations.subtitle', {'donor': d['donorId'], 'requester': d['requesterId'], 'points': d['pointsEarned'] ?? 0})),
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
    final l = context.l10n;
    final bold = const TextStyle(fontWeight: FontWeight.bold);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.t('admin.donations.dialogTitle')),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              KV(l.t('admin.kv.donationId'), id),
              KV(l.t('admin.kv.certCode'), 'BLOODBANK-CERT:$id'),
              KV(l.t('admin.kv.requestId'), d['requestId']),
              KV(l.t('admin.kv.donor'), '${d['donorName'] ?? ''} (${d['donorId']})'),
              KV(l.t('admin.kv.requesterId'), d['requesterId']),
              KV(l.t('admin.kv.bloodGroup'), d['bloodGroup']),
              KV(l.t('admin.kv.hospital'), d['hospitalName']),
              KV(l.t('admin.kv.date'), fmtDateTime(d['donationDate'])),
              KV(l.t('admin.kv.points'), d['pointsReversed'] == true
                  ? l.t('admin.donations.reversed', {'points': d['pointsEarned'] ?? 0})
                  : '${d['pointsEarned'] ?? 0}'),
              KV(l.t('admin.kv.status'), adminValueLabel(context, d['status'] ?? 'completed')),
              if (d['acknowledgedAt'] != null) KV(l.t('admin.kv.acknowledged'), fmtDateTime(d['acknowledgedAt'])),
              if (d['disputedAt'] != null) ...[
                const Divider(),
                Text(l.t('admin.donations.dispute'), style: bold),
                KV(l.t('admin.kv.raisedBy'), '${adminValueLabel(context, d['disputedByRole'])} (${d['disputedBy'] ?? '—'})'),
                KV(l.t('admin.kv.reason'), adminValueLabel(context, d['disputeReason'])),
                KV(l.t('admin.kv.details'), d['disputeDetails']),
                KV(l.t('admin.kv.disputedAt'), fmtDateTime(d['disputedAt'])),
                KV(l.t('admin.kv.report'), reportId),
                if (d['disputeResolvedAt'] != null) ...[
                  KV(l.t('admin.kv.outcome'), adminValueLabel(context, d['disputeOutcome'])),
                  KV(l.t('admin.kv.resolvedAt'), fmtDateTime(d['disputeResolvedAt'])),
                  KV(l.t('admin.kv.adminNote'), d['disputeResolutionNote']),
                ],
              ],
              const Divider(),
              Text(l.t('admin.donations.certCheck'), style: bold),
              if (cert == null) Text(l.t('admin.donations.certFailed')) else CertificateVerificationCard(result: cert),
              const Divider(),
              Text(l.t('admin.donations.related', {'count': related.length}), style: bold),
              for (final e in related.entries)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: ExcludeSemantics(child: Icon(e.key == reportId ? Icons.link : Icons.report_outlined)),
                  title: Text('${adminValueLabel(context, e.value['reportType'])}: ${e.value['title'] ?? ''}'),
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
              child: Text(l.t('admin.reports.resolveDispute')),
            ),
          FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.t('common.done'))),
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
  final l = context.l10n;
  final d = await showDecisionDialog(
    context,
    title: l.t('admin.donations.resolveTitle'),
    choices: {
      'completed': l.t('admin.donations.keep'),
      'cancelled': l.t('admin.donations.cancel'),
    },
    noteLabel: l.t('admin.donations.resolveNote'),
    confirmLabel: l.t('admin.decision.save'),
  );
  if (d == null || !context.mounted) return false;
  return runAdminAction(
    context,
    () => (svc ?? RewardsService()).resolveDispute(donationId, d.choice, d.note),
    success: l.t(d.choice == 'cancelled' ? 'admin.donations.cancelled' : 'admin.donations.kept'),
  );
}
