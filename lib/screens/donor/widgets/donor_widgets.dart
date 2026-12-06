import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../constants/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/enum_labels.dart';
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
            color: AppColors.readableOn(color, Theme.of(context).brightness),
            fontSize: 12,
            fontWeight: FontWeight.w600),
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
        semanticsLabel: context.l10n.t('donor.bloodGroupBadge',
            {'group': (group == null || group!.isEmpty) ? '?' : group!}),
        textScaler: TextScaler.noScaling, // fixed-size circle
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
            ExcludeSemantics(
                child: Icon(icon, size: 56, color: AppColors.textLight)),
            const SizedBox(height: 12),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
      title: context.l10n.t('donor.errorTitle'),
      message: message,
      action: onRetry == null
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.t('common.tryAgain')),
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

/// Localised "3.4 km away" (same rounding as [formatDistance]); '' if unknown.
String localizedDistance(BuildContext context, double? km) {
  if (km == null) return '';
  final l = context.l10n;
  if (km < 1) return l.t('donor.distance.lessThan1');
  final v = km < 10 ? km.toStringAsFixed(1) : '${km.round()}';
  return l.t('donor.distance.away', {'km': v});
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
          tooltip: count > 0
              ? context.l10n.t('donor.notificationsUnread', {'count': count})
              : context.l10n.t('donor.notifications'),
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
    final dist = localizedDistance(context, distanceKm);
    final l = context.l10n;
    final needBy =
        DateFormat('d MMM, h:mm a', l.localeName).format(request.requiredBy);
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
                              ? l.t('donor.hospitalNotSpecified')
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
                            l.tp('donor.unitsNeeded', request.unitsNeeded,
                                {'remaining': remaining}),
                          ].join(' · '),
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                        ),
                        Text(l.t('donor.neededBy', {'date': needBy}),
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                      ],
                    ),
                  ),
                  trailing ??
                      StatusChip(
                        label: request.isSos ? l.t('common.sos') : l.urgency(u),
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
                // Wraps instead of overflowing with long (Urdu) labels or
                // large text scales.
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 4,
                  children: actions!,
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
  final l = context.l10n;
  final hospital = request?.hospitalName ?? '';
  final group = request?.bloodGroup ?? '';
  final commit = group.isEmpty
      ? (hospital.isEmpty
          ? l.t('donor.accept.commit')
          : l.t('donor.accept.commitAt', {'hospital': hospital}))
      : (hospital.isEmpty
          ? l.t('donor.accept.commitGroup', {'group': group})
          : l.t('donor.accept.commitGroupAt',
              {'group': group, 'hospital': hospital}));
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.t('donor.accept.title')),
      content: Text('$commit\n\n${l.t('donor.accept.rules')}'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('donor.accept.notNow'))),
        ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('donor.accept.action'))),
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
          ? l.m(e.message)
          : '${l.t('donor.accept.failed')} ${l.m(friendlyError(e))}'),
      backgroundColor: AppColors.error,
    ));
    return false;
  }
  messenger.showSnackBar(SnackBar(
    content: Text(l.t('donor.accept.done')),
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
  final l = context.l10n;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.t('donor.decline.title')),
      content: Text(l.t('donor.decline.body')),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('donor.decline.keep'))),
        TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('donor.decline.action'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await (functions ?? FunctionsService()).declineRequest(requestId);
    messenger.showSnackBar(SnackBar(content: Text(l.t('donor.decline.done'))));
    return true;
  } catch (e) {
    messenger.showSnackBar(SnackBar(
      content: Text(l.m(friendlyError(e))),
      backgroundColor: AppColors.error,
    ));
    return false;
  }
}
