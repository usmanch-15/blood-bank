import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

String dashboardText(BuildContext context, String en, String ur) =>
    Localizations.localeOf(context).languageCode == 'ur' ? ur : en;

EdgeInsets dashboardInsets(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final horizontal = width > 760 ? (width - 720) / 2 : 16.0;
  return EdgeInsets.fromLTRB(horizontal, 12, horizontal, 28);
}

class DashboardPanel extends StatelessWidget {
  final Widget child;
  final Color? tint;
  final Color? borderColor;
  const DashboardPanel({
    super.key,
    required this.child,
    this.tint,
    this.borderColor,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: tint ?? c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(
          color: borderColor ?? c.outlineVariant.withValues(alpha: .65),
        ),
        boxShadow:
            isLight
                ? [
                  BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 12,
                    offset: const Offset(0, 2),
                  ),
                ]
                : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
}

class MetricStatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? accent;
  final VoidCallback? onTap;
  const MetricStatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tone = accent ?? c.primary;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Material(
      color: c.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
            border: Border.all(color: c.outlineVariant.withValues(alpha: .65)),
            boxShadow:
                isLight
                    ? [
                      BoxShadow(
                        color: AppColors.shadowLight,
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ]
                    : null,
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: tone, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardErrorPanel extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const DashboardErrorPanel({
    super.key,
    required this.message,
    this.onRetry,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DashboardPanel(
      tint: c.errorContainer.withValues(alpha: .18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline_rounded, color: c.error, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: c.onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class DashboardHeading extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onTap;
  const DashboardHeading(this.title, {super.key, this.action, this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        if (action != null) TextButton(onPressed: onTap, child: Text(action!)),
      ],
    ),
  );
}

class DashboardAction extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  const DashboardAction({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: c.outlineVariant.withValues(alpha: .55)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: c.primaryContainer,
                  child: Icon(icon, color: c.onPrimaryContainer),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OpportunityCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final VoidCallback onTap;
  final String? action;
  const OpportunityCard({
    super.key,
    required this.data,
    required this.onTap,
    this.action,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final rawDate = data['requiredBy'];
    final date =
        rawDate is Timestamp
            ? rawDate.toDate()
            : rawDate is num
            ? DateTime.fromMillisecondsSinceEpoch(rawDate.toInt())
            : null;
    final distance = data['distanceKm'];
    final urgency = (data['urgency'] ?? 'normal').toString();
    final urgent = ['critical', 'urgent', 'life_threatening'].contains(urgency);
    final units = data['remainingUnits'] ?? data['quantity'] ?? 1;
    final urgencyLabel = switch (urgency) {
      'critical' => dashboardText(context, 'Critical', 'انتہائی فوری'),
      'life_threatening' => dashboardText(context, 'Critical', 'انتہائی فوری'),
      'urgent' => dashboardText(context, 'Urgent', 'فوری'),
      _ => dashboardText(context, 'Normal', 'معمول'),
    };
    final status =
        (data['responseStatus'] ?? data['status'] ?? 'pending').toString();
    final statusLabel = switch (status) {
      'accepted' => dashboardText(context, 'Accepted', 'قبول شدہ'),
      'agreed' => dashboardText(context, 'Arranged', 'طے شدہ'),
      'awaiting_confirmation' => dashboardText(
        context,
        'Awaiting confirmation',
        'تصدیق کا انتظار',
      ),
      'completed' || 'fulfilled' => dashboardText(context, 'Completed', 'مکمل'),
      'cancelled' => dashboardText(context, 'Cancelled', 'منسوخ'),
      'expired' => dashboardText(context, 'Expired', 'مدت ختم'),
      'withdrawn' => dashboardText(context, 'Withdrawn', 'واپس لی گئی'),
      'partially_fulfilled' => dashboardText(
        context,
        'Partially fulfilled',
        'جزوی طور پر مکمل',
      ),
      _ => dashboardText(context, 'Open request', 'کھلی درخواست'),
    };
    return DashboardPanel(
      borderColor: urgent ? c.error.withValues(alpha: 0.45) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '${data['bloodGroup'] ?? '—'}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: c.onPrimaryContainer,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  (data['hospitalName'] ?? '').toString().isEmpty
                      ? dashboardText(
                        context,
                        'Blood request',
                        'خون کی درخواست',
                      )
                      : data['hospitalName'].toString(),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color:
                        urgent
                            ? c.errorContainer
                            : c.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                  ),
                  child: Text(
                    urgencyLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: urgent ? c.onErrorContainer : c.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: c.primaryContainer.withValues(alpha: .65),
              borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
            ),
            child: Text(
              statusLabel,
              style: TextStyle(
                fontSize: 12,
                color: c.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.water_drop_outlined,
                    size: 16,
                    color: c.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      dashboardText(
                        context,
                        '$units unit(s) remaining',
                        '$units یونٹ باقی',
                      ),
                      style: TextStyle(color: c.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              if (distance is num)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.place_outlined,
                      size: 16,
                      color: c.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        dashboardText(
                          context,
                          'Approx. ${distance.toStringAsFixed(0)} km',
                          'تقریباً ${distance.toStringAsFixed(0)} کلومیٹر',
                        ),
                        style: TextStyle(color: c.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (date != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '${dashboardText(context, 'Required by', 'درکار وقت')}: ${DateFormat('d MMM, h:mm a', Localizations.localeOf(context).languageCode).format(date.toLocal())}',
                style: TextStyle(color: c.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text(
                action ??
                    dashboardText(context, 'View request', 'درخواست دیکھیں'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
