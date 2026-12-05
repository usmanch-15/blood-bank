import 'package:flutter/material.dart';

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
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Send this announcement?'),
        content: Text('It will be delivered to ${_audienceLabel(_audience).toLowerCase()} as a notification. This cannot be recalled.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep editing')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send announcement')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    Map<String, dynamic>? out;
    final sent = await runAdminAction(context, () async {
      return out = await _svc.sendBroadcast(title: _title.text.trim(), body: _body.text.trim(), audience: _audience);
    }, success: 'Announcement sent');
    if (!sent || !mounted) return;
    _title.clear();
    _body.clear();
    setState(() => _gen++);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Delivered to ${out?['recipientCount'] ?? 0} users (${out?['mutedCount'] ?? 0} have announcements turned off)')));
  }

  static String _audienceLabel(String a) =>
      a == 'donors' ? 'All donors' : a == 'receivers' ? 'All receivers' : 'All users';

  @override
  Widget build(BuildContext context) {
    final compose = Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('New announcement', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            TextFormField(
              controller: _title,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Title'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
            ),
            TextFormField(
              controller: _body,
              maxLength: 1000,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Message'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a message' : null,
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
              alignment: Alignment.centerRight,
              child: FilledButton.icon(onPressed: _send, icon: const Icon(Icons.send), label: const Text('Send announcement')),
            ),
          ]),
        ),
      ),
    );
    final history = PagedQueryList(
      key: ValueKey('bc-$_gen'),
      query: _svc.col('broadcasts').orderBy('createdAt', descending: true),
      emptyText: 'No announcements sent yet',
      itemBuilder: (context, doc) {
        final b = doc.data() ?? const {};
        return Card(
          child: ListTile(
            title: Text('${b['title'] ?? ''}'),
            subtitle: Text('${b['body'] ?? ''}\n${_audienceLabel('${b['audience']}')} · ${b['recipientCount'] ?? 0} recipients · ${fmtDateTime(b['createdAt'])}'),
            isThreeLine: true,
            trailing: StatusPill(b['status']),
          ),
        );
      },
    );
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 1000) {
        return Column(children: [
          const AdminPageHeader('Broadcasts'),
          Expanded(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 440, child: SingleChildScrollView(padding: const EdgeInsets.all(8), child: compose)),
              Expanded(child: history),
            ]),
          ),
        ]);
      }
      return Column(children: [
        const AdminPageHeader('Broadcasts'),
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
