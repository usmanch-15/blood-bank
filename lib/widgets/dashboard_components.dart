import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../constants/app_theme.dart';
import '../utils/app_animations.dart';

String dashboardText(BuildContext context, String en, String ur) =>
    Localizations.localeOf(context).languageCode == 'ur' ? ur : en;

EdgeInsets dashboardInsets(
  BuildContext context, {
  double bottom = AppSpacing.xxxl,
}) {
  final width = MediaQuery.sizeOf(context).width;
  final horizontal =
      width > AppSpacing.maxContentWidth + AppSpacing.xxxl
          ? (width - AppSpacing.maxContentWidth) / 2
          : AppSpacing.lg;
  return EdgeInsets.fromLTRB(horizontal, AppSpacing.lg, horizontal, bottom);
}

/// Subtle ambient radial glow rendered behind selected hero sections or screens.
class AmbientBackdrop extends StatelessWidget {
  final Widget child;
  final Color? glowColor;
  final AlignmentGeometry alignment;
  final double radius;

  const AmbientBackdrop({
    super.key,
    required this.child,
    this.glowColor,
    this.alignment = AlignmentDirectional.topEnd,
    this.radius = 1.25,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tint = glowColor ?? AppTheme.ambientCrimson(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        gradient: RadialGradient(
          center: alignment.resolve(Directionality.of(context)),
          radius: radius,
          colors: [tint, c.surface.withValues(alpha: 0.0)],
          stops: const [0.0, 0.72],
        ),
      ),
      child: child,
    );
  }
}

/// Controlled layered glassmorphism surface with crisp hairline borders.
/// Use selectively on floating navigation, map overlays, and floating controls.
class GlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double blurSigma;

  const GlassSurface({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.margin,
    this.blurSigma = 12,
  });

  @override
  Widget build(BuildContext context) {
    final radius = borderRadius ?? BorderRadius.circular(AppSpacing.radiusXl);
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color:
                isLight
                    ? AppColors.shadowMedium
                    : Colors.black.withValues(alpha: 0.36),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: AppTheme.glassFill(context),
              borderRadius: radius,
              border: Border.all(
                color: AppTheme.glassBorder(context),
                width: 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Floating glassmorphic bottom navigation dock for Donor and Receiver homes.
class FloatingGlassNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavigationDestination> destinations;

  const FloatingGlassNavBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.destinations,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: GlassSurface(
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          child: NavigationBarTheme(
            data: Theme.of(context).navigationBarTheme.copyWith(
              height: 64,
              backgroundColor: Colors.transparent,
              elevation: 0,
              indicatorColor: c.primaryContainer,
            ),
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: NavigationBar(
                selectedIndex: selectedIndex,
                onDestinationSelected: onDestinationSelected,
                destinations: destinations,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hero container combining soft ambient corner lighting with structured 8-pt spacing.
class AmbientHeroCard extends StatelessWidget {
  final Widget child;
  final Color? accentGlow;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;

  const AmbientHeroCard({
    super.key,
    required this.child,
    this.accentGlow,
    this.borderColor,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isLight = Theme.of(context).brightness == Brightness.light;
    final glow = accentGlow ?? AppTheme.ambientCrimson(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      padding: padding ?? const EdgeInsets.all(AppSpacing.xxl),
      decoration: BoxDecoration(
        color: isLight ? c.surfaceContainerLow : c.surfaceContainerLow,
        gradient: RadialGradient(
          center:
              Directionality.of(context) == TextDirection.rtl
                  ? Alignment.topLeft
                  : Alignment.topRight,
          radius: 1.45,
          colors: [glow, c.surfaceContainerLow],
          stops: const [0.0, 0.82],
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        border: Border.all(
          color: borderColor ?? c.primary.withValues(alpha: 0.22),
        ),
        boxShadow:
            isLight
                ? [
                  BoxShadow(
                    color: AppColors.shadowLight,
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
                : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }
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
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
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
    return TapScaleFeedback(
      onTap: onTap,
      child: Material(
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
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
                child: Icon(icon, color: tone, size: 22),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.title(context).copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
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
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Text(
                  message,
                  style: AppTypography.body(context),
                ),
              ),
            ],
          ),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.md),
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
    padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.md),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: AppTypography.title(context).copyWith(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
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
    return TapScaleFeedback(
      onTap: onTap,
      child: Container(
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
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: c.primaryContainer,
                  child: Icon(icon, color: c.onPrimaryContainer),
                ),
                const SizedBox(width: AppSpacing.lg - 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTypography.title(context).copyWith(
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        subtitle,
                        style: AppTypography.caption(context),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(Icons.chevron_right_rounded, color: c.onSurfaceVariant),
              ],
            ),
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
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: c.primaryContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd + 2),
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
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  (data['hospitalName'] ?? '').toString().isEmpty
                      ? dashboardText(
                        context,
                        'Blood request',
                        'خون کی درخواست',
                      )
                      : data['hospitalName'].toString(),
                  style: AppTypography.title(context),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.sm + 2,
                    vertical: AppSpacing.xs,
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
                    style: AppTypography.caption(context).copyWith(
                      color: urgent ? c.onErrorContainer : c.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 2,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: c.primaryContainer.withValues(alpha: .65),
              borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
            ),
            child: Text(
              statusLabel,
              style: AppTypography.caption(context).copyWith(
                color: c.onPrimaryContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Wrap(
            spacing: AppSpacing.lg - 2,
            runSpacing: AppSpacing.sm,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.water_drop_outlined,
                    size: 16,
                    color: c.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      dashboardText(
                        context,
                        '$units unit(s) remaining',
                        '$units یونٹ باقی',
                      ),
                      style: AppTypography.caption(context),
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
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        dashboardText(
                          context,
                          'Approx. ${distance.toStringAsFixed(0)} km',
                          'تقریباً ${distance.toStringAsFixed(0)} کلومیٹر',
                        ),
                        style: AppTypography.caption(context),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (date != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                '${dashboardText(context, 'Required by', 'درکار وقت')}: ${DateFormat('d MMM, h:mm a', Localizations.localeOf(context).languageCode).format(date.toLocal())}',
                style: AppTypography.caption(context),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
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

/// Keyboard-aware scrollable container that dismisses soft keyboards on tap/drag
/// and prevents keyboard overlap with bottom action buttons on form screens.
class KeyboardSafeScrollView extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;

  const KeyboardSafeScrollView({
    super.key,
    required this.child,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: padding ??
            EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.xxxl + bottomInset,
            ),
        child: child,
      ),
    );
  }
}
