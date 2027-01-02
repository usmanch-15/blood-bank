import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../services/push_navigation_service.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/paged_records.dart';

class NotificationHistoryScreen extends StatelessWidget {
  const NotificationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).notifications)),
      body: AmbientBackdrop(
        child:
            uid == null
                ? Center(child: Text(AppLocalizations.of(context).pleaseSignIn))
                : PagedRecords(
                  query: FirebaseFirestore.instance
                      .collection('notifications')
                      .where('userId', isEqualTo: uid)
                      .orderBy('createdAt', descending: true),
                  itemBuilder: (context, doc) {
                    final d = doc.data();
                    final isRead = d['isRead'] == true;
                    final createdAt = (d['createdAt'] as Timestamp?)?.toDate();
                    final title = (d['title'] ?? '').toString();
                    final body = (d['body'] ?? '').toString();
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                      ),
                      child: DashboardPanel(
                        tint:
                            isRead
                                ? null
                                : c.primaryContainer.withValues(alpha: 0.22),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusMd,
                          ),
                        onTap: () async {
                          try {
                            await doc.reference.update({'isRead': true});
                            await PushNavigationService.instance
                                .openNotification(d['type'], d['relatedId']);
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    AppLocalizations.of(
                                      context,
                                    ).unableToOpenNotification,
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor:
                                  isRead
                                      ? c.surfaceContainerHighest
                                      : c.primaryContainer,
                              child: Icon(
                                isRead
                                    ? Icons.notifications_none_rounded
                                    : Icons.notifications_active_rounded,
                                size: 20,
                                color:
                                    isRead
                                        ? c.onSurfaceVariant
                                        : c.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          title,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall?.copyWith(
                                            fontWeight:
                                                isRead
                                                    ? FontWeight.w600
                                                    : FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      if (!isRead)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          margin: const EdgeInsetsDirectional.only(
                                            start: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: c.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  if (body.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      body,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyMedium?.copyWith(
                                        color: c.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                  if (createdAt != null) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      DateFormat(
                                        'd MMM, h:mm a',
                                      ).format(createdAt.toLocal()),
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall?.copyWith(
                                        color: c.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
