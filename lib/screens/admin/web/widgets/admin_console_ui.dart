import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../constants/app_colors.dart';
import '../../../../constants/app_spacing.dart';
import '../../../../constants/app_theme.dart';

/// Shared theme-aware UI primitives for the Blood Connect Admin Web Console.
class AdminPageHeader extends StatelessWidget {
  final String? eyebrow;
  final String title;
  final String? subtitle;
  final bool live;
  final List<Widget> actions;

  const AdminPageHeader({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
    this.live = false,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppSpacing.lg,
      runSpacing: AppSpacing.sm,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null || live)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (eyebrow != null)
                        Text(
                          eyebrow!.toUpperCase(),
                          style: AppTypography.caption(context).copyWith(
                            color: c.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                          ),
                        ),
                      if (live) ...[
                        if (eyebrow != null) const SizedBox(width: AppSpacing.sm),
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: AppColors.adaptiveSuccess(context),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs + 1),
                        Text(
                          'Live',
                          style: AppTypography.caption(context).copyWith(
                            color: AppColors.adaptiveSuccess(context),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              Text(
                title,
                style: AppTypography.display(context).copyWith(fontSize: 22),
              ),
              if (subtitle != null && subtitle!.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  subtitle!,
                  style: AppTypography.body(context, color: c.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        if (actions.isNotEmpty)
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: actions,
          ),
      ],
    );
  }
}

/// Restrained translucent glass surface reserved for Admin header/overlay bars.
class AdminGlassBar extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const AdminGlassBar({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding:
              padding ??
              const EdgeInsets.symmetric(
                horizontal: AppSpacing.xxl,
                vertical: AppSpacing.sm,
              ),
          decoration: BoxDecoration(
            color: AppTheme.glassFill(context),
            border: Border(
              bottom: BorderSide(color: AppTheme.glassBorder(context)),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Subtle ambient radial glow card reserved for Admin Overview & Analytics headers.
class AdminAmbientHero extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const AdminAmbientHero({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: isLight ? c.surface : c.surfaceContainerLow,
        gradient: RadialGradient(
          center:
              Directionality.of(context) == TextDirection.rtl
                  ? Alignment.topLeft
                  : Alignment.topRight,
          radius: 1.5,
          colors: [
            AppTheme.ambientCrimson(context),
            isLight ? c.surface : c.surfaceContainerLow,
          ],
          stops: const [0.0, 0.85],
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: c.primary.withValues(alpha: 0.2)),
        boxShadow:
            isLight
                ? [
                  BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
                : null,
      ),
      child: child,
    );
  }
}

class AdminPanelCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double? width;

  const AdminPanelCard({
    super.key,
    required this.child,
    this.padding,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      width: width,
      padding: padding ?? const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isLight ? c.surface : c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.75)),
        boxShadow:
            isLight
                ? [
                  BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
                : null,
      ),
      child: child,
    );
  }
}

class AdminMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final double width;

  const AdminMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.width = 205,
  });

  @override
  Widget build(BuildContext context) {
    return AdminPanelCard(
      width: width,
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            value,
            style: AppTypography.display(context).copyWith(
              fontSize: 24,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label.toUpperCase(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.caption(context).copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class AdminStatusPill extends StatelessWidget {
  final String status;
  const AdminStatusPill({super.key, required this.status});

  static Color toneFor(BuildContext context, String rawStatus) {
    final s = rawStatus.trim().toLowerCase();
    switch (s) {
      case 'approved':
      case 'fulfilled':
      case 'completed':
      case 'active':
      case 'resolved':
      case 'live':
        return AppColors.adaptiveSuccess(context);
      case 'accepted':
      case 'agreed':
      case 'investigating':
      case 'scheduled':
        return AppColors.adaptiveInfo(context);
      case 'pending':
      case 'pending_review':
      case 'open':
      case 'partially_fulfilled':
        return AppColors.adaptiveWarning(context);
      case 'rejected':
      case 'suspended':
      case 'cancelled':
      case 'expired':
      case 'dismissed':
      case 'critical':
        return AppColors.adaptiveError(context);
      default:
        return Theme.of(context).colorScheme.onSurfaceVariant;
    }
  }

  static String formatLabel(String rawStatus) {
    final cleaned = rawStatus.trim().replaceAll('_', ' ');
    if (cleaned.isEmpty) return 'Unknown';
    return cleaned
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final color = toneFor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        formatLabel(status),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AdminFilterBox extends StatelessWidget {
  final Widget child;
  const AdminFilterBox({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isLight ? c.surface : c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.75)),
      ),
      child: child,
    );
  }
}

Future<bool> showAdminConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final c = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(cancelLabel),
            ),
            FilledButton(
              style:
                  destructive
                      ? FilledButton.styleFrom(
                        backgroundColor: c.error,
                        foregroundColor: c.onError,
                      )
                      : null,
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirmLabel),
            ),
          ],
        ),
  );
  return result == true;
}
