import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../constants/app_colors.dart';
import '../../../models/blood_request_model.dart';
import '../../../models/enums.dart';
import '../../../services/firestore_service.dart';
import '../../../services/functions_service.dart';
import '../../notification/notification_list_screen.dart';
import '../donor_logic.dart';
import '../donor_navigation.dart';

Color urgencyColor(Urgency u) {
  switch (u) {
    case Urgency.critical:
      return AppColors.error;
    case Urgency.urgent:
      return AppColors.warning;
    case Urgency.normal:
      return AppColors.info;
    case Urgency.low:
      return AppColors.textSecondary;
  }
}

Color commitmentColor(CommitmentStatus s) {
  switch (s) {
    case CommitmentStatus.accepted:
      return AppColors.info;
    case CommitmentStatus.agreed:
      return AppColors.secondaryBlue;
    case CommitmentStatus.awaitingConfirmation:
      return AppColors.warning;
    case CommitmentStatus.completed:
      return AppColors.success;
    case CommitmentStatus.declined:
    case CommitmentStatus.withdrawn:
    case CommitmentStatus.released:
      return AppColors.textSecondary;
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(
            color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class BloodGroupBadge extends StatelessWidget {
  const BloodGroupBadge(this.group, {super.key, this.size = 44});
  final String? group;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primaryRed,
        shape: BoxShape.circle,
      ),
      child: Text(
        (group == null || group!.isEmpty) ? '?' : group!,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: size * 0.32,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: AppColors.textLight),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.textSecondary)),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off,
      title: 'Something went wrong',
      message: message,
      action: onRetry == null
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
    );
  }
}

/// Friendly text for an error from a stream / future.
String friendlyError(Object? e) {
  if (e is ServerActionException) return e.message;
  if (e is FirestoreServiceException) return e.message;
  final s = e.toString();
  if (s.contains('permission-denied')) {
    return 'You do not have permission to view this.';
  }
  if (s.contains('failed-precondition') || s.contains('requires an index')) {
    return 'This list is being prepared on the server. Please try again shortly.';
  }
  if (s.contains('unavailable') || s.contains('network')) {
    return 'You appear to be offline. Check your connection.';
  }
  return 'Please try again.';
}

/// Notifications bell with unread badge → inbox.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: FirestoreService().streamNotifications(uid),
      builder: (context, snap) {
        final count = snap.hasData ? unreadCount(snap.data!) : 0;
        return IconButton(
          tooltip: 'Notifications',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => const NotificationListScreen())),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 49 ? '50+' : '$count'),
            child: const Icon(Icons.notifications_outlined),
          ),
        );
      },
    );
  }
}

/// Compact card for a blood request.
class RequestCard extends StatelessWidget {
  const RequestCard({
    super.key,
    required this.request,
    this.distanceKm,
    this.subtitle,
    this.trailing,
    this.actions,
    this.onTap,
  });

  final BloodRequestModel request;
  final double? distanceKm;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget>? actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final u = request.urgencyLevel;
    final dist = formatDistance(distanceKm);
    final needBy = DateFormat('d MMM, h:mm a').format(request.requiredBy);
    final remaining = request.unitsRemaining;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BloodGroupBadge(request.bloodGroup),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.hospitalName.isEmpty
                              ? 'Hospital not specified'
                              : request.hospitalName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (dist.isNotEmpty) dist,
                            '$remaining of ${request.unitsNeeded} unit${request.unitsNeeded == 1 ? '' : 's'} needed',
                          ].join(' · '),
                          style: const TextStyle(
                              color: AppColors.textSecondary, fontSize: 13),
                        ),
                        Text('Needed by $needBy',
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 12)),
                      ],
                    ),
                  ),
                  trailing ??
                      StatusChip(
                        label: request.isSos ? 'SOS' : u.label,
                        color: urgencyColor(u),
                      ),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 8),
                Text(subtitle!, style: const TextStyle(fontSize: 13)),
              ],
              if (actions != null && actions!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions!.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      actions![i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Confirm → `acceptRequest` → open tracking. Returns true on success.
Future<bool> acceptRequestFlow(
  BuildContext context, {
  required String requestId,
  BloodRequestModel? request,
  FunctionsService? functions,
}) async {
  final where = request == null || request.hospitalName.isEmpty
      ? ''
      : ' at ${request.hospitalName}';
  final group = request?.bloodGroup ?? '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Accept this request?'),
      content: Text(
        'You are committing to donate ONE unit${group.isEmpty ? '' : ' of $group blood'}$where.\n\n'
        '• You can hold only one active commitment at a time.\n'
        '• The requester\'s contact number is shared with you after you accept.\n'
        '• If your plans change, withdraw quickly so someone else can help.',
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Not now')),
        ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Accept and donate')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;

  final messenger = ScaffoldMessenger.of(context);
  try {
    await (functions ?? FunctionsService()).acceptRequest(requestId);
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(e is ServerActionException
          ? e.message
          : 'Could not accept the request. ${friendlyError(e)}'),
      backgroundColor: AppColors.error,
    ));
    return false;
  }
  messenger.showSnackBar(const SnackBar(
    content: Text('Thank you! You have committed one unit.'),
    backgroundColor: AppColors.success,
  ));
  if (context.mounted) await openRequestTracking(context, requestId);
  return true;
}

/// Confirm → `declineRequest`. Returns true on success.
Future<bool> declineRequestFlow(
  BuildContext context, {
  required String requestId,
  FunctionsService? functions,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Decline this request?'),
      content: const Text(
          'It will be hidden from your list. The requester is not told who declined.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep it')),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Decline')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await (functions ?? FunctionsService()).declineRequest(requestId);
    messenger.showSnackBar(const SnackBar(content: Text('Request declined.')));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(friendlyError(e)),
      backgroundColor: AppColors.error,
    ));
    return false;
  }
}
