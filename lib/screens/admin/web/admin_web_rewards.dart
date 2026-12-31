import 'package:flutter/material.dart';

import '../../../models/reward_item_model.dart';
import '../../../services/rewards_service.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminWebRewards extends StatelessWidget {
  const AdminWebRewards({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        const TabBar(
          tabs: [Tab(text: 'Reward catalog'), Tab(text: 'Redemptions')],
        ),
        Expanded(
          child: TabBarView(
            children: [_RewardCatalogAdminTab(), _RedemptionsAdminTab()],
          ),
        ),
      ],
    ),
  );
}

class _RewardCatalogAdminTab extends StatefulWidget {
  @override
  State<_RewardCatalogAdminTab> createState() => _RewardCatalogAdminTabState();
}

class _RewardCatalogAdminTabState extends State<_RewardCatalogAdminTab> {
  final RewardsService _service = RewardsService();
  late final Stream<List<RewardItem>> _catalog = _service.streamCatalog();

  Future<void> _edit(RewardItem? existing) async {
    final item = await showDialog<RewardItem>(
      context: context,
      builder: (_) => _RewardItemDialog(existing: existing),
    );
    if (item == null || !mounted) return;
    try {
      await _service.manageRewardItem(
        existing == null ? 'create' : 'update',
        itemId: existing?.id,
        item: item,
      );
      if (mounted) _showMessage('Reward saved.');
    } catch (error) {
      if (mounted) _showMessage(AppFeedback.message(error));
    }
  }

  Future<void> _delete(RewardItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Delete reward?'),
            content: Text('Delete "${item.title}" from the catalog?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.manageRewardItem('delete', itemId: item.id);
      if (mounted) _showMessage('Reward deleted.');
    } catch (error) {
      if (mounted) _showMessage(AppFeedback.message(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            onPressed: () => _edit(null),
            icon: const Icon(Icons.add),
            label: const Text('Add reward'),
          ),
        ),
      ),
      Expanded(
        child: StreamBuilder<List<RewardItem>>(
          stream: _catalog,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return PremiumErrorState(
                message: AppFeedback.message(snapshot.error!),
                onRetry: () => setState(() {}),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: PremiumLoading(rows: 4),
              );
            }
            final items = snapshot.data ?? const <RewardItem>[];
            if (items.isEmpty) {
              return const PremiumEmptyState(
                icon: Icons.redeem_outlined,
                title: 'No rewards have been added.',
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final item = items[index];
                return AdminPanelCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    title: Text(
                      item.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      '${item.costPoints} points · '
                      '${item.stock == null ? 'Unlimited stock' : '${item.stock} in stock'}'
                      '${item.description.isEmpty ? '' : '\n${item.description}'}',
                    ),
                    isThreeLine: item.description.isNotEmpty,
                    trailing: Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AdminStatusPill(
                          status: item.active ? 'active' : 'inactive',
                        ),
                        IconButton(
                          tooltip: 'Edit reward',
                          onPressed: () => _edit(item),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete reward',
                          onPressed: () => _delete(item),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}

class _RewardItemDialog extends StatefulWidget {
  const _RewardItemDialog({this.existing});

  final RewardItem? existing;

  @override
  State<_RewardItemDialog> createState() => _RewardItemDialogState();
}

class _RewardItemDialogState extends State<_RewardItemDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _titleUr = TextEditingController(
    text: widget.existing?.titleUr ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final TextEditingController _cost = TextEditingController(
    text: widget.existing?.costPoints.toString() ?? '',
  );
  late final TextEditingController _stock = TextEditingController(
    text: widget.existing?.stock?.toString() ?? '',
  );
  late bool _active = widget.existing?.active ?? true;

  @override
  void dispose() {
    _title.dispose();
    _titleUr.dispose();
    _description.dispose();
    _cost.dispose();
    _stock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'Add reward' : 'Edit reward'),
    content: SizedBox(
      width: 420,
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                maxLength: 100,
                decoration: const InputDecoration(labelText: 'English title'),
                validator:
                    (value) =>
                        (value ?? '').trim().isEmpty ? 'Enter a title.' : null,
              ),
              TextFormField(
                controller: _titleUr,
                maxLength: 100,
                textDirection: TextDirection.rtl,
                decoration: const InputDecoration(labelText: 'Urdu title'),
              ),
              TextFormField(
                controller: _description,
                maxLength: 500,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              TextFormField(
                controller: _cost,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Point cost'),
                validator: (value) {
                  final cost = int.tryParse((value ?? '').trim());
                  return cost == null || cost < 1 || cost > 100000
                      ? 'Enter a cost from 1 to 100000.'
                      : null;
                },
              ),
              TextFormField(
                controller: _stock,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Stock',
                  helperText: 'Leave empty for unlimited stock.',
                ),
                validator: (value) {
                  if ((value ?? '').trim().isEmpty) return null;
                  final stock = int.tryParse(value!.trim());
                  return stock == null || stock < 0 || stock > 1000000
                      ? 'Enter a stock count from 0 to 1000000.'
                      : null;
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available to donors'),
                value: _active,
                onChanged: (value) => setState(() => _active = value),
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          Navigator.pop(
            context,
            RewardItem(
              id: widget.existing?.id ?? '',
              title: _title.text.trim(),
              titleUr: _titleUr.text.trim(),
              description: _description.text.trim(),
              costPoints: int.parse(_cost.text.trim()),
              stock:
                  _stock.text.trim().isEmpty
                      ? null
                      : int.parse(_stock.text.trim()),
              active: _active,
            ),
          );
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _RedemptionsAdminTab extends StatefulWidget {
  @override
  State<_RedemptionsAdminTab> createState() => _RedemptionsAdminTabState();
}

class _RedemptionsAdminTabState extends State<_RedemptionsAdminTab> {
  final RewardsService _service = RewardsService();
  late final Stream<List<Redemption>> _redemptions =
      _service.streamRedemptions();

  Future<void> _update(Redemption redemption, String status) async {
    if (status == 'cancelled') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder:
            (context) => AlertDialog(
              title: const Text('Cancel redemption?'),
              content: const Text(
                'The donor will be refunded and stock restored.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep pending'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Cancel redemption'),
                ),
              ],
            ),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      await _service.updateRedemption(redemption.id, status);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Redemption marked $status.')));
      }
    } catch (error) {
      if (mounted) {
        AppFeedback.error(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Redemption>>(
    stream: _redemptions,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return PremiumErrorState(
          message: AppFeedback.message(snapshot.error!),
          onRetry: () => setState(() {}),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: PremiumLoading(rows: 4),
        );
      }
      final items = snapshot.data ?? const <Redemption>[];
      if (items.isEmpty) {
        return const PremiumEmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'No redemptions yet.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final item = items[index];
          return AdminPanelCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 8,
              ),
              title: Text(
                item.title,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${item.userName} · ${item.costPoints} points'
                '${item.adminNote.isEmpty ? '' : '\n${item.adminNote}'}',
              ),
              trailing:
                  item.status == Redemption.pending
                      ? Wrap(
                        spacing: 4,
                        children: [
                          IconButton(
                            tooltip: 'Mark fulfilled',
                            onPressed: () => _update(item, 'fulfilled'),
                            icon: const Icon(Icons.check_circle_outline),
                          ),
                          IconButton(
                            tooltip: 'Cancel and refund',
                            onPressed: () => _update(item, 'cancelled'),
                            icon: const Icon(Icons.cancel_outlined),
                          ),
                        ],
                      )
                      : AdminStatusPill(status: item.status),
            ),
          );
        },
      );
    },
  );
}
