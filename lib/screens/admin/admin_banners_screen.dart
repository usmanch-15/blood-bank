import 'package:flutter/material.dart';

import '../../models/model_utils.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Awareness banners (English + Urdu) shown on the donor home screen.
class AdminBannersPage extends StatefulWidget {
  const AdminBannersPage({super.key});

  @override
  State<AdminBannersPage> createState() => _AdminBannersPageState();
}

class _AdminBannersPageState extends State<AdminBannersPage> {
  final _svc = AdminService();
  int _gen = 0;

  Future<void> _edit({String? id, Map<String, dynamic>? b}) async {
    final payload = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _BannerDialog(initial: b),
    );
    if (payload == null || !mounted) return;
    final ok = await runAdminAction(
      context,
      () => _svc.manageBanner(id == null ? 'create' : 'update', bannerId: id, banner: payload),
      success: id == null ? 'Banner created' : 'Banner updated',
    );
    if (ok && mounted) setState(() => _gen++);
  }

  Future<void> _delete(String id, String title) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete banner "$title"?'),
        content: const Text('Donors will stop seeing it immediately. View and click counts are lost.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep banner')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete banner')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await runAdminAction(context, () => _svc.manageBanner('delete', bannerId: id), success: 'Banner deleted');
    if (done && mounted) setState(() => _gen++);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AdminPageHeader('Awareness banners', subtitle: 'Highest priority shows first', actions: [
          FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.add), label: const Text('New banner')),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('ban-$_gen'),
            query: _svc.col('awareness_banners').orderBy('priority', descending: true),
            emptyText: 'No banners yet. Create one to show it on the donor home screen.',
            itemBuilder: (context, doc) {
              final b = doc.data() ?? const {};
              final live = isBannerLive(b, DateTime.now());
              return Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${b['priority'] ?? 0}')),
                  title: Text('${b['titleEn'] ?? ''}${(b['titleUr'] ?? '').toString().isNotEmpty ? '  ·  ${b['titleUr']}' : ''}'),
                  subtitle: Text('${fmtDate(b['startAt'])} → ${b['endAt'] == null ? 'no end' : fmtDate(b['endAt'])}'
                      ' · ${b['viewCount'] ?? 0} views · ${b['clickCount'] ?? 0} clicks'),
                  trailing: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    StatusPill(live ? 'active' : (b['active'] == true ? 'scheduled' : 'inactive')),
                    IconButton(tooltip: 'Edit banner', icon: const Icon(Icons.edit), onPressed: () => _edit(id: doc.id, b: b)),
                    IconButton(tooltip: 'Delete banner', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(doc.id, '${b['titleEn']}')),
                  ]),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BannerDialog extends StatefulWidget {
  const _BannerDialog({this.initial});
  final Map<String, dynamic>? initial;

  @override
  State<_BannerDialog> createState() => _BannerDialogState();
}

class _BannerDialogState extends State<_BannerDialog> {
  final _form = GlobalKey<FormState>();
  late final Map<String, dynamic> _b = widget.initial ?? const {};
  late final _titleEn = TextEditingController(text: '${_b['titleEn'] ?? ''}');
  late final _titleUr = TextEditingController(text: '${_b['titleUr'] ?? ''}');
  late final _bodyEn = TextEditingController(text: '${_b['bodyEn'] ?? ''}');
  late final _bodyUr = TextEditingController(text: '${_b['bodyUr'] ?? ''}');
  late final _image = TextEditingController(text: '${_b['imageUrl'] ?? ''}');
  late double _priority = parseInt(_b['priority'], 50).toDouble();
  late DateTime _start = parseDate(_b['startAt']) ?? DateTime.now();
  late DateTime? _end = parseDate(_b['endAt']);
  late bool _active = _b['active'] as bool? ?? true;

  @override
  void dispose() {
    for (final c in [_titleEn, _titleUr, _bodyEn, _bodyUr, _image]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial) => showDatePicker(
        context: context,
        firstDate: DateTime.now().subtract(const Duration(days: 365)),
        lastDate: DateTime.now().add(const Duration(days: 730)),
        initialDate: initial,
      );

  @override
  Widget build(BuildContext context) {
    const rtl = TextDirection.rtl;
    return AlertDialog(
      title: Text(widget.initial == null ? 'New awareness banner' : 'Edit banner'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _titleEn,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Title (English)'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter an English title' : null,
              ),
              TextFormField(
                controller: _titleUr,
                maxLength: 120,
                textDirection: rtl,
                decoration: const InputDecoration(labelText: 'Title (Urdu, optional)'),
              ),
              TextFormField(
                controller: _bodyEn,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Text (English)'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter the English text' : null,
              ),
              TextFormField(
                controller: _bodyUr,
                maxLength: 500,
                maxLines: 3,
                textDirection: rtl,
                decoration: const InputDecoration(labelText: 'Text (Urdu, optional)'),
              ),
              TextFormField(
                controller: _image,
                decoration: const InputDecoration(labelText: 'Image URL (optional)', hintText: 'https://…'),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return null;
                  return RegExp(r'^https://\S+$').hasMatch(s) ? null : 'Use an https:// link';
                },
              ),
              const SizedBox(height: 12),
              Row(children: [
                const SizedBox(width: 90, child: Text('Priority')),
                Expanded(
                  child: Slider(
                    value: _priority,
                    min: 0,
                    max: 100,
                    divisions: 100,
                    label: '${_priority.round()}',
                    onChanged: (v) => setState(() => _priority = v),
                  ),
                ),
                SizedBox(width: 36, child: Text('${_priority.round()}')),
              ]),
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.event),
                  label: Text('Starts ${fmtDate(_start)}'),
                  onPressed: () async {
                    final d = await _pick(_start);
                    if (d != null) setState(() => _start = d);
                  },
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_busy),
                  label: Text(_end == null ? 'No end date' : 'Ends ${fmtDate(_end)}'),
                  onPressed: () async {
                    final d = await _pick(_end ?? _start.add(const Duration(days: 7)));
                    if (d != null) setState(() => _end = d);
                  },
                ),
                if (_end != null)
                  TextButton(onPressed: () => setState(() => _end = null), child: const Text('Remove end date')),
              ]),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            if (_end != null && !_end!.isAfter(_start)) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('End date must be after the start date')));
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'titleEn': _titleEn.text.trim(),
              'titleUr': _titleUr.text.trim(),
              'bodyEn': _bodyEn.text.trim(),
              'bodyUr': _bodyUr.text.trim(),
              'imageUrl': _image.text.trim().isEmpty ? null : _image.text.trim(),
              'priority': _priority.round(),
              'startAt': _start.toUtc().toIso8601String(),
              'endAt': _end?.toUtc().toIso8601String(),
              'active': _active,
            });
          },
          child: Text(widget.initial == null ? 'Create banner' : 'Save banner'),
        ),
      ],
    );
  }
}
