import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

const _tabs = ['pending', 'more_info_needed', 'approved', 'rejected', 'revoked'];
const _decisions = {
  'approve': 'Approve',
  'reject': 'Reject',
  'more_info_needed': 'Ask for more information',
};

/// Donor verification review: evidence uploaded to Storage
/// `verification/{uid}/…` (admin-readable) → approve / reject / more info.
/// Revoking is done from the user's details (Users page) or here.
class AdminVerificationPage extends StatefulWidget {
  const AdminVerificationPage({super.key});

  @override
  State<AdminVerificationPage> createState() => _AdminVerificationPageState();
}

class _AdminVerificationPageState extends State<AdminVerificationPage> {
  final _svc = AdminService();
  String _tab = 'pending';
  int _gen = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminPageHeader('Donor verification', actions: [
          FilterDropdown(
            label: 'Status',
            value: _tab,
            values: _tabs,
            onChanged: (v) => setState(() => _tab = v ?? 'pending'),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('ver-$_tab-$_gen'),
            query: _svc.col('verification_requests').where('status', isEqualTo: _tab).orderBy('createdAt', descending: true),
            emptyText: 'No verification requests',
            itemBuilder: (context, doc) {
              final v = doc.data() ?? const {};
              final paths = ((v['filePaths'] as List?) ?? const []).map((e) => e.toString()).toList();
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text('${v['userName'] ?? '—'} · ${v['bloodGroup'] ?? '?'}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        ),
                        StatusPill(v['status']),
                      ]),
                      KV('User ID', v['userId']),
                      KV('Document', humanize(v['documentType'])),
                      KV('Donor note', v['note']),
                      KV('Submitted', fmtDateTime(v['createdAt'])),
                      if (v['adminNote'] != null) KV('Admin note', v['adminNote']),
                      if (v['revokeNote'] != null) KV('Revoke note', v['revokeNote']),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [for (final p in paths) _EvidenceThumb(path: p)]),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(spacing: 8, children: [
                          if (v['status'] == 'pending')
                            FilledButton.icon(
                              onPressed: () => _review(doc.id),
                              icon: const Icon(Icons.fact_check),
                              label: const Text('Review evidence'),
                            ),
                          if (v['status'] == 'approved')
                            OutlinedButton.icon(
                              onPressed: () => _revoke((v['userId'] ?? '').toString()),
                              icon: const Icon(Icons.block),
                              label: const Text('Revoke verification'),
                            ),
                        ]),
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
    final d = await showDecisionDialog(context,
        title: 'Verification decision', choices: _decisions, noteLabel: 'Note to the donor (required)');
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.reviewVerification(id, d.choice, d.note),
        success: 'Decision saved: ${_decisions[d.choice]}');
    if (ok && mounted) setState(() => _gen++);
  }

  Future<void> _revoke(String uid) async {
    final d = await showDecisionDialog(context,
        title: 'Revoke verification', choices: const {'revoke': 'Revoke'}, confirmLabel: 'Revoke verification');
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.revokeVerification(uid, d.note), success: 'Verification revoked');
    if (ok && mounted) setState(() => _gen++);
  }
}

class _EvidenceThumb extends StatefulWidget {
  const _EvidenceThumb({required this.path});
  final String path;

  @override
  State<_EvidenceThumb> createState() => _EvidenceThumbState();
}

class _EvidenceThumbState extends State<_EvidenceThumb> {
  late final Future<String> _url = FirebaseStorage.instance.ref(widget.path).getDownloadURL();
  bool get _isPdf => widget.path.toLowerCase().endsWith('.pdf');

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _url,
      builder: (context, snap) {
        final url = snap.data;
        final child = snap.hasError
            ? const Center(child: Text('Not available', textAlign: TextAlign.center))
            : url == null
                ? const Center(child: CircularProgressIndicator())
                : _isPdf
                    ? const Center(child: Icon(Icons.picture_as_pdf, size: 48))
                    : Image.network(url, fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image)));
        return Tooltip(
          message: 'Open ${widget.path.split('/').last}',
          child: InkWell(
            onTap: url == null ? null : () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: Container(
              width: 140,
              height: 100,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(8)),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
