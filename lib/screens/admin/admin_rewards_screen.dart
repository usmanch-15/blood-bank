import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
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
    final l = context.l10n;
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          AdminPageHeader(l.t('admin.section.rewards')),
          TabBar(tabs: [Tab(text: l.t('admin.rewards.catalog')), Tab(text: l.t('admin.rewards.redemptions'))]),
          const Expanded(child: TabBarView(children: [_CatalogTab(), _RedemptionsTab()])),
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
    final l = context.l10n;
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FilledButton.icon(
              onPressed: () => _edit(null),
              icon: const Icon(Icons.add),
              label: Text(l.t('admin.rewards.add')),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<List<RewardItem>>(
            stream: _stream,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(child: Text(l.t('admin.rewards.loadFailed'), textAlign: TextAlign.center));
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final items = snap.data!;
              if (items.isEmpty) return Center(child: Text(l.t('admin.rewards.empty'), textAlign: TextAlign.center));
              return ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                children: [
                  for (final i in items)
                    Card(
                      child: ListTile(
                        leading: const ExcludeSemantics(child: Icon(Icons.redeem)),
                        title: Text(i.titleUr.isEmpty ? i.title : '${i.title} · ${i.titleUr}'),
                        subtitle: Text(l.t('admin.rewards.subtitle', {
                              'points': i.costPoints,
                              'stock': i.stock ?? l.t('admin.rewards.unlimited'),
                            }) +
                            (i.description.isEmpty ? '' : '\n${i.description}')),
                        isThreeLine: i.description.isNotEmpty,
                        trailing: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          StatusPill(i.active ? 'active' : 'inactive'),
                          IconButton(tooltip: l.t('common.edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(i)),
                          IconButton(tooltip: l.t('common.delete'), icon: const Icon(Icons.delete_outline), onPressed: () => _delete(i)),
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
    final l = context.l10n;
    final item = await showDialog<RewardItem>(context: context, builder: (_) => _ItemDialog(existing: existing));
    if (item == null || !mounted) return;
    await runAdminAction(
      context,
      () => _svc.manageRewardItem(existing == null ? 'create' : 'update', itemId: existing?.id, item: item),
      success: l.t(existing == null ? 'admin.rewards.added' : 'admin.rewards.updated'),
    );
  }

  Future<void> _delete(RewardItem i) async {
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.t('admin.rewards.deleteTitle', {'title': i.title})),
        content: Text(l.t('admin.rewards.deleteBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.t('admin.rewards.keep'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.t('admin.rewards.delete'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await runAdminAction(context, () => _svc.manageRewardItem('delete', itemId: i.id), success: l.t('admin.rewards.deleted'));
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
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.t(widget.existing == null ? 'admin.rewards.add' : 'admin.rewards.edit')),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _title,
                maxLength: 100,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: l.t('admin.rewards.titleEn')),
                validator: (v) => (v ?? '').trim().isEmpty ? l.t('admin.rewards.enterTitle') : null,
              ),
              TextFormField(
                controller: _titleUr,
                maxLength: 100,
                textDirection: TextDirection.rtl,
                decoration: InputDecoration(labelText: l.t('admin.rewards.titleUr')),
              ),
              TextFormField(
                controller: _desc,
                maxLength: 500,
                maxLines: 3,
                decoration: InputDecoration(labelText: l.t('admin.rewards.description')),
              ),
              TextFormField(
                controller: _cost,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l.t('admin.rewards.cost')),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return n == null || n < 1 || n > 100000 ? l.t('admin.rewards.costInvalid') : null;
                },
              ),
              TextFormField(
                controller: _stock,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: l.t('admin.rewards.stock'), helperText: l.t('admin.rewards.stockHelper')),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return null;
                  final n = int.tryParse(s);
                  return n == null || n < 0 ? l.t('admin.rewards.stockInvalid') : null;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.t('admin.rewards.active')),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.t('common.cancel'))),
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
          child: Text(l.t('admin.rewards.save')),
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
    final l = context.l10n;
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: FilterDropdown(label: l.t('admin.filter.status'), value: _status, values: _redemptionStatuses, onChanged: (v) => setState(() => _status = v)),
          ),
        ),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('red-$_status-$_gen'),
            query: _svc.redemptionsQuery(status: _status),
            emptyText: l.t('admin.rewards.noRedemptions'),
            itemBuilder: (context, doc) {
              final r = Redemption.fromMap(doc.data() ?? const {}, doc.id);
              return Card(
                child: ListTile(
                  leading: const ExcludeSemantics(child: Icon(Icons.redeem)),
                  title: Text(l.t('admin.rewards.redemptionTitle', {'title': r.title, 'points': r.costPoints})),
                  subtitle: Text('${r.userName.isEmpty ? r.userId : '${r.userName} (${r.userId})'} · ${fmtDateTime(doc.data()?['createdAt'])}'
                      '${r.adminNote.isEmpty ? '' : '\n${l.t('admin.rewards.note', {'note': r.adminNote})}'}'),
                  isThreeLine: r.adminNote.isNotEmpty,
                  trailing: r.isPending
                      ? Wrap(spacing: 4, children: [
                          OutlinedButton(onPressed: () => _update(r, 'cancelled'), child: Text(l.t('admin.rewards.cancelRefund'))),
                          FilledButton(onPressed: () => _update(r, 'fulfilled'), child: Text(l.t('admin.rewards.markFulfilled'))),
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
    final l = context.l10n;
    final fulfil = status == 'fulfilled';
    final d = await showDecisionDialog(
      context,
      title: fulfil
          ? l.t('admin.rewards.fulfillTitle', {'title': r.title})
          : l.t('admin.rewards.cancelTitle', {'title': r.title, 'points': r.costPoints}),
      choices: {status: adminValueLabel(context, status)},
      noteRequired: status == 'cancelled',
      noteLabel: l.t(status == 'cancelled' ? 'admin.rewards.cancelReason' : 'admin.rewards.fulfillNote'),
      confirmLabel: l.t(fulfil ? 'admin.rewards.markFulfilled' : 'admin.rewards.cancelAndRefund'),
    );
    if (d == null || !mounted) return;
    final ok = await runAdminAction(context, () => _svc.updateRedemption(r.id, status, note: d.note),
        success: l.t(fulfil ? 'admin.rewards.fulfilled' : 'admin.rewards.refunded'));
    if (ok && mounted) setState(() => _gen++);
  }
}
