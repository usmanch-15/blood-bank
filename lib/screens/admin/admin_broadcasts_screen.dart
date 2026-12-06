import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Compose announcements (type admin_broadcast; users who turned off
/// announcements are skipped) and review sent broadcasts.
class AdminBroadcastsPage extends StatefulWidget {
  const AdminBroadcastsPage({super.key});

  @override
  State<AdminBroadcastsPage> createState() => _AdminBroadcastsPageState();
}

class _AdminBroadcastsPageState extends State<AdminBroadcastsPage> {
  final _svc = AdminService();
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _body = TextEditingController();
  String _audience = 'all';
  int _gen = 0;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.t('admin.broadcast.confirmTitle')),
        content: Text(l.t('admin.broadcast.confirmBody', {'audience': l.t('admin.broadcast.to.${_audienceKey(_audience)}')})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.t('admin.broadcast.keepEditing'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.t('admin.broadcast.send'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Map<String, dynamic>? out;
    final sent = await runAdminAction(context, () async {
      return out = await _svc.sendBroadcast(title: _title.text.trim(), body: _body.text.trim(), audience: _audience);
    }, success: l.t('admin.broadcast.sent'));
    if (!sent || !mounted) return;
    _title.clear();
    _body.clear();
    setState(() => _gen++);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(l.t('admin.broadcast.delivered',
            {'count': out?['recipientCount'] ?? 0, 'muted': out?['mutedCount'] ?? 0}))));
  }

  static String _audienceKey(String a) => a == 'donors' || a == 'receivers' ? a : 'all';

  String _audienceLabel(String a) => context.l10n.t('admin.broadcast.audience.${_audienceKey(a)}');

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final compose = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(l.t('admin.broadcast.new'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              maxLength: 100,
              decoration: InputDecoration(labelText: l.t('admin.broadcast.title')),
              validator: (v) => (v ?? '').trim().isEmpty ? l.t('admin.rewards.enterTitle') : null,
            ),
            TextFormField(
              controller: _body,
              maxLength: 1000,
              maxLines: 4,
              decoration: InputDecoration(labelText: l.t('admin.broadcast.message')),
              validator: (v) => (v ?? '').trim().isEmpty ? l.t('admin.broadcast.enterMessage') : null,
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: [
                for (final a in const ['all', 'donors', 'receivers'])
                  ButtonSegment(value: a, label: Text(_audienceLabel(a))),
              ],
              selected: {_audience},
              onSelectionChanged: (s) => setState(() => _audience = s.first),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(
                  onPressed: _send,
                  icon: const Icon(Icons.send),
                  label: Text(l.t('admin.broadcast.send'))),
            ),
          ]),
        ),
      ),
    );
    final history = PagedQueryList(
      key: ValueKey('bc-$_gen'),
      query: _svc.col('broadcasts').orderBy('createdAt', descending: true),
      emptyText: l.t('admin.broadcast.empty'),
      itemBuilder: (context, doc) {
        final b = doc.data() ?? const {};
        return Card(
          child: ListTile(
            title: Text('${b['title'] ?? ''}'),
            subtitle: Text('${b['body'] ?? ''}\n${l.t('admin.broadcast.historyLine', {
                  'audience': _audienceLabel('${b['audience']}'),
                  'count': b['recipientCount'] ?? 0,
                  'date': fmtDateTime(b['createdAt']),
                })}'),
            isThreeLine: true,
            trailing: StatusPill(b['status']),
          ),
        );
      },
    );
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 1000) {
        return Column(children: [
          AdminPageHeader(l.t('admin.section.broadcasts')),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 440, child: SingleChildScrollView(padding: const EdgeInsets.all(8), child: compose)),
              Expanded(child: history),
            ]),
          ),
        ]);
      }
      return Column(children: [
        AdminPageHeader(l.t('admin.section.broadcasts')),
        Expanded(
          child: NestedScrollView(
            headerSliverBuilder: (_, _) => [SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(8), child: compose))],
            body: history,
          ),
        ),
      ]);
    });
  }
}
