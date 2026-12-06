import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';
import 'l10n/app_localizations.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/admin_login_screen.dart';
import 'screens/auth/auth_gate.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/donor/donor_dashboard_screen.dart';
import 'screens/receiver/receiver_dashboard_screen.dart';
import 'screens/role_selection_screen.dart';
import 'services/locale_controller.dart';
import 'services/platform_hardening.dart';
import 'services/push_service.dart';
import 'services/theme_controller.dart';
import 'widgets/offline_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Object? initError;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
  } catch (e) {
    initError = e;
    debugPrint('Firebase initialization failed: $e');
  }
  if (initError == null) PushService.registerBackgroundHandler();
  // App Check (not enforced server-side yet) + Crashlytics (off on web/debug).
  if (initError == null) await PlatformHardening.init();

  // Saved theme + language, loaded before the first frame (no flash).
  final themeController = ThemeController();
  final localeController = LocaleController();
  try {
    await Future.wait([themeController.load(), localeController.load()]);
  } catch (e) {
    debugPrint('Loading saved preferences failed: $e');
  }

  runApp(BloodConnectApp(
    firebaseReady: initError == null,
    themeController: themeController,
    localeController: localeController,
  ));
}

class BloodConnectApp extends StatelessWidget {
  BloodConnectApp({
    super.key,
    this.firebaseReady = true,
    ThemeController? themeController,
    LocaleController? localeController,
  })  : themeController = themeController ?? ThemeController(),
        localeController = localeController ?? LocaleController();

  /// Light/dark/system choice (Settings → Appearance).
  final ThemeController themeController;

  /// English/Urdu choice (Settings → Language). Urdu is right-to-left.
  final LocaleController localeController;

  /// When false (e.g. unsupported platform / bad config) an error screen is
  /// shown instead of crashing on the first FirebaseAuth call.
  final bool firebaseReady;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeController>.value(value: themeController),
        ChangeNotifierProvider<LocaleController>.value(
            value: localeController),
      ],
      child: ListenableBuilder(
        listenable: Listenable.merge([themeController, localeController]),
        builder: (context, _) => _buildApp(),
      ),
    );
  }

  Widget _buildApp() {
    return MaterialApp(
      title: 'Blood Connect',
      onGenerateTitle: (context) => context.l10n.t('app.name'),
      debugShowCheckedModeBanner: false,
      navigatorKey: PushService.navigatorKey,
      scaffoldMessengerKey: PushService.messengerKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeController.mode,
      locale: localeController.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) =>
          OfflineBanner(child: child ?? const SizedBox.shrink()),
      home: firebaseReady ? const AuthGate() : const _FirebaseErrorScreen(),
      routes: firebaseReady
          ? {
              AppRoutes.login: (_) => const LoginScreen(),
              AppRoutes.signup: (_) => const SignUpScreen(),
              AppRoutes.role: (_) => const RoleSelectionScreen(),
              AppRoutes.donor: (_) => const DonorDashboardScreen(),
              AppRoutes.receiver: (_) => const ReceiverDashboardScreen(),
              AppRoutes.admin: (_) =>
                  const AdminGuard(child: AdminDashboardScreen()),
              kAdminLoginRoute: (_) => const AdminLoginScreen(),
            }
          : const {},
      onUnknownRoute: (_) => MaterialPageRoute(
        builder: (_) =>
            firebaseReady ? const AuthGate() : const _FirebaseErrorScreen(),
      ),
    );
  }
}

class _FirebaseErrorScreen extends StatelessWidget {
  const _FirebaseErrorScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Blood Connect could not start because Firebase is not '
            'configured for this platform. Please run the app on Android or '
            're-run `flutterfire configure`.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
