import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../constants/app_spacing.dart';
import '../l10n/app_localizations.dart';
import 'loading_shimmer.dart';

class PremiumLoading extends StatelessWidget {
  final int rows;
  const PremiumLoading({super.key, this.rows = 3});
  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: const EdgeInsets.symmetric(vertical: 8),
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: rows,
    separatorBuilder: (_, __) => const SizedBox(height: 12),
    itemBuilder: (_, __) => const LoadingShimmer.card(height: 76),
  );
}

class PremiumErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  final String? message;
  const PremiumErrorState({super.key, required this.onRetry, this.message});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: c.errorContainer.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.cloud_off_rounded, size: 32, color: c.error),
            ),
            const SizedBox(height: 14),
            Text(
              message ??
                  l?.somethingWentWrong ??
                  'Something went wrong. Please try again.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(l?.retry ?? 'Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class PremiumEmptyState extends StatelessWidget {
  final String title;
  final VoidCallback? onAction;
  final String? actionLabel;
  final IconData icon;
  const PremiumEmptyState({
    super.key,
    required this.title,
    this.onAction,
    this.actionLabel,
    this.icon = Icons.inbox_outlined,
  });
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: c.primaryContainer.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 32, color: c.primary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: c.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onAction,
                child: Text(actionLabel ?? l?.retry ?? 'Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Material(
      color: c.errorContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Semantics(
            liveRegion: true,
            child: Row(
              children: [
                Icon(Icons.cloud_off_rounded, color: c.onErrorContainer, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l?.offlineMessage ?? 'You are offline. Reconnect and retry.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: c.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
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

Future<void> showPermissionDeniedSheet(
  BuildContext context,
  String permissionName,
) {
  final c = Theme.of(context).colorScheme;
  final l = Localizations.of<AppLocalizations>(context, AppLocalizations);
  return showModalBottomSheet<void>(
    context: context,
    builder:
        (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 30,
                    color: c.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  '$permissionName permission is required',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  l?.permissionSettingsHint ??
                      'Enable this permission in system settings, then try again.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      openAppSettings();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.settings_outlined),
                    label: Text(l?.openSettings ?? 'Open settings'),
                  ),
                ),
              ],
            ),
          ),
        ),
  );
}
