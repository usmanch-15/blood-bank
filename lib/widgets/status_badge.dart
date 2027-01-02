import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

enum BadgeStatus { verified, pending, rejected, accepted, completed, info, custom }

class StatusBadge extends StatelessWidget {
  final BadgeStatus status;
  final String? customLabel;
  final Color? customColor;
  final IconData? icon;

  const StatusBadge({
    super.key,
    required this.status,
    this.customLabel,
    this.customColor,
    this.icon,
  }) : assert(
         status != BadgeStatus.custom ||
             (customLabel != null && customColor != null),
         'BadgeStatus.custom requires both customLabel and customColor',
       );

  const StatusBadge.verified({super.key})
    : status = BadgeStatus.verified,
      customLabel = null,
      customColor = null,
      icon = null;

  const StatusBadge.pending({super.key})
    : status = BadgeStatus.pending,
      customLabel = null,
      customColor = null,
      icon = null;

  const StatusBadge.rejected({super.key})
    : status = BadgeStatus.rejected,
      customLabel = null,
      customColor = null,
      icon = null;

  const StatusBadge.accepted({super.key, String? label})
    : status = BadgeStatus.accepted,
      customLabel = label,
      customColor = null,
      icon = null;

  const StatusBadge.completed({super.key, String? label})
    : status = BadgeStatus.completed,
      customLabel = label,
      customColor = null,
      icon = null;

  const StatusBadge.info({super.key, required String label})
    : status = BadgeStatus.info,
      customLabel = label,
      customColor = null,
      icon = null;

  String get _label {
    switch (status) {
      case BadgeStatus.verified:
        return customLabel ?? 'Verified';
      case BadgeStatus.pending:
        return customLabel ?? 'Pending';
      case BadgeStatus.rejected:
        return customLabel ?? 'Rejected';
      case BadgeStatus.accepted:
        return customLabel ?? 'Accepted';
      case BadgeStatus.completed:
        return customLabel ?? 'Completed';
      case BadgeStatus.info:
        return customLabel ?? 'Info';
      case BadgeStatus.custom:
        return customLabel!;
    }
  }

  Color _color(BuildContext context) {
    switch (status) {
      case BadgeStatus.verified:
      case BadgeStatus.accepted:
      case BadgeStatus.completed:
        return AppColors.adaptiveSuccess(context);
      case BadgeStatus.pending:
        return AppColors.adaptiveWarning(context);
      case BadgeStatus.rejected:
        return AppColors.adaptiveError(context);
      case BadgeStatus.info:
        return AppColors.adaptiveInfo(context);
      case BadgeStatus.custom:
        return customColor!;
    }
  }

  IconData get _icon {
    if (icon != null) return icon!;
    switch (status) {
      case BadgeStatus.verified:
      case BadgeStatus.completed:
        return Icons.check_circle_rounded;
      case BadgeStatus.accepted:
        return Icons.handshake_rounded;
      case BadgeStatus.pending:
        return Icons.schedule_rounded;
      case BadgeStatus.rejected:
        return Icons.cancel_rounded;
      case BadgeStatus.info:
        return Icons.info_rounded;
      case BadgeStatus.custom:
        return Icons.label_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: _label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.45 : 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icon, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                _label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Blood group pill — A+, O-, etc. Locked to LTR so signs never invert in RTL.
class BloodTypeBadge extends StatelessWidget {
  final String bloodGroup;
  final double fontSize;

  const BloodTypeBadge({
    super.key,
    required this.bloodGroup,
    this.fontSize = 13,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 3,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
      ),
      child: Text(
        bloodGroup,
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Canonical urgency badge shared across cards, forms, and map sheets.
class UrgencyBadge extends StatelessWidget {
  final String urgency;

  const UrgencyBadge({super.key, required this.urgency});

  Color _color(BuildContext context) {
    switch (urgency.toLowerCase()) {
      case 'critical':
      case 'life_threatening':
        return AppColors.adaptiveError(context);
      case 'urgent':
        return AppColors.adaptiveWarning(context);
      default:
        return AppColors.adaptiveSuccess(context);
    }
  }

  IconData get _icon {
    switch (urgency.toLowerCase()) {
      case 'critical':
      case 'life_threatening':
        return Icons.priority_high_rounded;
      case 'urgent':
        return Icons.warning_amber_rounded;
      default:
        return Icons.schedule_rounded;
    }
  }

  String get _displayLabel {
    if (urgency.toLowerCase() == 'life_threatening') return 'Critical';
    return urgency;
  }

  @override
  Widget build(BuildContext context) {
    final color = _color(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: _displayLabel,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2,
          vertical: 4,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
          border: Border.all(
            color: color.withValues(alpha: isDark ? 0.45 : 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_icon, size: 13, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                _displayLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
