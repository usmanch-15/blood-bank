import 'package:flutter/material.dart';

import '../../models/reward_item_model.dart';
import '../../services/rewards_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Rewards catalog (manageRewardItem) and redemptions (adminUpdateRedemption).
/// Contract: docs/DATA_CONTRACT.md "v4 — Certificates, disputes, rewards".
class AdminRewardsPage extends StatelessWidget {
  const AdminRewardsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          AdminPageHeader('Rewards catalog'),
          TabBar(tabs: [Tab(text: 'Catalog'), Tab(text: 'Redemptions')]),
          Expanded(child: TabBarView(children: [_CatalogTab(), _RedemptionsTab()])),
        ],
      ),
    );
  }
}

class _CatalogTab extends StatefulWidget {
  const _CatalogTab();
  @override
  State<_CatalogTab> createState() => _CatalogTabState();
}

class _CatalogTabState extends State<_CatalogTab> {
  final _svc = RewardsService();
  late final Stream<List<RewardItem>> _stream = _svc.streamCatalog();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FilledButton.icon(
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add),
              label: const Text('Add reward'),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<RewardItem>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) {
                return const Center(child: Text('Could not load the catalog. Check your connection and try again.'));
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final items = snap.data!;
              if (items.isEmpty) return const Center(child: Text('No rewards yet. Add the first one.'));
              return ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                children: [
                  for (final i in items)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.redeem),
                        title: Text(i.titleUr.isEmpty ? i.title : '${i.title} · ${i.titleUr}'),
                        subtitle: Text('${i.costPoints} points · stock ${i.stock ?? 'unlimited'}'
                            '${i.description.isEmpty ? '' : '\n${i.description}'}'),
                        isThreeLine: i.description.isNotEmpty,
                        trailing: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          StatusPill(i.active ? 'active' : 'inactive'),
                          IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(i)),
                          IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
                        ]),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _edit(RewardItem? existing) async {
    final item = await showDialog<RewardItem>(context: context, builder: (_) => _ItemDialog(existing: existing));
    if (item == null || !mounted) return;
    await runAdminAction(
      context,
      () => _svc.manageRewardItem(existing == null ? 'create' : 'update', itemId: existing?.id, item: item),
      success: existing == null ? 'Reward added' : 'Reward updated',
    );
  }

  Future<void> _delete(RewardItem i) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Delete "${i.title}"?'),
        content: const Text('Existing redemptions keep their title and cost. To hide it temporarily, edit it and turn "Active" off instead.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep reward')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete reward')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await runAdminAction(context, () => _svc.manageRewardItem('delete', itemId: i.id), success: 'Reward deleted');
  }
}

class _ItemDialog extends StatefulWidget {
  const _ItemDialog({this.existing});
  final RewardItem? existing;
  @override
  State<_ItemDialog> createState() => _ItemDialogState();
}

class _ItemDialogState extends State<_ItemDialog> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title ?? '');
  late final _titleUr = TextEditingController(text: widget.existing?.titleUr ?? '');
  late final _desc = TextEditingController(text: widget.existing?.description ?? '');
  late final _cost = TextEditingController(text: widget.existing == null ? '' : '${widget.existing!.costPoints}');
  late final _stock = TextEditingController(text: widget.existing?.stock?.toString() ?? '');
  late bool _active = widget.existing?.active ?? true;

  @override
  void dispose() {
    for (final c in [_title, _titleUr, _desc, _cost, _stock]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add reward' : 'Edit reward'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'Title (English)'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
              ),
              TextFormField(
                controller: _titleUr,
                maxLength: 100,
                textDirection: TextDirection.rtl,
                decoration: const InputDecoration(labelText: 'Title (Urdu, optional)'),
              ),
              TextFormField(
                controller: _desc,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description (optional)'),
              ),
              TextFormField(
                controller: _cost,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Cost in points'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return n == null || n < 1 || n > 100000 ? 'Enter a whole number 1–100000' : null;
                },
              ),
              TextFormField(
                controller: _stock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Stock', helperText: 'Leave empty for unlimited'),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return null;
                  final n = int.tryParse(s);
                  return n == null || n < 0 ? 'Enter a whole number (0 or more) or leave empty' : null;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active (visible to donors)'),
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
            final stock = _stock.text.trim();
            Navigator.pop(
              context,
              RewardItem(
                id: widget.existing?.id ?? '',
                title: _title.text.trim(),
                titleUr: _titleUr.text.trim(),
                description: _desc.text.trim(),
                costPoints: int.parse(_cost.text.trim()),
                stock: stock.isEmpty ? null : int.parse(stock),
                active: _active,
              ),
            );
          },
          child: const Text('Save reward'),
        ),
      ],
    );
  }
}

const _redemptionStatuses = ['pending', 'fulfilled', 'cancelled'];

class _RedemptionsTab extends StatefulWidget {
  const _RedemptionsTab();
  @override
  State<_RedemptionsTab> createState() => _RedemptionsTabState();
}

class _RedemptionsTabState extends State<_RedemptionsTab> {
  final _svc = RewardsService();
  String? _status = 'pending';
  int _gen = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FilterDropdown(label: 'Status', value: _status, values: _redemptionStatuses, onChanged: (v) => setState(() => _status = v)),
          ),
        ),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('red-$_status-$_gen'),
            query: _svc.redemptionsQuery(status: _status),
            emptyText: 'No redemptions',
            itemBuilder: (context, doc) {
              final r = Redemption.fromMap(doc.data() ?? const {}, doc.id);
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.redeem),
                  title: Text('${r.title} · ${r.costPoints} pts'),
                  subtitle: Text('${r.userName.isEmpty ? r.userId : '${r.userName} (${r.userId})'} · ${fmtDateTime(doc.data()?['createdAt'])}'
                      '${r.adminNote.isEmpty ? '' : '\nNote: ${r.adminNote}'}'),
                  isThreeLine: r.adminNote.isNotEmpty,
                  trailing: r.isPending
                      ? Wrap(spacing: 4, children: [
                          OutlinedButton(onPressed: () => _update(r, 'cancelled'), child: const Text('Cancel + refund')),
                          FilledButton(onPressed: () => _update(r, 'fulfilled'), child: const Text('Mark fulfilled')),
                        ])
                      : StatusPill(r.status),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _update(Redemption r, String status) async {
    final d = await showDecisionDialog(
      context,
      title: status == 'fulfilled' ? 'Mark "${r.title}" fulfilled' : 'Cancel "${r.title}" and refund ${r.costPoints} points',
      choices: {status: humanize(status)},
      noteRequired: status == 'cancelled',
      noteLabel: status == 'cancelled' ? 'Reason (required, shared with the donor)' : 'Note for the donor (optional)',
      confirmLabel: status == 'fulfilled' ? 'Mark fulfilled' : 'Cancel and refund',
    );
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.updateRedemption(r.id, status, note: d.note),
        success: status == 'fulfilled' ? 'Redemption fulfilled' : 'Redemption cancelled and points refunded');
    if (ok && mounted) setState(() => _gen++);
  }
}
