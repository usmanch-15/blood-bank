import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/strings_en.dart';
import '../admin_logic.dart';

/// Localised label for a known Firestore value (status, urgency, report
/// type, role...) via `admin.value.<raw>`; unknown values are humanised.
String adminValueLabel(BuildContext context, Object? raw) {
  final key = 'admin.value.${raw ?? ''}';
  return enStrings.containsKey(key) ? context.l10n.t(key) : humanize(raw);
}

/// Page header used by every admin section.
class AdminPageHeader extends StatelessWidget {
  const AdminPageHeader(this.title, {super.key, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              if (subtitle != null)
                Text(subtitle!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, required this.icon, this.color = AppColors.primaryRed});
  final String label;
  final Object? value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${value ?? '—'}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                    Text(label,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontal bar chart drawn with plain widgets (no chart package).
class AdminBarChart extends StatelessWidget {
  const AdminBarChart({super.key, required this.title, required this.data, this.order, this.color = AppColors.primaryRed, this.humanizeLabels = true});
  final String title;
  final Map<String, dynamic>? data;
  final List<String>? order;
  final Color color;
  final bool humanizeLabels;

  @override
  Widget build(BuildContext context) {
    final rows = bars(data, order: order);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (rows.isEmpty) Text(context.l10n.t('admin.noData')),
            for (final r in rows)
              Semantics(
                label: '${humanizeLabels ? adminValueLabel(context, r.label) : r.label}: ${r.value}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 130,
                        child: Text(humanizeLabels ? adminValueLabel(context, r.label) : r.label,
                            overflow: TextOverflow.ellipsis),
                      ),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (_, c) => Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Container(
                              height: 16,
                              width: (c.maxWidth * r.fraction).clamp(2, c.maxWidth).toDouble(),
                              decoration: BoxDecoration(
                                color: r.value == 0 ? Colors.grey.shade300 : color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        child: Text('${r.value}', textAlign: TextAlign.end),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Paginated list over a Firestore query with "Load more".
/// Give it a key that changes with the query's filters to restart paging.
class PagedQueryList extends StatefulWidget {
  const PagedQueryList({
    super.key,
    required this.query,
    required this.itemBuilder,
    this.pageSize = 25,
    this.filter,
    this.emptyText,
  });

  final Query<Map<String, dynamic>> query;
  final Widget Function(BuildContext, DocumentSnapshot<Map<String, dynamic>>) itemBuilder;
  final int pageSize;
  final bool Function(Map<String, dynamic>)? filter;
  /// Defaults to a localised "Nothing here yet".
  final String? emptyText;

  @override
  State<PagedQueryList> createState() => PagedQueryListState();
}

class PagedQueryListState extends State<PagedQueryList> {
  final List<DocumentSnapshot<Map<String, dynamic>>> _docs = [];
  bool _loading = false;
  bool _done = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> reload() async {
    setState(() {
      _docs.clear();
      _done = false;
      _error = null;
    });
    await _load();
  }

  Future<void> _load() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      var q = widget.query.limit(widget.pageSize);
      if (_docs.isNotEmpty) q = q.startAfterDocument(_docs.last);
      final snap = await q.get();
      if (!mounted) return;
      setState(() {
        _docs.addAll(snap.docs);
        _done = snap.docs.length < widget.pageSize;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.filter;
    final visible = f == null ? _docs : _docs.where((d) => f(d.data() ?? const {})).toList();
    if (_error != null && _docs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(context.l10n.t('admin.list.loadFailed'), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: reload, icon: const Icon(Icons.refresh), label: Text(context.l10n.t('common.tryAgain'))),
          ]),
        ),
      );
    }
    if (!_loading && visible.isEmpty && _done) {
      return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(widget.emptyText ?? context.l10n.t('admin.list.empty'), textAlign: TextAlign.center)));
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
        itemCount: visible.length + 1,
        itemBuilder: (context, i) {
          if (i < visible.length) return widget.itemBuilder(context, visible[i]);
          if (_loading) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (_done) return const SizedBox(height: 16);
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Center(
              child: OutlinedButton(onPressed: _load, child: Text(context.l10n.t('admin.list.loadMore'))),
            ),
          );
        },
      ),
    );
  }
}

/// Asks for a decision (one of [choices]) plus a note. Returns null if cancelled.
Future<({String choice, String note})?> showDecisionDialog(
  BuildContext context, {
  required String title,
  required Map<String, String> choices,
  String? initial,
  bool noteRequired = true,
  String? noteLabel,
  String? confirmLabel,
}) {
  final l = context.l10n;
  return showDialog<({String choice, String note})>(
    context: context,
    builder: (_) => _DecisionDialog(
      title: title,
      choices: choices,
      initial: initial ?? choices.keys.first,
      noteRequired: noteRequired,
      noteLabel: noteLabel ?? l.t('admin.decision.noteRequired'),
      confirmLabel: confirmLabel ?? l.t('admin.decision.save'),
    ),
  );
}

class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.title, required this.choices, required this.initial, required this.noteRequired, required this.noteLabel, required this.confirmLabel});
  final String title;
  final Map<String, String> choices;
  final String initial;
  final bool noteRequired;
  final String noteLabel;
  final String confirmLabel;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  late String _choice = widget.initial;
  final _note = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.choices.length > 1)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final e in widget.choices.entries)
                      ChoiceChip(
                        label: Text(e.value),
                        selected: _choice == e.key,
                        onSelected: (_) => setState(() => _choice = e.key),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _note,
                autofocus: true,
                maxLines: 3,
                maxLength: 1000,
                decoration: InputDecoration(labelText: widget.noteLabel),
                validator: (v) => context.l10n.msg(validateNote(v, required: widget.noteRequired)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l10n.t('common.cancel'))),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, (choice: _choice, note: _note.text.trim()));
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Runs a server action with a progress dialog and a result snackbar.
Future<bool> runAdminAction(BuildContext context, Future<Object?> Function() action, {required String success}) async {
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  final l = context.l10n;
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  try {
    await action();
    nav.pop();
    messenger.showSnackBar(SnackBar(content: Text(success)));
    return true;
  } catch (e) {
    nav.pop();
    messenger.showSnackBar(SnackBar(
      content: Text(e.toString().isEmpty ? l.t('common.error') : l.m(e.toString())),
      backgroundColor: AppColors.error,
    ));
    return false;
  }
}

/// Small key/value row used in detail dialogs.
class KV extends StatelessWidget {
  const KV(this.k, this.v, {super.key});
  final String k;
  final Object? v;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 140, child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
            Expanded(child: SelectableText(v == null || '$v'.isEmpty ? '—' : '$v')),
          ],
        ),
      );
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final Object? status;

  Color get _color {
    switch (status) {
      case 'active':
      case 'approved':
      case 'verified':
      case 'fulfilled':
      case 'completed':
      case 'resolved':
      case 'sent':
        return AppColors.success;
      case 'pending':
      case 'pending_review':
      case 'investigating':
      case 'clarification':
      case 'more_info_needed':
        return AppColors.warning;
      case 'suspended':
      case 'rejected':
      case 'revoked':
      case 'flagged':
      case 'cancelled':
      case 'disputed':
        return AppColors.error;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: _color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(adminValueLabel(context, status),
            style: TextStyle(
                color: AppColors.readableOn(_color, Theme.of(context).brightness),
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      );
}

/// Dropdown used for filters; null value = "All".
class FilterDropdown extends StatelessWidget {
  const FilterDropdown({super.key, required this.label, required this.value, required this.values, required this.onChanged, this.humanizeValues = true});
  final String label;
  final String? value;
  final List<String> values;
  final ValueChanged<String?> onChanged;
  final bool humanizeValues;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 180,
        child: DropdownButtonFormField<String?>(
          isExpanded: true,
          initialValue: value,
          isDense: true,
          decoration: InputDecoration(labelText: label, isDense: true),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(context.l10n.t('admin.filter.all'))),
            for (final v in values)
              DropdownMenuItem<String?>(value: v, child: Text(humanizeValues ? adminValueLabel(context, v) : v)),
          ],
          onChanged: onChanged,
        ),
      );
}

const List<String> kBloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
const List<String> kRequestStatuses = ['pending', 'accepted', 'partially_fulfilled', 'fulfilled', 'cancelled', 'expired'];
const List<String> kUrgencies = ['critical', 'urgent', 'normal', 'low'];
