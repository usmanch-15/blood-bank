import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';

class AppDecorations {
  AppDecorations._();

  static List<BoxShadow> boxShadow({
    Color color = AppColors.shadowLight,
    double blurRadius = 10,
    Offset offset = const Offset(0, 2),
  }) {
    return [BoxShadow(color: color, blurRadius: blurRadius, offset: offset)];
  }

  static BoxDecoration panelDecoration(
    BuildContext context, {
    Color? backgroundColor,
    Color? borderColor,
    double radius = AppSpacing.radiusLg,
    bool withShadow = true,
  }) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    return BoxDecoration(
      color: backgroundColor ?? c.surfaceContainerLow,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? c.outlineVariant.withValues(alpha: 0.65),
      ),
      boxShadow:
          withShadow && isLight
              ? boxShadow(color: AppColors.shadowLight, blurRadius: 12)
              : null,
    );
  }

  static BoxDecoration cardDecoration({
    Color? backgroundColor,
    double radius = AppSpacing.radiusLg,
    bool withShadow = true,
  }) {
    return BoxDecoration(
      color: backgroundColor ?? AppColors.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: AppColors.border.withValues(alpha: 0.85)),
      boxShadow: withShadow ? boxShadow() : null,
    );
  }

  static BoxDecoration gradientDecoration({
    required Gradient gradient,
    double radius = AppSpacing.radiusLg,
    bool withShadow = true,
  }) {
    return BoxDecoration(
      gradient: gradient,
      borderRadius: BorderRadius.circular(radius),
      boxShadow:
          withShadow
              ? boxShadow(
                color: AppColors.shadowMedium,
                blurRadius: 14,
                offset: const Offset(0, 4),
              )
              : null,
    );
  }

  static BoxDecoration roundedDecoration({
    required Color color,
    double radius = AppSpacing.radiusMd,
    Color? borderColor,
    double borderWidth = 1,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border:
          borderColor != null
              ? Border.all(color: borderColor, width: borderWidth)
              : null,
    );
  }
}
