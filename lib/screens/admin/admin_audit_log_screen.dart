import 'package:flutter/material.dart';

import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// audit_logs, newest first (admin + system actions, server-written).
class AdminAuditLogPage extends StatefulWidget {
  const AdminAuditLogPage({super.key});

  @override
  State<AdminAuditLogPage> createState() => _AdminAuditLogPageState();
}

class _AdminAuditLogPageState extends State<AdminAuditLogPage> {
  final _svc = AdminService();
  final _filter = TextEditingController();

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  static const _skip = {'action', 'actorId', 'createdAt', 'targetType', 'targetId'};

  @override
  Widget build(BuildContext context) {
    final q = _filter.text.trim().toLowerCase();
    return Column(
      children: [
        AdminPageHeader('Audit log', actions: [
          SizedBox(
            width: 240,
            child: TextField(
              controller: _filter,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Filter loaded entries', isDense: true, prefixIcon: Icon(Icons.filter_list)),
            ),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            query: _svc.col('audit_logs').orderBy('createdAt', descending: true),
            pageSize: 50,
            filter: q.isEmpty ? null : (e) => e.values.any((v) => '$v'.toLowerCase().contains(q)),
            emptyText: 'No audit entries',
            itemBuilder: (context, doc) {
              final e = doc.data() ?? const {};
              final extra = e.entries.where((x) => !_skip.contains(x.key) && x.value != null).toList();
              return Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.history),
                  title: Text(humanize(e['action'])),
                  subtitle: Text('${fmtDateTime(e['createdAt'])} · by ${e['actorId'] ?? 'system'}'
                      '${e['targetType'] != null ? ' · ${e['targetType']} ${e['targetId'] ?? ''}' : ''}'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  children: [
                    for (final x in extra) KV(x.key, x.value is Map || x.value is List ? '${x.value}' : fmtValue(x.value)),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

String fmtValue(Object? v) {
  final d = fmtDateTime(v);
  return d != '—' && v is! String && v is! num ? d : '$v';
}
