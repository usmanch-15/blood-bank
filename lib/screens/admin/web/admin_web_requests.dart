import '../../../constants/app_colors.dart';
import '../../../services/workflow_service.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/premium_states.dart';
import '../../requests/request_tracking_screen.dart';
import 'widgets/admin_console_ui.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

Future<void> showAdminRequestDetails(
  BuildContext context,
  DocumentReference ref,
  Map<String, dynamic> data, {
  bool sos = false,
}) async {
  final action = await showDialog<String>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(sos ? 'SOS request' : 'Blood request'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final field
                    in (sos
                        ? [
                          'receiverId',
                          'bloodGroup',
                          'urgency',
                          'latitude',
                          'longitude',
                          'status',
                          'isResolved',
                          'radiusKm',
                          'notifiedDonors',
                        ]
                        : [
                          'patientName',
                          'patientAge',
                          'bloodGroup',
                          'quantity',
                          'hospitalName',
                          'hospitalAddress',
                          'contactNumber',
                          'requiredBy',
                          'status',
                          'acceptedDonorId',
                          'notifiedDonors',
                        ]))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text('$field: ${data[field] ?? 'Not provided'}'),
                  ),
              ],
            ),
          ),
          actions: [
            if (!sos)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RequestTrackingScreen(requestId: ref.id),
                    ),
                  );
                },
                child: const Text('Track / Manage donors'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            if (sos
                ? data['isResolved'] != true
                : ['pending', 'accepted'].contains(data['status']))
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'update'),
                child: Text(sos ? 'Resolve SOS' : 'Cancel request'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              child: const Text('Archive'),
            ),
          ],
        ),
  );
  if (action == null || !context.mounted) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          title: Text(
            action == 'delete'
                ? 'Archive this record?'
                : sos
                ? 'Resolve this SOS?'
                : 'Cancel this request?',
          ),
          content: Text(
            action == 'delete'
                ? 'This closes the request and preserves its history for audit.'
                : 'The requester will see the updated status.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep record'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
  );
  if (confirmed != true) return;
  try {
    await WorkflowService.call('adminRequestAction', {
      'id': ref.id,
      'sos': sos,
      'action': action == 'delete' ? 'archive' : 'close',
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Request updated successfully.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not update request: $e')));
    }
  }
}

class AdminEmergencyRequests extends StatelessWidget {
  const AdminEmergencyRequests({super.key});
  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream:
        FirebaseFirestore.instance
            .collection('sosRequests')
            .orderBy('triggerTime', descending: true)
            .snapshots(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: Text(AppFeedback.message(snapshot.error!)),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final docs = snapshot.data!.docs;
      if (docs.isEmpty) return const Center(child: Text('No SOS requests.'));
      return ListView.builder(
        itemCount: docs.length,
        itemBuilder: (context, index) {
          final doc = docs[index], data = doc.data();
          return ListTile(
            leading: Icon(
              Icons.emergency_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              '${data['bloodGroup']} • ${data['urgency'] ?? 'critical'}',
            ),
            subtitle: Text(
              '${data['receiverId']} • ${data['status'] ?? 'Queued'}',
            ),
            trailing: Text(data['isResolved'] == true ? 'Resolved' : 'Open'),
            onTap:
                () => showAdminRequestDetails(
                  context,
                  doc.reference,
                  data,
                  sos: true,
                ),
          );
        },
      );
    },
  );
}

class AdminWebRequests extends StatefulWidget {
  const AdminWebRequests({super.key});

  @override
  State<AdminWebRequests> createState() => _AdminWebRequestsState();
}

class _AdminWebRequestsState extends State<AdminWebRequests>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color:
                  Theme.of(context).brightness == Brightness.light
                      ? c.surface
                      : c.surfaceContainerLow,
              border: Border(
                bottom: BorderSide(
                  color: c.outlineVariant.withValues(alpha: 0.75),
                ),
              ),
            ),
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: c.primary,
              unselectedLabelColor: c.onSurfaceVariant,
              indicatorColor: c.primary,
              indicatorWeight: 3,
              tabs: const [
                Tab(
                  icon: Icon(Icons.person_add_alt_1),
                  text: 'User Approval Requests',
                ),
                Tab(icon: Icon(Icons.bloodtype), text: 'Blood Requests'),
                Tab(icon: Icon(Icons.emergency), text: 'SOS Requests'),
                Tab(icon: Icon(Icons.fact_check), text: 'Emergency Review'),
                Tab(
                  icon: Icon(Icons.verified_user),
                  text: 'Verification Review',
                ),
              ],
            ),
          ),

          // â”€â”€ Tab Views â”€â”€
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _PendingUsersTab(),
                _BloodRequestsTab(),
                AdminEmergencyRequests(),
                AdminEmergencyReviewQueue(),
                AdminVerificationReviewQueue(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-
// TAB 1: Pending User Approvals
// â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-
class _PendingUsersTab extends StatelessWidget {
  const _PendingUsersTab();

  Future<void> _approveUser(String uid, BuildContext context) async {
    await WorkflowService.call('adminAction', {
      'collection': 'users',
      'id': uid,
      'updates': {'status': 'approved'},
    });
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('User approved successfully.'),
        backgroundColor: AppColors.adaptiveSuccess(context),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _rejectUser(String uid, BuildContext context) async {
    // Confirm dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: const Text('Reject user?'),
            content: const Text(
              'Are you sure you want to reject this user? They will no longer be able to sign in.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(ctx).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Reject'),
              ),
            ],
          ),
    );

    if (confirm == true) {
      await WorkflowService.call('adminAction', {
        'collection': 'users',
        'id': uid,
        'updates': {'status': 'rejected'},
      });
      if (!context.mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('User rejected.'),
          backgroundColor: Theme.of(context).colorScheme.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('users')
              .where('status', isEqualTo: 'pending')
              .orderBy('createdAt', descending: true)
              .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return PremiumErrorState(
            message: AppFeedback.message(snap.error!),
            onRetry: () {},
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: PremiumLoading(rows: 4),
          );
        }

        final docs = snap.data?.docs ?? [];

        if (docs.isEmpty) {
          return const PremiumEmptyState(
            icon: Icons.check_circle_outline,
            title: 'No pending approval requests. All users have been reviewed.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(24),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final d = docs[index].data() as Map<String, dynamic>;
            final uid = docs[index].id;
            final c = Theme.of(context).colorScheme;
            final t = Theme.of(context).textTheme;
            final success = AppColors.adaptiveSuccess(context);
            final error = AppColors.adaptiveError(context);

            return AdminPanelCard(
              padding: const EdgeInsets.all(18),
              child: LayoutBuilder(
                builder:
                    (context, constraints) => Wrap(
                      spacing: 16,
                      runSpacing: 14,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: 220,
                            maxWidth:
                                constraints.maxWidth > 620
                                    ? constraints.maxWidth - 320
                                    : constraints.maxWidth,
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: c.primaryContainer,
                                child: Text(
                                  (d['name']?.toString().isNotEmpty == true
                                          ? d['name'][0]
                                          : 'U')
                                      .toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: c.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d['name'] ?? 'Unknown',
                                      style: t.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      d['email'] ?? '',
                                      style: t.bodySmall?.copyWith(
                                        color: c.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        if (d['bloodGroup'] != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: c.primaryContainer,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              d['bloodGroup'],
                                              textDirection: TextDirection.ltr,
                                              style: t.labelSmall?.copyWith(
                                                color: c.onPrimaryContainer,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        if (d['contactNumber'] != null &&
                                            d['contactNumber']
                                                .toString()
                                                .isNotEmpty)
                                          Text(
                                            d['contactNumber'],
                                            style: t.labelSmall?.copyWith(
                                              color: c.onSurfaceVariant,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const AdminStatusPill(status: 'pending'),
                            FilledButton.icon(
                              onPressed: () => _approveUser(uid, context),
                              icon: const Icon(Icons.check, size: 16),
                              label: const Text('Approve'),
                              style: FilledButton.styleFrom(
                                backgroundColor: success,
                                foregroundColor: Colors.white,
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _rejectUser(uid, context),
                              icon: const Icon(Icons.close, size: 16),
                              label: const Text('Reject'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: error,
                                side: BorderSide(
                                  color: error.withValues(alpha: 0.45),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
              ),
            );
          },
        );
      },
    );
  }
}

// â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-
// TAB 2: Blood Requests (aapka purana content yahan)
// â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-â-
class _BloodRequestsTab extends StatelessWidget {
  const _BloodRequestsTab();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot>(
      stream:
          FirebaseFirestore.instance
              .collection('blood_requests')
              .orderBy('createdAt', descending: true)
              .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return PremiumErrorState(
            message: AppFeedback.message(snap.error!),
            onRetry: () {},
          );
        }
        if (snap.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: PremiumLoading(rows: 4),
          );
        }

        final docs = snap.data?.docs ?? [];

        if (docs.isEmpty) {
          return const PremiumEmptyState(
            icon: Icons.bloodtype_outlined,
            title: 'No blood requests yet.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(24),
          itemCount: docs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final d = docs[index].data() as Map<String, dynamic>;
            final status = (d['status'] ?? 'pending').toString();
            final c = Theme.of(context).colorScheme;
            final t = Theme.of(context).textTheme;

            return AdminPanelCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                leading: CircleAvatar(
                  backgroundColor: c.primaryContainer,
                  child: Text(
                    d['bloodGroup'] ?? '?',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      color: c.onPrimaryContainer,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                title: Text(
                  d['patientName'] ?? 'Unknown',
                  style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  d['hospitalName'] ?? '',
                  style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
                onTap:
                    () => showAdminRequestDetails(
                      context,
                      docs[index].reference,
                      d,
                    ),
                trailing: AdminStatusPill(status: status),
              ),
            );
          },
        );
      },
    );
  }
}

class AdminEmergencyReviewQueue extends StatelessWidget {
  const AdminEmergencyReviewQueue({super.key});

  Future<void> _review(BuildContext context, DocumentSnapshot doc) async {
    final note = TextEditingController();
    String decision = 'approved';
    final result = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setState) => AlertDialog(
                  title: const Text('Review emergency request'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: decision,
                        items: const [
                          DropdownMenuItem(
                            value: 'approved',
                            child: Text('Approve'),
                          ),
                          DropdownMenuItem(
                            value: 'rejected',
                            child: Text('Reject'),
                          ),
                          DropdownMenuItem(
                            value: 'flagged',
                            child: Text('Flag'),
                          ),
                          DropdownMenuItem(
                            value: 'clarification',
                            child: Text('Request clarification'),
                          ),
                        ],
                        onChanged:
                            (v) => setState(() => decision = v ?? decision),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: note,
                        maxLines: 4,
                        maxLength: 2000,
                        decoration: const InputDecoration(
                          labelText: 'Mandatory note',
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        if (note.text.trim().isEmpty) return;
                        try {
                          await WorkflowService.call('reviewEmergencyRequest', {
                            'id': doc.id,
                            'decision': decision,
                            'note': note.text.trim(),
                            'sos': false,
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('Review failed: $e')),
                            );
                          }
                        }
                      },
                      child: const Text('Submit'),
                    ),
                  ],
                ),
          ),
    );
    note.dispose();
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Emergency review saved.')));
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream:
        FirebaseFirestore.instance
            .collection('blood_requests')
            .where('reviewStatus', isEqualTo: 'pending_review')
            .orderBy('createdAt')
            .limit(50)
            .snapshots(),
    builder: (context, snap) {
      if (snap.hasError) {
        return PremiumErrorState(
          message: AppFeedback.message(snap.error!),
          onRetry: () {},
        );
      }
      if (!snap.hasData) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: PremiumLoading(rows: 4),
        );
      }
      final docs =
          snap.data!.docs
              .where(
                (d) => [
                  'urgent',
                  'critical',
                  'life_threatening',
                ].contains(d.data()['urgency']),
              )
              .toList();
      if (docs.isEmpty) {
        return const PremiumEmptyState(
          icon: Icons.fact_check_outlined,
          title: 'No emergency requests awaiting review.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(24),
        itemCount: docs.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final d = docs[i], v = d.data();
          final created = (v['createdAt'] as Timestamp?)?.toDate();
          final waiting =
              created == null
                  ? ''
                  : 'Waiting ${(DateTime.now().difference(created).inMinutes)} min';
          return AdminPanelCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              leading: Icon(
                Icons.warning_amber_rounded,
                color: AppColors.adaptiveError(context),
              ),
              title: Text(
                '${v['bloodGroup'] ?? ''} · ${AdminStatusPill.formatLabel('${v['urgency'] ?? ''}')} · ${v['quantity'] ?? 0} units',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${v['hospitalName'] ?? 'Hospital unavailable'}\n${v['reason'] ?? ''}\n$waiting',
              ),
              isThreeLine: true,
              trailing: FilledButton(
                onPressed: () => _review(context, d),
                child: const Text('Review'),
              ),
            ),
          );
        },
      );
    },
  );
}

class AdminVerificationReviewQueue extends StatelessWidget {
  const AdminVerificationReviewQueue({super.key});

  Future<void> _review(BuildContext context, DocumentSnapshot doc) async {
    final note = TextEditingController();
    String decision = 'approved';
    final result = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setState) => AlertDialog(
                  title: Text('Verification: ${doc.id}'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Evidence path: ${doc['evidencePath'] ?? 'not provided'}',
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: decision,
                        items: const [
                          DropdownMenuItem(
                            value: 'approved',
                            child: Text('Approve'),
                          ),
                          DropdownMenuItem(
                            value: 'rejected',
                            child: Text('Reject'),
                          ),
                          DropdownMenuItem(
                            value: 'more_info_needed',
                            child: Text('Request more information'),
                          ),
                        ],
                        onChanged:
                            (v) => setState(() => decision = v ?? decision),
                      ),
                      TextField(
                        controller: note,
                        maxLines: 4,
                        maxLength: 2000,
                        decoration: const InputDecoration(
                          labelText: 'Mandatory review note',
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        if (note.text.trim().isEmpty) return;
                        try {
                          await WorkflowService.call('reviewVerification', {
                            'userId': doc.id,
                            'decision': decision,
                            'note': note.text.trim(),
                          });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(content: Text('Review failed: $e')),
                            );
                          }
                        }
                      },
                      child: const Text('Submit'),
                    ),
                  ],
                ),
          ),
    );
    note.dispose();
    if (result == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Verification review saved.')),
      );
    }
  }

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream:
        FirebaseFirestore.instance
            .collection('verification_requests')
            .where('status', isEqualTo: 'pending')
            .orderBy('submittedAt')
            .limit(50)
            .snapshots(),
    builder: (context, snap) {
      if (snap.hasError) {
        return PremiumErrorState(
          message: AppFeedback.message(snap.error!),
          onRetry: () {},
        );
      }
      if (!snap.hasData) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: PremiumLoading(rows: 4),
        );
      }
      final docs = snap.data!.docs;
      if (docs.isEmpty) {
        return const PremiumEmptyState(
          icon: Icons.verified_user_outlined,
          title: 'No pending verification submissions.',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(24),
        itemCount: docs.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, i) {
          final d = docs[i], v = d.data();
          return AdminPanelCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 10,
              ),
              leading: Icon(
                Icons.verified_user_outlined,
                color: AppColors.adaptiveInfo(context),
              ),
              title: Text(d.id),
              subtitle: Text(
                'Submitted: ${v['submittedAt'] ?? ''}\n${v['evidencePath'] ?? ''}',
              ),
              trailing: FilledButton(
                onPressed: () => _review(context, d),
                child: const Text('Review'),
              ),
            ),
          );
        },
      );
    },
  );
}
