import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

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
    return Column(
      children: [
        AdminPageHeader('Users', subtitle: 'Search is a case-sensitive prefix match', actions: [
          SizedBox(
            width: 260,
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _apply(),
              decoration: InputDecoration(
                labelText: 'Search by $_field',
                isDense: true,
                suffixIcon: IconButton(tooltip: 'Search', icon: const Icon(Icons.search), onPressed: _apply),
              ),
            ),
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'name', label: Text('Name')),
              ButtonSegment(value: 'email', label: Text('Email')),
            ],
            selected: {_field},
            onSelectionChanged: (s) => setState(() {
              _field = s.first;
              _gen++;
            }),
          ),
          FilterDropdown(
            label: 'Status',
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
            emptyText: 'No users match',
            itemBuilder: (context, doc) {
              final u = doc.data() ?? const {};
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primaryRed.withValues(alpha: 0.12),
                    child: Text((u['bloodGroup'] ?? '?').toString(), style: const TextStyle(fontSize: 12)),
                  ),
                  title: Text('${u['name'] ?? '—'}${u['role'] == 'admin' ? '  (admin)' : ''}'),
                  subtitle: Text('${u['email'] ?? ''} · last login ${fmtDateTime(u['lastLoginAt'])}'),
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load contact: $e')));
    }
  }

  Future<void> _setStatus(String status) async {
    final r = await showDecisionDialog(
      context,
      title: status == 'suspended' ? 'Suspend ${widget.user['name']}?' : 'Reactivate ${widget.user['name']}?',
      choices: {status: humanize(status)},
      noteRequired: status == 'suspended',
      noteLabel: status == 'suspended' ? 'Reason (required)' : 'Note (optional)',
      confirmLabel: status == 'suspended' ? 'Suspend user' : 'Reactivate user',
    );
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => widget.svc.setUserStatus(widget.uid, status, note: r.note),
        success: status == 'suspended' ? 'User suspended and signed out' : 'User reactivated');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _revoke() async {
    final r = await showDecisionDialog(context,
        title: 'Revoke verification?', choices: const {'revoke': 'Revoke'}, confirmLabel: 'Revoke verification');
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => widget.svc.revokeVerification(widget.uid, r.note),
        success: 'Verification revoked');
    if (ok && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final name = (widget.user['name'] ?? 'this user').toString();
    final r = await showDecisionDialog(
      context,
      title: 'Delete $name permanently?',
      choices: const {'delete': 'Delete account'},
      noteLabel: 'Reason (required). This cannot be undone.',
      confirmLabel: 'Delete $name',
    );
    if (r == null || !mounted) return;
    final ok = await runAdminAction(context, () => widget.svc.deleteUser(widget.uid, r.note), success: 'User deleted');
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    final isAdmin = u['role'] == 'admin';
    final suspended = (u['accountStatus'] ?? 'active') == 'suspended';
    return AlertDialog(
      title: Text((u['name'] ?? 'User').toString()),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              KV('User ID', widget.uid),
              KV('Email', u['email']),
              KV('Role', humanize(u['role'] ?? 'user')),
              KV('Blood group', u['bloodGroup']),
              KV('City', u['city']),
              KV('Donor / receiver', '${u['isDonor'] == true ? 'Donor' : '—'} / ${u['isReceiver'] == true ? 'Receiver' : '—'}'),
              KV('Available', u['isAvailable'] == true ? 'Yes' : 'No'),
              KV('Account status', humanize(u['accountStatus'] ?? 'active')),
              KV('Verification', humanize(u['verificationStatus'] ?? 'unverified')),
              KV('Donations / points', '${u['totalDonations'] ?? 0} / ${u['rewardPoints'] ?? 0}'),
              KV('Last donation', fmtDate(u['lastDonationDate'])),
              KV('Joined', fmtDateTime(u['createdAt'])),
              KV('Last login', fmtDateTime(u['lastLoginAt'])),
              const Divider(),
              if (!_contactShown)
                TextButton.icon(
                  onPressed: _showContact,
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Show private contact (phone / CNIC)'),
                )
              else if (_contact == null)
                const Text('No private contact on file.')
              else ...[
                KV('Phone', _contact!['phone']),
                KV('Phone verified', _contact!['phoneVerified'] == true ? 'Yes' : 'No'),
                KV('CNIC', _contact!['cnic']),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (!isAdmin) ...[
          if (u['verificationStatus'] == 'verified')
            TextButton(onPressed: _revoke, child: const Text('Revoke verification')),
          TextButton(
            onPressed: () => _setStatus(suspended ? 'active' : 'suspended'),
            child: Text(suspended ? 'Reactivate' : 'Suspend'),
          ),
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}
