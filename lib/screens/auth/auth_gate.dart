import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/app_mode_service.dart';
import '../../services/auth_service.dart';
import '../../services/functions_service.dart';
import '../../services/push_service.dart';
import '../admin/admin_dashboard_screen.dart';
import '../admin/admin_login_screen.dart';
import '../donor/donor_dashboard_screen.dart';
import '../receiver/receiver_dashboard_screen.dart';
import '../role_selection_screen.dart';
import '../splash_screen.dart';
import 'login_screen.dart';

/// Named routes used across the app.
class AppRoutes {
  AppRoutes._();
  static const String gate = '/';
  static const String login = '/login';
  static const String signup = '/signup';
  static const String role = '/role';
  static const String donor = '/donor';
  static const String receiver = '/receiver';
  static const String admin = '/admin';

  /// Clears the stack and re-runs the auth gate (e.g. after login).
  static void restart(BuildContext context) =>
      Navigator.of(context).pushNamedAndRemoveUntil(gate, (_) => false);
}

/// Root widget: decides between login, role selection and dashboards.
///
/// - Signed out → [LoginScreen]
/// - Signed in  → session check, then admin dashboard, the saved app mode's
///   dashboard, or [RoleSelectionScreen].
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SplashScreen();
        }
        final user = snapshot.data;
        if (user == null) return const LoginScreen();
        return _SessionResolver(key: ValueKey(user.uid));
      },
    );
  }
}

/// True when the signed-in Auth email differs from the profile's email
/// (case-insensitive), i.e. the user confirmed an email change.
bool needsEmailSync(String? authEmail, String? profileEmail) {
  final a = authEmail?.trim().toLowerCase() ?? '';
  if (a.isEmpty || profileEmail == null) return false;
  return a != profileEmail.trim().toLowerCase();
}

class _SessionResolver extends StatefulWidget {
  const _SessionResolver({super.key});

  @override
  State<_SessionResolver> createState() => _SessionResolverState();
}

class _SessionResolverState extends State<_SessionResolver> {
  late final Future<Widget?> _destination = _resolve();

  Future<Widget?> _resolve() async {
    final result = await AuthService().checkSession();
    if (result.state == SessionState.signedOut) {
      return null; // auth stream will switch to LoginScreen
    }
    final authUser = FirebaseAuth.instance.currentUser;
    final uid = authUser?.uid;
    if (uid != null) unawaited(PushService.instance.startForUser(uid));
    // After an email change (verifyBeforeUpdateEmail link) Auth holds the new
    // address but users/{uid}.email is server-only: ask the server to sync.
    if (needsEmailSync(authUser?.email, result.user?.email)) {
      unawaited(FunctionsService().syncMyEmail().then((_) {}, onError: (_) {}));
    }
    if (result.user?.isAdmin ?? false) return const AdminDashboardScreen();

    switch (await AppModeService.getMode()) {
      case AppMode.donor:
        return const DonorDashboardScreen();
      case AppMode.receiver:
        return const ReceiverDashboardScreen();
      case null:
        return const RoleSelectionScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Widget?>(
      future: _destination,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          // Unexpected failure: let the user choose a mode rather than
          // being stuck on the splash.
          return const RoleSelectionScreen();
        }
        return snapshot.data ?? const SplashScreen();
      },
    );
  }
}

/// Shows [child] only when the signed-in user's profile has role 'admin'.
class AdminGuard extends StatefulWidget {
  const AdminGuard({super.key, required this.child});
  final Widget child;

  @override
  State<AdminGuard> createState() => _AdminGuardState();
}

class _AdminGuardState extends State<AdminGuard> {
  late final Future<bool> _isAdmin = _check();

  Future<bool> _check() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return false;
    try {
      final user = await AuthService().getUserData(uid);
      return user?.isAdmin ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Signed out → admin web login (/admin/login), not the mobile login.
    if (FirebaseAuth.instance.currentUser == null) return const AdminLoginScreen();
    return FutureBuilder<bool>(
      future: _isAdmin,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data!) return widget.child;
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 12),
                Text(context.l10n.t('gate.adminsOnly')),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => AppRoutes.restart(context),
                  child: Text(context.l10n.t('gate.goHome')),
                ),
                TextButton(
                  onPressed: () async {
                    final nav = Navigator.of(context);
                    await AuthService().signOut();
                    nav.pushNamedAndRemoveUntil(kAdminLoginRoute, (_) => false);
                  },
                  child: Text(context.l10n.t('gate.adminSignIn')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
