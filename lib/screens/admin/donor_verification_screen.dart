import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

const _tabs = ['pending', 'more_info_needed', 'approved', 'rejected', 'revoked'];
/// Decision value -> l10n key.
const _decisions = {
  'approve': 'admin.review.approve',
  'reject': 'admin.review.reject',
  'more_info_needed': 'admin.verify.moreInfo',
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
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.verify.title'), actions: [
          FilterDropdown(
            label: l.t('admin.filter.status'),
            value: _tab,
            values: _tabs,
            onChanged: (v) => setState(() => _tab = v ?? 'pending'),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('ver-$_tab-$_gen'),
            query: _svc.col('verification_requests').where('status', isEqualTo: _tab).orderBy('createdAt', descending: true),
            emptyText: l.t('admin.verify.empty'),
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
                      KV(l.t('admin.kv.userId'), v['userId']),
                      KV(l.t('admin.kv.document'), adminValueLabel(context, v['documentType'])),
                      KV(l.t('admin.kv.donorNote'), v['note']),
                      KV(l.t('admin.kv.submitted'), fmtDateTime(v['createdAt'])),
                      if (v['adminNote'] != null) KV(l.t('admin.kv.adminNote'), v['adminNote']),
                      if (v['revokeNote'] != null) KV(l.t('admin.kv.revokeNote'), v['revokeNote']),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [for (final p in paths) _EvidenceThumb(path: p)]),
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Wrap(spacing: 8, children: [
                          if (v['status'] == 'pending')
                            FilledButton.icon(
                              onPressed: () => _review(doc.id),
                              icon: const Icon(Icons.fact_check),
                              label: Text(l.t('admin.verify.reviewEvidence')),
                            ),
                          if (v['status'] == 'approved')
                            OutlinedButton.icon(
                              onPressed: () => _revoke((v['userId'] ?? '').toString()),
                              icon: const Icon(Icons.block),
                              label: Text(l.t('admin.users.revokeVerification')),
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
    final l = context.l10n;
    final choices = {for (final e in _decisions.entries) e.key: l.t(e.value)};
    final d = await showDecisionDialog(context,
        title: l.t('admin.verify.decisionTitle'), choices: choices, noteLabel: l.t('admin.verify.noteLabel'));
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.reviewVerification(id, d.choice, d.note),
        success: l.t('admin.decisionSaved', {'decision': choices[d.choice]}));
    if (ok && mounted) setState(() => _gen++);
  }

  Future<void> _revoke(String uid) async {
    final l = context.l10n;
    final d = await showDecisionDialog(context,
        title: l.t('admin.users.revokeVerification'),
        choices: {'revoke': l.t('admin.users.revoke')},
        confirmLabel: l.t('admin.users.revokeVerification'));
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.revokeVerification(uid, d.note),
        success: l.t('admin.users.revoked'));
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
        final l = context.l10n;
        final file = widget.path.split('/').last;
        final child = snap.hasError
            ? Center(child: Text(l.t('admin.verify.notAvailable'), textAlign: TextAlign.center))
            : url == null
                ? const Center(child: CircularProgressIndicator())
                : _isPdf
                    ? const Center(child: ExcludeSemantics(child: Icon(Icons.picture_as_pdf, size: 48)))
                    : Image.network(url, fit: BoxFit.cover,
                        semanticLabel: l.t('admin.verify.evidenceImage', {'file': file}),
                        errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image)));
        return Tooltip(
          message: l.t('admin.verify.open', {'file': file}),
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
