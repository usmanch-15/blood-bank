import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';
import '../../../models/notification_model.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

class AdminWebNotifications extends StatefulWidget {
  const AdminWebNotifications({super.key});

  @override
  State<AdminWebNotifications> createState() => _AdminWebNotificationsState();
}

class _AdminWebNotificationsState extends State<AdminWebNotifications>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final _titleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  String _targetType = 'all';
  String _notificationType = 'blood_request';
  bool _isSending = false;

  final List<Map<String, dynamic>> _targetOptions = [
    {'value': 'all', 'label': 'All Users', 'icon': Icons.people},
    {'value': 'donor', 'label': 'Donors Only', 'icon': Icons.favorite},
    {
      'value': 'receiver',
      'label': 'Receivers Only',
      'icon': Icons.person_search,
    },
  ];

  final List<Map<String, dynamic>> _typeOptions = [
    {
      'value': 'blood_request',
      'label': 'Blood Request',
      'icon': Icons.bloodtype,
    },
    {'value': 'blood_drive', 'label': 'Blood Drive', 'icon': Icons.campaign},
    {
      'value': 'eligibility',
      'label': 'Eligibility Update',
      'icon': Icons.health_and_safety,
    },
    {'value': 'reward', 'label': 'Reward', 'icon': Icons.stars},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Stream<List<NotificationModel>> _getAllNotifications() {
    return FirebaseFirestore.instance
        .collection('broadcasts')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map(
          (snap) =>
              snap.docs
                  .map((d) => NotificationModel.fromFirestore(d.data(), d.id))
                  .toList(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: AdminPageHeader(
            eyebrow: 'Communications',
            title: 'Notifications',
            subtitle: 'Send broadcast notifications & view history',
          ),
        ),
        const SizedBox(height: 18),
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
                      Icon(Icons.send, size: 16),
                      SizedBox(width: 8),
                      Text('Send Notification'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history, size: 16),
                      SizedBox(width: 8),
                      Text('History'),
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
            children: [_buildComposeTab(), _buildHistoryTab()],
          ),
        ),
      ],
    );
  }

  Widget _buildComposeTab() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 880;
        final composeCard = _buildComposeCard(context);
        final previewCard = _buildPreviewCard(context);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child:
              wide
                  ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: composeCard),
                      const SizedBox(width: 20),
                      Expanded(flex: 2, child: previewCard),
                    ],
                  )
                  : Column(
                    children: [
                      composeCard,
                      const SizedBox(height: 20),
                      previewCard,
                    ],
                  ),
        );
      },
    );
  }

  Widget _buildComposeCard(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return AdminPanelCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Compose Notification',
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 18),
          Text(
            'Target Audience',
            style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children:
                _targetOptions.map((opt) {
                  final isSelected = _targetType == opt['value'];
                  return ChoiceChip(
                    selected: isSelected,
                    avatar: Icon(
                      opt['icon'] as IconData,
                      size: 16,
                      color: isSelected ? c.primary : c.onSurfaceVariant,
                    ),
                    label: Text(opt['label'] as String),
                    onSelected:
                        (_) => setState(
                          () => _targetType = opt['value'] as String,
                        ),
                  );
                }).toList(),
          ),
          const SizedBox(height: 20),
          Text(
            'Notification Type',
            style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                _typeOptions.map((opt) {
                  final isSelected = _notificationType == opt['value'];
                  return ChoiceChip(
                    selected: isSelected,
                    avatar: Icon(
                      opt['icon'] as IconData,
                      size: 15,
                      color: isSelected ? c.primary : c.onSurfaceVariant,
                    ),
                    label: Text(opt['label'] as String),
                    onSelected:
                        (_) => setState(
                          () => _notificationType = opt['value'] as String,
                        ),
                  );
                }).toList(),
          ),
          const SizedBox(height: 20),
          Text(
            'Title',
            style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              hintText: 'e.g. Urgent Blood Needed in Lahore',
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Message Body',
            style: t.labelLarge?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _bodyCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'Write the full notification message here...',
            ),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _isSending ? null : _sendNotification,
              icon:
                  _isSending
                      ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                      : const Icon(Icons.send),
              label: Text(_isSending ? 'Sending...' : 'Send Notification'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewCard(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return AdminPanelCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Preview',
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: c.outlineVariant.withValues(alpha: 0.75),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: c.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.bloodtype,
                        color: c.onPrimaryContainer,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Blood Connect',
                        style: t.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      'now',
                      style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ListenableBuilder(
                  listenable: _titleCtrl,
                  builder:
                      (_, _) => Text(
                        _titleCtrl.text.isEmpty
                            ? 'Notification Title'
                            : _titleCtrl.text,
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color:
                              _titleCtrl.text.isEmpty
                                  ? c.onSurfaceVariant
                                  : c.onSurface,
                        ),
                      ),
                ),
                const SizedBox(height: 4),
                ListenableBuilder(
                  listenable: _bodyCtrl,
                  builder:
                      (_, _) => Text(
                        _bodyCtrl.text.isEmpty
                            ? 'Your message will appear here...'
                            : _bodyCtrl.text,
                        style: t.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _infoRow(
            Icons.people,
            'Target',
            _targetOptions.firstWhere((o) => o['value'] == _targetType)['label']
                as String,
          ),
          const SizedBox(height: 8),
          _infoRow(
            Icons.label,
            'Type',
            _typeOptions.firstWhere(
                  (o) => o['value'] == _notificationType,
                )['label']
                as String,
          ),
        ],
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: c.onSurfaceVariant),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
        ),
        Expanded(
          child: Text(
            value,
            style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab() {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return StreamBuilder<List<NotificationModel>>(
      stream: _getAllNotifications(),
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

        final notifications = snapshot.data ?? [];
        if (notifications.isEmpty) {
          return const PremiumEmptyState(
            icon: Icons.notifications_none,
            title: 'No notifications sent yet',
          );
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${notifications.length} notification${notifications.length == 1 ? '' : 's'}',
                  style: t.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: AdminPanelCard(
                  width: double.infinity,
                  padding: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: ListView.separated(
                      itemCount: notifications.length,
                      separatorBuilder:
                          (_, _) => Divider(
                            height: 1,
                            color: c.outlineVariant.withValues(alpha: 0.65),
                          ),
                      itemBuilder:
                          (_, i) => _buildNotificationTile(notifications[i]),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildNotificationTile(NotificationModel n) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final typeColor = _notifTypeColor(context, n.type);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: typeColor.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(_notifTypeIcon(n.type), color: typeColor, size: 20),
      ),
      title: Text(
        n.title,
        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 3),
          Text(
            n.body,
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  AdminStatusPill.formatLabel(n.type),
                  style: t.labelSmall?.copyWith(
                    color: typeColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                _formatDate(n.createdAt),
                style: t.labelSmall?.copyWith(color: c.onSurfaceVariant),
              ),
              Icon(
                n.isRead ? Icons.done_all : Icons.done,
                size: 14,
                color:
                    n.isRead
                        ? AppColors.adaptiveInfo(context)
                        : c.onSurfaceVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _sendNotification() async {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();

    if (title.isEmpty || body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please fill in both title and message'),
          backgroundColor: AppColors.adaptiveWarning(context),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSending = true);

    try {
      final db = FirebaseFirestore.instance;

      await db.collection('broadcasts').add({
        'title': title,
        'body': body,
        'status': 'pending',
        'audience':
            _targetType == 'donor'
                ? 'donors'
                : _targetType == 'receiver'
                ? 'receivers'
                : 'all',
        'userId': _targetType,
        'type': 'adminAnnouncements',
        'messageType': _notificationType,
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        _titleCtrl.clear();
        _bodyCtrl.clear();
        setState(() {
          _isSending = false;
          _targetType = 'all';
          _notificationType = 'blood_request';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Announcement queued for server delivery.'),
            backgroundColor: AppColors.adaptiveSuccess(context),
            behavior: SnackBarBehavior.floating,
          ),
        );

        _tabController.animateTo(1);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      AppFeedback.error(context, e);
    }
  }

  Color _notifTypeColor(BuildContext context, String type) {
    switch (type) {
      case 'blood_request':
        return AppColors.adaptiveError(context);
      case 'blood_drive':
        return AppColors.adaptiveWarning(context);
      case 'eligibility':
        return AppColors.adaptiveSuccess(context);
      case 'reward':
        return Theme.of(context).colorScheme.tertiary;
      default:
        return AppColors.adaptiveInfo(context);
    }
  }

  IconData _notifTypeIcon(String type) {
    switch (type) {
      case 'blood_request':
        return Icons.bloodtype;
      case 'blood_drive':
        return Icons.campaign;
      case 'eligibility':
        return Icons.health_and_safety;
      case 'reward':
        return Icons.stars;
      default:
        return Icons.notifications;
    }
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
