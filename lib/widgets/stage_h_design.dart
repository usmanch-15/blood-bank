import 'package:flutter/material.dart';
import '../constants/app_spacing.dart';
import '../constants/app_theme.dart';

/// Small, dependency-free Stage H primitives aligned with the unified design system.
class StageHSpacing {
  static const page = EdgeInsets.all(AppSpacing.lg);
  static const section = EdgeInsets.only(
    top: AppSpacing.xxl,
    bottom: AppSpacing.sm,
  );
}

class StageHCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const StageHCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      padding: padding,
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
        border: Border.all(color: c.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: child,
    );
  }
}

class StageHStatusChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  const StageHStatusChip({
    super.key,
    required this.label,
    required this.icon,
    this.color,
  });
  @override
  Widget build(BuildContext context) {
    final tone = color ?? Theme.of(context).colorScheme.primary;
    return Semantics(
      label: label,
      child: Chip(
        avatar: Icon(icon, size: AppSpacing.iconSm + 1, color: tone),
        label: Text(label, style: AppTypography.caption(context, color: tone)),
        side: BorderSide(color: tone.withValues(alpha: 0.45)),
      ),
    );
  }
}

class StageHPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  const StageHPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
    height: AppSpacing.touchTargetMin,
    child:
        icon == null
            ? FilledButton(onPressed: onPressed, child: Text(label))
            : FilledButton.icon(
              onPressed: onPressed,
              icon: Icon(icon),
              label: Text(label),
            ),
  );
}
