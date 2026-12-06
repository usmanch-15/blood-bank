import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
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
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.section.audit'), actions: [
          SizedBox(
            width: 240,
            child: TextField(
              controller: _filter,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: l.t('admin.audit.filter'), isDense: true, prefixIcon: const Icon(Icons.filter_list)),
            ),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            query: _svc.col('audit_logs').orderBy('createdAt', descending: true),
            pageSize: 50,
            filter: q.isEmpty ? null : (e) => e.values.any((v) => '$v'.toLowerCase().contains(q)),
            emptyText: l.t('admin.audit.empty'),
            itemBuilder: (context, doc) {
              final e = doc.data() ?? const {};
              final extra = e.entries.where((x) => !_skip.contains(x.key) && x.value != null).toList();
              return Card(
                child: ExpansionTile(
                  leading: const ExcludeSemantics(child: Icon(Icons.history)),
                  title: Text(humanize(e['action'])),
                  subtitle: Text(l.t('admin.audit.subtitle', {'date': fmtDateTime(e['createdAt']), 'actor': e['actorId'] ?? l.t('admin.audit.system')}) +
                      (e['targetType'] != null ? ' · ${e['targetType']} ${e['targetId'] ?? ''}' : '')),
                  childrenPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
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
