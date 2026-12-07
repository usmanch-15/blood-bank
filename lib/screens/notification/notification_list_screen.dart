import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../models/notification_model.dart';
import '../../services/firestore_service.dart';
import '../donor/widgets/donor_widgets.dart';
import 'blood_drive_alerts_screen.dart';
import 'notification_navigation.dart';
import 'notification_routing.dart';
import '../../l10n/app_localizations.dart';

/// Inbox of `notifications` for the signed-in user (newest 50).
class NotificationListScreen extends StatefulWidget {
  const NotificationListScreen({super.key});

  @override
  State<NotificationListScreen> createState() => _NotificationListScreenState();
}

class _NotificationListScreenState extends State<NotificationListScreen> {
  final _db = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<List<NotificationModel>>? _stream = _uid == null
      ? null
      : _db.streamNotifications(_uid);
  List<NotificationModel> _latest = const [];
  bool _markingAll = false;

  Future<void> _open(NotificationModel n) async {
    final navigator = Navigator.of(context);
    if (!n.read) {
      // Best effort: the tap still navigates if this fails (e.g. offline).
      _db.markNotificationRead(n.id).catchError((Object _) {});
    }
    final target = notificationTargetFor(n.type, n.data);
    if (!openNotificationTarget(navigator, target) && mounted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            n.title.isEmpty ? context.l10n.t('notif.fallbackTitle') : n.title,
          ),
          content: Text(n.body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.l10n.t('common.close')),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _markAllRead() async {
    final unread = _latest.where((n) => !n.read).toList();
    if (unread.isEmpty) return;
    setState(() => _markingAll = true);
    try {
      await Future.wait(unread.map((n) => _db.markNotificationRead(n.id)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.m(friendlyError(e)))),
        );
      }
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'sos_alert':
      case 'sos_update':
        return Icons.sos;
      case 'new_request':
      case 'invitation':
        return Icons.bloodtype;
      case 'donor_accepted':
      case 'donor_agreed':
      case 'donor_ready':
        return Icons.volunteer_activism;
      case 'donor_withdrew':
      case 'donor_released':
      case 'request_expired':
        return Icons.event_busy;
      case 'donation_confirmed':
        return Icons.verified;
      case 'eligible_again':
      case 'appointment_reminder':
        return Icons.event_available;
      case 'request_review':
        return Icons.rule;
      default:
        return Icons.notifications;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stream = _stream;
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('notif.title')),
        actions: [
          IconButton(
            tooltip: l.t('drives.title'),
            icon: const Icon(Icons.event),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const BloodDriveAlertsScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: l.t('notif.markAllRead'),
            icon: _markingAll
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.done_all),
            onPressed: _markingAll ? null : _markAllRead,
          ),
        ],
      ),
      body: stream == null
          ? EmptyState(
              icon: Icons.lock_outline,
              title: l.t('notif.signInAgain'),
            )
          : StreamBuilder<List<NotificationModel>>(
              stream: stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: l.m(friendlyError(snap.error)),
                    onRetry: () => setState(
                      () => _stream = _db.streamNotifications(_uid!),
                    ),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data!;
                _latest = items;
                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.notifications_none,
                    title: l.t('notif.empty'),
                    message: l.t('notif.emptyBody'),
                  );
                }
                return ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final n = items[i];
                    return ListTile(
                      tileColor: n.read
                          ? null
                          : AppColors.primaryRed.withValues(alpha: 0.05),
                      leading: ExcludeSemantics(
                        child: CircleAvatar(
                          backgroundColor: AppColors.primaryRed.withValues(
                            alpha: 0.12,
                          ),
                          child: Icon(
                            _iconFor(n.type),
                            color: AppColors.primaryRed,
                          ),
                        ),
                      ),
                      title: Text(
                        n.title.isEmpty ? l.t('notif.fallbackTitle') : n.title,
                        style: TextStyle(
                          fontWeight: n.read
                              ? FontWeight.normal
                              : FontWeight.bold,
                        ),
                      ),
                      subtitle: Text(
                        '${n.body}\n${DateFormat('d MMM, h:mm a', l.localeName).format(n.createdAt)}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      trailing: n.read
                          ? null
                          : Icon(
                              Icons.circle,
                              size: 10,
                              color: AppColors.primaryRed,
                              semanticLabel: l.t('notif.unread'),
                            ),
                      onTap: () => _open(n),
                    );
                  },
                );
              },
            ),
    );
  }
}
