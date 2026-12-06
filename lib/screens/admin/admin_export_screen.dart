import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

const _collections = [
  'users',
  'blood_requests',
  'donations',
  'misuse_reports',
  'verification_requests',
  'awareness_banners',
  'broadcasts',
  'audit_logs',
];

/// Paginated export (500 rows per page, private fields stripped by the
/// server). Rows are copied to the clipboard as JSON or CSV.
class AdminExportPage extends StatefulWidget {
  const AdminExportPage({super.key});

  @override
  State<AdminExportPage> createState() => _AdminExportPageState();
}

class _AdminExportPageState extends State<AdminExportPage> {
  final _svc = AdminService();
  String _collection = 'users';
  final List<Map<String, dynamic>> _rows = [];
  String? _cursor;
  bool _started = false;
  bool _loading = false;
  String? _error;

  void _reset(String c) => setState(() {
        _collection = c;
        _rows.clear();
        _cursor = null;
        _started = false;
        _error = null;
      });

  Future<void> _next() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await _svc.exportPage(_collection, cursor: _cursor);
      setState(() {
        _rows.addAll(page.rows);
        _cursor = page.nextCursor;
        _started = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = context.l10n.m(e.toString()));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _copy(String format) async {
    final text = format == 'csv' ? toCsv(_rows) : toPrettyJson(_rows);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t('admin.export.copied',
            {'rows': _rows.length, 'format': format.toUpperCase(), 'chars': text.length}))));
  }

  @override
  Widget build(BuildContext context) {
    final more = !_started || _cursor != null;
    final l = context.l10n;
    return ListView(
      children: [
        AdminPageHeader(l.t('admin.section.export'), subtitle: l.t('admin.export.subtitle')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 240,
              child: DropdownButtonFormField<String>(
                initialValue: _collection,
                decoration: InputDecoration(labelText: l.t('admin.export.collection'), isDense: true),
                items: [for (final c in _collections) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: _loading ? null : (v) => _reset(v ?? 'users'),
              ),
            ),
            FilledButton.icon(
              onPressed: _loading || !more ? null : _next,
              icon: _loading
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.download),
              label: Text(l.t(!_started ? 'admin.export.loadFirst' : more ? 'admin.export.loadNext' : 'admin.export.allLoaded')),
            ),
            OutlinedButton.icon(
              onPressed: _rows.isEmpty ? null : () => _copy('json'),
              icon: const Icon(Icons.data_object),
              label: Text(l.t('admin.export.copyJson')),
            ),
            OutlinedButton.icon(
              onPressed: _rows.isEmpty ? null : () => _copy('csv'),
              icon: const Icon(Icons.table_chart_outlined),
              label: Text(l.t('admin.export.copyCsv')),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            _error ??
                (_started
                    ? l.t('admin.export.loaded', {'rows': _rows.length, 'collection': _collection}) +
                        (more ? l.t('admin.export.more') : '')
                    : l.t('admin.export.nothing')),
            style: TextStyle(color: _error != null ? Theme.of(context).colorScheme.error : null),
          ),
        ),
        if (_rows.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(
                  toPrettyJson(_rows.take(3).toList()),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
              ),
            ),
          ),
        if (_rows.length > 3)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(l.t('admin.export.preview')),
          ),
      ],
    );
  }
}
