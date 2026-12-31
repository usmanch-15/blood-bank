import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../controllers/auth_controller.dart';
import '../l10n/app_localizations.dart';
import '../services/push_navigation_service.dart';
import 'dashboard_components.dart';
import 'premium_states.dart';

/// Backend rules remain authoritative; this also removes restricted UI.
class AccountAccessGuard extends StatelessWidget {
  final Widget child;
  final String? role;
  const AccountAccessGuard({super.key, required this.child, this.role});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    if (!auth.sessionReady) {
      return Scaffold(
        body: Padding(
          padding: dashboardInsets(context),
          child: const Center(child: PremiumLoading(rows: 3)),
        ),
      );
    }
    final hasRole =
        role == null ||
        (role == 'donor' && auth.isDonor) ||
        (role == 'receiver' && auth.isReceiver) ||
        (role == 'admin' && auth.isAdmin);
    if (!auth.isLoggedIn || !hasRole) {
      final c = Theme.of(context).colorScheme;
      final t = Theme.of(context).textTheme;
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).accountAccess)),
        body: Center(
          child: Padding(
            padding: dashboardInsets(context),
            child: DashboardPanel(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: c.errorContainer,
                    child: Icon(
                      Icons.shield_outlined,
                      size: 28,
                      color: c.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    auth.errorMessage ??
                        AppLocalizations.of(context).activeAccountRequired,
                    textAlign: TextAlign.center,
                    style: t.bodyMedium?.copyWith(color: c.onSurface),
                  ),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () async {
                      await auth.logout();
                      if (context.mounted) {
                        rootNavigatorKey.currentState?.pushNamedAndRemoveUntil(
                          '/login',
                          (_) => false,
                        );
                      }
                    },
                    child: Text(AppLocalizations.of(context).backToLogin),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return child;
  }
}
