import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../models/misuse_report_model.dart';
import '../../../services/workflow_service.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminWebReports extends StatefulWidget {
  const AdminWebReports({super.key});

  @override
  State<AdminWebReports> createState() => _AdminWebReportsState();
}

class _AdminWebReportsState extends State<AdminWebReports>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _typeFilter = 'All';

  final List<String> _types = [
    'All',
    'fraud',
    'misuse',
    'fake_profile',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _searchController.addListener(
      () => setState(() => _searchQuery = _searchController.text.toLowerCase()),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Stream<List<MisuseReportModel>> _getReports(String status) {
    Query query = FirebaseFirestore.instance.collection('misuse_reports');
    if (status != 'all') {
      query = query.where('status', isEqualTo: status);
    }
    return query.snapshots().map((snap) {
      final reports =
          snap.docs
              .map(
                (d) => MisuseReportModel.fromFirestore(
                  d.data() as Map<String, dynamic>,
                  d.id,
                ),
              )
              .toList();
      reports.sort((a, b) => b.reportedAt.compareTo(a.reportedAt));
      return reports;
    });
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
            eyebrow: 'Safety & Moderation',
            title: 'Misuse Reports',
            subtitle: 'Review and manage user-submitted reports',
            actions: [_buildPendingBadge()],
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
                          constraints.maxWidth > 540
                              ? constraints.maxWidth - 180
                              : constraints.maxWidth,
                      child: _searchField(),
                    ),
                    _dropdownFilter(
                      value: _typeFilter,
                      items: _types,
                      onChanged: (v) => setState(() => _typeFilter = v!),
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
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: c.primary,
              unselectedLabelColor: c.onSurfaceVariant,
              indicatorColor: c.primary,
              indicatorWeight: 3,
              labelStyle: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              tabs: const [
                Tab(text: 'All'),
                Tab(text: 'Pending'),
                Tab(text: 'Investigating'),
                Tab(text: 'Resolved'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildReportList('all'),
              _buildReportList('pending'),
              _buildReportList('investigating'),
              _buildReportList('resolved'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPendingBadge() {
    return StreamBuilder<List<MisuseReportModel>>(
      stream: _getReports('pending'),
      builder: (context, snapshot) {
        final count = snapshot.data?.length ?? 0;
        if (count == 0) return const SizedBox.shrink();
        final errColor = AppColors.adaptiveError(context);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: errColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: errColor.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber, color: errColor, size: 16),
              const SizedBox(width: 6),
              Text(
                '$count Unreviewed Report${count == 1 ? '' : 's'}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: errColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReportList(String status) {
    return StreamBuilder<List<MisuseReportModel>>(
      stream: _getReports(status),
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

        var reports = snapshot.data ?? [];

        if (_searchQuery.isNotEmpty) {
          reports =
              reports
                  .where(
                    (r) =>
                        r.title.toLowerCase().contains(_searchQuery) ||
                        r.description.toLowerCase().contains(_searchQuery),
                  )
                  .toList();
        }

        if (_typeFilter != 'All') {
          reports = reports.where((r) => r.reportType == _typeFilter).toList();
        }

        if (reports.isEmpty) {
          return PremiumEmptyState(
            icon: Icons.report_gmailerrorred_outlined,
            title:
                _searchQuery.isNotEmpty
                    ? 'No reports match your search'
                    : 'No ${status == "all" ? "" : "$status "}reports',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          itemCount: reports.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) => _buildReportCard(reports[i]),
        );
      },
    );
  }

  Widget _buildReportCard(MisuseReportModel report) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final typeColor = _typeColor(context, report.reportType);
    final infoTone = AppColors.adaptiveInfo(context);
    final successTone = AppColors.adaptiveSuccess(context);

    return AdminPanelCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: typeColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(_typeIcon(report.reportType), color: typeColor, size: 20),
        ),
        title: Text(
          report.title,
          style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AdminStatusPill(status: report.status),
              _typeChip(report.reportType, typeColor),
              Text(
                _formatDate(report.reportedAt),
                style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
              ),
            ],
          ),
        ),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              report.description,
              style: t.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
          if (report.adminNotes != null && report.adminNotes!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: infoTone.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.note, color: infoTone, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Admin Note: ${report.adminNotes}',
                      style: t.bodySmall?.copyWith(color: infoTone),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (report.status == 'pending') ...[
                _actionBtn(
                  label: 'Investigate',
                  icon: Icons.search,
                  color: infoTone,
                  onTap:
                      () => _updateReportStatus(
                        report.id,
                        'investigating',
                        report.title,
                      ),
                ),
                _actionBtn(
                  label: 'Dismiss',
                  icon: Icons.close,
                  color: c.onSurfaceVariant,
                  onTap:
                      () => _updateReportStatus(
                        report.id,
                        'dismissed',
                        report.title,
                      ),
                ),
              ] else if (report.status == 'investigating') ...[
                _actionBtn(
                  label: 'Mark Resolved',
                  icon: Icons.check_circle,
                  color: successTone,
                  onTap:
                      () => _updateReportStatus(
                        report.id,
                        'resolved',
                        report.title,
                      ),
                ),
                _actionBtn(
                  label: 'Dismiss',
                  icon: Icons.close,
                  color: c.onSurfaceVariant,
                  onTap:
                      () => _updateReportStatus(
                        report.id,
                        'dismissed',
                        report.title,
                      ),
                ),
              ],
              TextButton.icon(
                onPressed: () => _addAdminNote(report),
                icon: const Icon(Icons.note_add, size: 16),
                label: const Text('Add Note'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 15),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: 0.45)),
      ),
    );
  }

  Widget _typeChip(String type, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        AdminStatusPill.formatLabel(type),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Future<void> _updateReportStatus(
    String id,
    String newStatus,
    String title,
  ) async {
    try {
      await WorkflowService.call('adminAction', {
        'collection': 'misuse_reports',
        'id': id,
        'updates': {'status': newStatus},
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Report "$title" marked as $newStatus'),
            backgroundColor: AdminStatusPill.toneFor(context, newStatus),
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

  void _addAdminNote(MisuseReportModel report) {
    final ctrl = TextEditingController(text: report.adminNotes ?? '');
    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Add Admin Note'),
            content: TextField(
              controller: ctrl,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Write your admin note here...',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    await WorkflowService.call('adminAction', {
                      'collection': 'misuse_reports',
                      'id': report.id,
                      'updates': {'adminNotes': ctrl.text.trim()},
                    });
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                  } catch (e) {
                    if (mounted) {
                      AppFeedback.error(context, e);
                    }
                  }
                },
                child: const Text('Save Note'),
              ),
            ],
          ),
    );
  }

  Color _typeColor(BuildContext context, String type) {
    switch (type) {
      case 'fraud':
        return AppColors.adaptiveError(context);
      case 'misuse':
        return AppColors.adaptiveWarning(context);
      case 'fake_profile':
        return Theme.of(context).colorScheme.tertiary;
      default:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'fraud':
        return Icons.warning;
      case 'misuse':
        return Icons.report;
      case 'fake_profile':
        return Icons.person_off;
      default:
        return Icons.flag;
    }
  }

  Widget _searchField() {
    final c = Theme.of(context).colorScheme;
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search reports...',
        prefixIcon: Icon(Icons.search, color: c.onSurfaceVariant, size: 20),
        isDense: true,
      ),
    );
  }

  Widget _dropdownFilter({
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    final t = Theme.of(context).textTheme;
    return AdminFilterBox(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          icon: const Icon(Icons.keyboard_arrow_down, size: 20),
          items:
              items
                  .map(
                    (i) => DropdownMenuItem(
                      value: i,
                      child: Text(i.replaceAll('_', ' '), style: t.bodySmall),
                    ),
                  )
                  .toList(),
          onChanged: onChanged,
        ),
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
