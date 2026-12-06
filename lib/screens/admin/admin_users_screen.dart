import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../constants/app_colors.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';

/// Users: paginated list, name/email prefix search, details, suspend /
/// activate, revoke verification and delete.
class AdminUsersPage extends StatefulWidget {
  const AdminUsersPage({super.key});

  @override
  State<AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<AdminUsersPage> {
  final _svc = AdminService();
  final _search = TextEditingController();
  String _field = 'name';
  String _term = '';
  String? _status;
  int _gen = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Query<Map<String, dynamic>> get _query {
    Query<Map<String, dynamic>> q = _svc.col('users');
    if (_term.isNotEmpty) {
      return q.orderBy(_field).startAt([_term]).endAt([prefixEnd(_term)]);
    }
    return q.orderBy('createdAt', descending: true);
  }

  void _apply() => setState(() {
        _term = _search.text.trim();
        _gen++;
      });

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Column(
      children: [
        AdminPageHeader(l.t('admin.users.title'), subtitle: l.t('admin.users.searchHint'), actions: [
          SizedBox(
            width: 260,
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _apply(),
              decoration: InputDecoration(
                labelText: l.t('admin.users.searchBy.$_field'),
                isDense: true,
                suffixIcon: IconButton(tooltip: l.t('common.search'), icon: const Icon(Icons.search), onPressed: _apply),
              ),
            ),
          ),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'name', label: Text(l.t('admin.users.name'))),
              ButtonSegment(value: 'email', label: Text(l.t('auth.email'))),
            ],
            selected: {_field},
            onSelectionChanged: (s) => setState(() {
              _field = s.first;
              _gen++;
            }),
          ),
          FilterDropdown(
            label: l.t('admin.filter.status'),
            value: _status,
            values: const ['active', 'suspended'],
            onChanged: (v) => setState(() => _status = v),
          ),
        ]),
        Expanded(
          child: PagedQueryList(
            key: ValueKey('users-$_field-$_term-$_gen'),
            query: _query,
            filter: _status == null ? null : (u) => (u['accountStatus'] ?? 'active') == _status,
            emptyText: l.t('admin.users.empty'),
            itemBuilder: (context, doc) {
              final u = doc.data() ?? const {};
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primaryRed.withValues(alpha: 0.12),
                    child: Text((u['bloodGroup'] ?? '?').toString(), style: const TextStyle(fontSize: 12)),
                  ),
                  title: Text(u['role'] == 'admin'
                      ? l.t('admin.users.adminTag', {'name': u['name'] ?? '—'})
                      : '${u['name'] ?? '—'}'),
                  subtitle: Text(l.t('admin.users.lastLogin',
                      {'email': u['email'] ?? '', 'date': fmtDateTime(u['lastLoginAt'])})),
                  trailing: Wrap(spacing: 6, children: [
                    StatusPill(u['verificationStatus'] ?? 'unverified'),
                    StatusPill(u['accountStatus'] ?? 'active'),
                  ]),
                  onTap: () => _details(doc.id, u),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _details(String uid, Map<String, dynamic> u) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _UserDetailsDialog(uid: uid, user: u, svc: _svc),
    );
    if (changed == true && mounted) setState(() => _gen++);
  }
}

class _UserDetailsDialog extends StatefulWidget {
  const _UserDetailsDialog({required this.uid, required this.user, required this.svc});
  final String uid;
  final Map<String, dynamic> user;
  final AdminService svc;

  @override
  State<_UserDetailsDialog> createState() => _UserDetailsDialogState();
}

class _UserDetailsDialogState extends State<_UserDetailsDialog> {
  Map<String, dynamic>? _contact;
  bool _contactShown = false;

  Future<void> _showContact() async {
    try {
      final c = await widget.svc.contactOf(widget.uid);
      setState(() {
        _contact = c;
        _contactShown = true;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.t('admin.users.contactFailed', {'error': context.l10n.m(e.toString())}))));
    }
  }

  Future<void> _setStatus(String status) async {
    final l = context.l10n;
    final suspend = status == 'suspended';
    final r = await showDecisionDialog(
      context,
      title: l.t(suspend ? 'admin.users.suspendTitle' : 'admin.users.reactivateTitle', {'name': widget.user['name']}),
      choices: {status: adminValueLabel(context, status)},
      noteRequired: suspend,
      noteLabel: l.t(suspend ? 'admin.decision.reasonRequired' : 'admin.decision.noteOptional'),
      confirmLabel: l.t(suspend ? 'admin.users.suspend' : 'admin.users.reactivate'),
    );
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => widget.svc.setUserStatus(widget.uid, status, note: r.note),
        success: l.t(suspend ? 'admin.users.suspended' : 'admin.users.reactivated'));
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _revoke() async {
    final l = context.l10n;
    final r = await showDecisionDialog(context,
        title: l.t('admin.users.revokeTitle'),
        choices: {'revoke': l.t('admin.users.revoke')},
        confirmLabel: l.t('admin.users.revokeVerification'));
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => widget.svc.revokeVerification(widget.uid, r.note),
        success: l.t('admin.users.revoked'));
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final l = context.l10n;
    final name = (widget.user['name'] ?? l.t('admin.users.thisUser')).toString();
    final r = await showDecisionDialog(
      context,
      title: l.t('admin.users.deleteTitle', {'name': name}),
      choices: {'delete': l.t('admin.users.deleteAccount')},
      noteLabel: l.t('admin.users.deleteNote'),
      confirmLabel: l.t('admin.users.deleteConfirm', {'name': name}),
    );
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => widget.svc.deleteUser(widget.uid, r.note),
        success: l.t('admin.users.deleted'));
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final isAdmin = u['role'] == 'admin';
    final suspended = (u['accountStatus'] ?? 'active') == 'suspended';
    final l = context.l10n;
    String yesNo(bool v) => l.t(v ? 'common.yes' : 'common.no');
    return AlertDialog(
      title: Text((u['name'] ?? l.t('admin.users.user')).toString()),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              KV(l.t('admin.kv.userId'), widget.uid),
              KV(l.t('admin.kv.email'), u['email']),
              KV(l.t('admin.kv.role'), adminValueLabel(context, u['role'] ?? 'user')),
              KV(l.t('admin.kv.bloodGroup'), u['bloodGroup']),
              KV(l.t('admin.kv.city'), u['city']),
              KV(l.t('admin.kv.donorReceiver'),
                  '${u['isDonor'] == true ? l.t('admin.kv.donor') : '—'} / ${u['isReceiver'] == true ? l.t('admin.kv.receiver') : '—'}'),
              KV(l.t('admin.kv.available'), yesNo(u['isAvailable'] == true)),
              KV(l.t('admin.kv.accountStatus'), adminValueLabel(context, u['accountStatus'] ?? 'active')),
              KV(l.t('admin.kv.verification'), adminValueLabel(context, u['verificationStatus'] ?? 'unverified')),
              KV(l.t('admin.kv.donationsPoints'), '${u['totalDonations'] ?? 0} / ${u['rewardPoints'] ?? 0}'),
              KV(l.t('admin.kv.lastDonation'), fmtDate(u['lastDonationDate'])),
              KV(l.t('admin.kv.joined'), fmtDateTime(u['createdAt'])),
              KV(l.t('admin.kv.lastLogin'), fmtDateTime(u['lastLoginAt'])),
              const Divider(),
              if (!_contactShown)
                TextButton.icon(
                  onPressed: _showContact,
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(l.t('admin.users.showContact')),
                )
              else if (_contact == null)
                Text(l.t('admin.users.noContact'))
              else ...[
                KV(l.t('admin.kv.phone'), _contact!['phone']),
                KV(l.t('admin.kv.phoneVerified'), yesNo(_contact!['phoneVerified'] == true)),
                KV(l.t('admin.kv.cnic'), _contact!['cnic']),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!isAdmin) ...[
          if (u['verificationStatus'] == 'verified')
            TextButton(onPressed: _revoke, child: Text(l.t('admin.users.revokeVerification'))),
          TextButton(
            onPressed: () => _setStatus(suspended ? 'active' : 'suspended'),
            child: Text(l.t(suspended ? 'admin.users.reactivateShort' : 'admin.users.suspendShort')),
          ),
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(l.t('common.delete')),
          ),
        ],
        FilledButton(onPressed: () => Navigator.pop(context), child: Text(l.t('common.close'))),
      ],
    );
  }
}
