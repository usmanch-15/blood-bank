import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../models/user_model.dart';
import '../../../services/firestore_service.dart';
import '../../../services/workflow_service.dart';
import '../../../utils/feedback.dart';
import '../../../utils/validators.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminWebUsers extends StatefulWidget {
  const AdminWebUsers({super.key});

  @override
  State<AdminWebUsers> createState() => _AdminWebUsersState();
}

class _AdminWebUsersState extends State<AdminWebUsers>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final FirestoreService _firestoreService = FirestoreService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';
  String _roleFilter = 'All';
  static const int _pageSize = 50;
  final Map<String, int> _statusLimits = {
    'pending': _pageSize,
    'approved': _pageSize,
    'rejected': _pageSize,
  };

  final List<String> _roles = ['All', 'donor', 'receiver', 'admin'];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _searchController.addListener(() {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 250), () {
        final next = _searchController.text.toLowerCase();
        if (mounted && _searchQuery != next) {
          setState(() => _searchQuery = next);
        }
      });
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: AdminPageHeader(
            eyebrow: 'Directory',
            title: 'User Management',
            subtitle:
                'A live directory of every donor, receiver and administrator.',
            actions: [_buildStatChip('pending')],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: LayoutBuilder(
            builder:
                (context, constraints) => Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width:
                          constraints.maxWidth > 560
                              ? constraints.maxWidth - 165
                              : constraints.maxWidth,
                      child: TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search by name, email or blood group...',
                          prefixIcon: Icon(
                            Icons.search,
                            color: c.onSurfaceVariant,
                            size: 20,
                          ),
                          suffixIcon:
                              _searchQuery.isNotEmpty
                                  ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () => _searchController.clear(),
                                  )
                                  : null,
                          isDense: true,
                        ),
                      ),
                    ),
                    AdminFilterBox(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _roleFilter,
                          icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                          items:
                              _roles
                                  .map(
                                    (r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(
                                        r == 'All'
                                            ? 'All Roles'
                                            : r[0].toUpperCase() +
                                                r.substring(1),
                                        style: t.bodySmall,
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => setState(() => _roleFilter = v!),
                        ),
                      ),
                    ),
                  ],
                ),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: AdminPanelCard(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: TabBar(
              controller: _tabController,
              labelColor: c.primary,
              unselectedLabelColor: c.onSurfaceVariant,
              indicatorColor: c.primary,
              indicatorWeight: 3,
              labelStyle: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              tabs: const [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.hourglass_top, size: 16),
                      SizedBox(width: 6),
                      Text('Pending'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle_outline, size: 16),
                      SizedBox(width: 6),
                      Text('Approved'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cancel_outlined, size: 16),
                      SizedBox(width: 6),
                      Text('Rejected'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildUserTable('pending'),
              _buildUserTable('approved'),
              _buildUserTable('rejected'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatChip(String status) {
    return StreamBuilder<List<UserModel>>(
      stream: _firestoreService.getUsersByStatus(status),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        if (count == 0) return const SizedBox.shrink();
        final warning = AppColors.adaptiveWarning(context);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: warning.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: warning.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.pending_actions, color: warning, size: 16),
              const SizedBox(width: 6),
              Text(
                '$count Pending Approval',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: warning,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildUserTable(String status) {
    final limit = _statusLimits[status] ?? _pageSize;
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return StreamBuilder<List<UserModel>>(
      stream: _firestoreService.getUsersByStatus(status, limit: limit),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: PremiumLoading(rows: 4),
          );
        }
        if (snapshot.hasError) {
          return PremiumErrorState(
            message: AppFeedback.message(snapshot.error!),
            onRetry: () => setState(() {}),
          );
        }

        final rawCount = snapshot.data?.length ?? 0;
        final hasMore = rawCount >= limit;
        var users = snapshot.data ?? [];

        if (_searchQuery.isNotEmpty) {
          users =
              users.where((u) {
                return u.name.toLowerCase().contains(_searchQuery) ||
                    u.email.toLowerCase().contains(_searchQuery) ||
                    (u.bloodGroup?.toLowerCase().contains(_searchQuery) ??
                        false);
              }).toList();
        }

        if (_roleFilter != 'All') {
          users = users.where((u) => u.role == _roleFilter).toList();
        }

        if (users.isEmpty) {
          return PremiumEmptyState(
            icon:
                status == 'pending'
                    ? Icons.hourglass_empty
                    : status == 'approved'
                    ? Icons.people_outline
                    : Icons.cancel_outlined,
            title:
                _searchQuery.isNotEmpty
                    ? 'No users match your search'
                    : status == 'pending'
                    ? 'No pending approvals'
                    : status == 'approved'
                    ? 'No approved users'
                    : 'No rejected users',
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${users.length} user${users.length == 1 ? '' : 's'} shown',
                      style: t.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (hasMore)
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _statusLimits[status] = limit + _pageSize;
                          });
                        },
                        icon: const Icon(Icons.expand_more, size: 18),
                        label: const Text('Load more'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: AdminPanelCard(
                  width: double.infinity,
                  padding: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          headingRowColor: WidgetStateProperty.all(
                            c.surfaceContainerHighest.withValues(alpha: 0.55),
                          ),
                          headingTextStyle: t.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: c.onSurfaceVariant,
                          ),
                          dataTextStyle: t.bodySmall?.copyWith(
                            color: c.onSurface,
                          ),
                          columnSpacing: 22,
                          horizontalMargin: 20,
                          columns: const [
                            DataColumn(label: Text('User')),
                            DataColumn(label: Text('Role')),
                            DataColumn(label: Text('Blood Group')),
                            DataColumn(label: Text('Location')),
                            DataColumn(label: Text('Joined')),
                            DataColumn(label: Text('Last Login')),
                            DataColumn(label: Text('Eligibility')),
                            DataColumn(label: Text('Actions')),
                          ],
                          rows:
                              users
                                  .map((user) => _buildDataRow(user, status))
                                  .toList(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  DataRow _buildDataRow(UserModel user, String status) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final success = AppColors.adaptiveSuccess(context);
    final warning = AppColors.adaptiveWarning(context);
    final error = AppColors.adaptiveError(context);
    final info = AppColors.adaptiveInfo(context);

    return DataRow(
      cells: [
        DataCell(
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: c.primaryContainer,
                backgroundImage:
                    user.profileImageUrl != null
                        ? NetworkImage(user.profileImageUrl!)
                        : null,
                child:
                    user.profileImageUrl == null
                        ? Text(
                          user.name.isNotEmpty
                              ? user.name[0].toUpperCase()
                              : '?',
                          style: TextStyle(
                            color: c.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        )
                        : null,
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    user.name,
                    style: t.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    user.email,
                    style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        ),
        DataCell(_buildRoleBadge(user.role)),
        DataCell(
          user.bloodGroup != null
              ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: c.primaryContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  user.bloodGroup!,
                  textDirection: TextDirection.ltr,
                  style: t.labelSmall?.copyWith(
                    color: c.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              )
              : Text('—', style: TextStyle(color: c.onSurfaceVariant)),
        ),
        DataCell(
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: Text(
              user.location ?? '—',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        DataCell(
          Text(
            _formatDate(user.createdAt),
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ),
        DataCell(
          user.lastLoginAt != null
              ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: success,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _formatDate(user.lastLoginAt!),
                    style: t.bodySmall?.copyWith(color: c.onSurface),
                  ),
                ],
              )
              : Text(
                'Never logged in',
                style: t.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
        ),
        DataCell(
          user.role == 'donor'
              ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (user.isEligible ? success : warning).withValues(
                    alpha: 0.14,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  user.isEligible ? 'Eligible' : 'Not Eligible',
                  style: t.labelSmall?.copyWith(
                    color: user.isEligible ? success : warning,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              )
              : Text('—', style: TextStyle(color: c.onSurfaceVariant)),
        ),
        DataCell(
          Row(
            children: [
              if (status == 'pending') ...[
                _actionButton(
                  icon: Icons.check_circle,
                  color: success,
                  tooltip: 'Approve',
                  onTap: () => _updateStatus(user.uid, 'approved', user.name),
                ),
                const SizedBox(width: 6),
                _actionButton(
                  icon: Icons.cancel,
                  color: error,
                  tooltip: 'Reject',
                  onTap: () => _updateStatus(user.uid, 'rejected', user.name),
                ),
              ] else if (status == 'approved') ...[
                _actionButton(
                  icon: Icons.info_outline,
                  color: info,
                  tooltip: 'View Details',
                  onTap: () => _showUserDetails(user),
                ),
                const SizedBox(width: 6),
                _actionButton(
                  icon: Icons.block,
                  color: warning,
                  tooltip: 'Reject / Suspend',
                  onTap: () => _updateStatus(user.uid, 'rejected', user.name),
                ),
              ] else if (status == 'rejected') ...[
                _actionButton(
                  icon: Icons.restore,
                  color: success,
                  tooltip: 'Re-approve',
                  onTap: () => _updateStatus(user.uid, 'approved', user.name),
                ),
                const SizedBox(width: 6),
                _actionButton(
                  icon: Icons.info_outline,
                  color: info,
                  tooltip: 'View Details',
                  onTap: () => _showUserDetails(user),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
  }

  Widget _buildRoleBadge(String role) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    Color color;
    IconData icon;
    switch (role) {
      case 'donor':
        color = AppColors.primaryRed;
        icon = Icons.favorite;
        break;
      case 'receiver':
        color = AppColors.adaptiveInfo(context);
        icon = Icons.person_search;
        break;
      case 'admin':
        color = c.tertiary;
        icon = Icons.admin_panel_settings;
        break;
      default:
        color = c.onSurfaceVariant;
        icon = Icons.person;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 12),
          const SizedBox(width: 4),
          Text(
            role.isEmpty ? 'User' : role[0].toUpperCase() + role.substring(1),
            style: t.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _updateStatus(String uid, String newStatus, String name) async {
    final confirmed = await showAdminConfirmDialog(
      context,
      title:
          newStatus == 'approved'
              ? 'Approve User'
              : newStatus == 'rejected'
              ? 'Reject User'
              : 'Re-approve User',
      message:
          'Are you sure you want to ${newStatus == "approved" ? "approve" : newStatus == "rejected" ? "reject" : "re-approve"} "$name"?',
      confirmLabel:
          newStatus == 'approved'
              ? 'Approve'
              : newStatus == 'rejected'
              ? 'Reject'
              : 'Re-approve',
      destructive: newStatus == 'rejected',
    );

    if (!confirmed) return;

    try {
      await WorkflowService.call('adminAction', {
        'collection': 'users',
        'id': uid,
        'updates': {'status': newStatus},
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$name has been ${newStatus == "approved" ? "approved" : newStatus == "rejected" ? "rejected" : "re-approved"}.',
            ),
            backgroundColor:
                newStatus == 'rejected'
                    ? AppColors.adaptiveError(context)
                    : AppColors.adaptiveSuccess(context),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppFeedback.error(context, e);
      }
    }
  }

  Future<void> _editUser(UserModel user) async {
    final name = TextEditingController(text: user.name);
    final form = GlobalKey<FormState>();
    String? bloodGroup = user.bloodGroup;
    await showDialog<void>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Edit user profile'),
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: AppValidators.validateName,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: bloodGroup,
                    decoration: const InputDecoration(labelText: 'Blood group'),
                    items:
                        ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
                            .map(
                              (g) => DropdownMenuItem(value: g, child: Text(g)),
                            )
                            .toList(),
                    onChanged: (v) => bloodGroup = v,
                    validator: (v) => v == null ? 'Select a blood group' : null,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  if (!form.currentState!.validate()) return;
                  try {
                    await WorkflowService.call('adminAction', {
                      'collection': 'users',
                      'id': user.uid,
                      'updates': {
                        'name': name.text.trim(),
                        'bloodGroup': bloodGroup,
                      },
                    });
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    if (ctx.mounted) {
                      AppFeedback.error(ctx, e);
                    }
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => name.dispose());
  }

  void _showUserDetails(UserModel user) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    showDialog(
      context: context,
      builder:
          (dialogContext) => Dialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: c.primaryContainer,
                            backgroundImage:
                                user.profileImageUrl != null
                                    ? NetworkImage(user.profileImageUrl!)
                                    : null,
                            child:
                                user.profileImageUrl == null
                                    ? Text(
                                      user.name.isNotEmpty
                                          ? user.name[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(
                                        color: c.onPrimaryContainer,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 20,
                                      ),
                                    )
                                    : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.name,
                                  style: t.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  user.email,
                                  style: t.bodySmall?.copyWith(
                                    color: c.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                _buildRoleBadge(user.role),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(dialogContext),
                          ),
                        ],
                      ),
                      const Divider(height: 28),
                      _detailRow(
                        Icons.bloodtype,
                        'Blood Group',
                        user.bloodGroup ?? 'Not specified',
                      ),
                      FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                        future:
                            FirebaseFirestore.instance
                                .doc('users/${user.uid}/private/contact')
                                .get(),
                        builder:
                            (context, snapshot) => _detailRow(
                              Icons.phone,
                              'Phone',
                              snapshot.hasError
                                  ? 'Unable to load contact'
                                  : !snapshot.hasData
                                  ? 'Loading...'
                                  : snapshot.data!
                                          .data()?['phoneNumber']
                                          ?.toString() ??
                                      'Not provided',
                            ),
                      ),
                      _detailRow(
                        Icons.location_on,
                        'Location',
                        user.location ?? 'Not specified',
                      ),
                      _detailRow(
                        Icons.stars,
                        'Reward Points',
                        '${user.rewardPoints} pts',
                      ),
                      _detailRow(
                        Icons.calendar_today,
                        'Joined',
                        _formatDate(user.createdAt),
                      ),
                      if (user.lastDonationDate != null)
                        _detailRow(
                          Icons.favorite,
                          'Last Donation',
                          _formatDate(user.lastDonationDate!),
                        ),
                      _detailRow(
                        Icons.verified_user,
                        'Status',
                        user.status[0].toUpperCase() + user.status.substring(1),
                      ),
                      if (user.role == 'donor')
                        _detailRow(
                          Icons.health_and_safety,
                          'Eligible to Donate',
                          user.isEligible ? 'Yes' : 'No — cooling period',
                        ),
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              _editUser(user);
                            },
                            child: const Text('Edit profile'),
                          ),
                          const Tooltip(
                            message:
                                'Permanent deletion requires Firebase Cloud Functions (Blaze plan). Use Suspend/Reject instead.',
                            child: TextButton(
                              onPressed: null,
                              child: Text('Delete account (unavailable)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(dialogContext),
                          child: const Text('Close'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: c.primary),
          const SizedBox(width: 12),
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: t.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day} ${_month(date.month)} ${date.year}';
  }

  String _month(int m) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[m - 1];
  }
}
