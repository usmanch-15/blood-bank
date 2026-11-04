import 'services/firebase_runtime.dart';
import 'widgets/account_access_guard.dart';
import 'widgets/premium_states.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'firebase_options.dart';
import 'constants/app_theme.dart'; // ✅ USE THIS
import 'services/push_navigation_service.dart'; // ✅ NEW — FCM foreground/tap handling

// ✅ NEW — Controllers, provided below via MultiProvider.
import 'controllers/auth_controller.dart';
import 'controllers/donor_controller.dart';
import 'controllers/receiver_controller.dart';
import 'controllers/reward_controller.dart';
import 'controllers/admin_controller.dart';
import 'controllers/notification_controller.dart';
import 'controllers/theme_controller.dart'; // ✅ NEW — manual Light/Dark/System switch
import 'controllers/locale_controller.dart';
import 'l10n/app_localizations.dart';

import 'screens/splash_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/role_selection_screen.dart';
import 'screens/donor/donor_dashboard_screen.dart';
import 'screens/receiver/receiver_dashboard_screen.dart';

// Admin Web Screens
import 'screens/admin/web/admin_web_login.dart';
import 'screens/admin/web/admin_web_dashboard.dart';
import 'screens/admin/web/admin_web_users.dart';
import 'screens/admin/web/admin_web_requests.dart';
import 'screens/admin/web/admin_web_donations.dart';
import 'screens/admin/web/admin_web_analytics.dart';
import 'screens/admin/web/admin_web_reports.dart';
import 'screens/admin/web/admin_web_notifications.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options:
        const bool.fromEnvironment('USE_FIREBASE_EMULATORS')
            ? const FirebaseOptions(
              apiKey: 'demo-key',
              appId: '1:123456789:web:demo',
              messagingSenderId: '123456789',
              projectId: 'demo-blood-bank',
              storageBucket: 'demo-blood-bank.appspot.com',
            )
            : DefaultFirebaseOptions.currentPlatform,
  );

  await configureFirebaseRuntime();

  // ✅ NEW — must be registered before runApp(), so FCM can deliver
  // background messages to this handler even when the app is killed.
  if (!kIsWeb && !const bool.fromEnvironment('USE_FIREBASE_EMULATORS')) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  runApp(const BloodBankApp());

  // ✅ NEW — sets up foreground banner + tap-to-navigate listeners.
  // Safe to call after runApp(): listeners are registered immediately,
  // and any actual navigation waits for the first frame internally.
  if (!kIsWeb && !const bool.fromEnvironment('USE_FIREBASE_EMULATORS')) {
    await PushNavigationService.instance.init();
  }
}

class BloodBankApp extends StatelessWidget {
  static final Stream<List<ConnectivityResult>> _connectivityChanges =
      Connectivity().onConnectivityChanged;

  const BloodBankApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthController()),
        ChangeNotifierProvider(create: (_) => DonorController()),
        ChangeNotifierProvider(create: (_) => ReceiverController()),
        ChangeNotifierProvider(create: (_) => RewardController()),
        ChangeNotifierProvider(create: (_) => AdminController()),
        ChangeNotifierProvider(create: (_) => NotificationController()),
        ChangeNotifierProvider(create: (_) => ThemeController()), // ✅ NEW
        ChangeNotifierProvider(create: (_) => LocaleController()),
      ],
      child: Consumer2<ThemeController, LocaleController>(
        builder:
            (context, themeController, localeController, _) => MaterialApp(
              title: 'Blood Bank',
              debugShowCheckedModeBanner: false,

              // ✅ NEW — lets PushNavigationService navigate from outside the
              // widget tree (e.g. from a notification tap callback).
              navigatorKey: rootNavigatorKey,
              builder:
                  (context, child) => Consumer<AuthController>(
                    builder:
                        (context, auth, _) =>
                            StreamBuilder<List<ConnectivityResult>>(
                              stream: _connectivityChanges,
                              initialData: const [ConnectivityResult.none],
                              builder: (context, connectivity) {
                                final offline =
                                    connectivity.hasData &&
                                    connectivity.data!.every(
                                      (result) =>
                                          result == ConnectivityResult.none,
                                    );
                                return Stack(
                                  children: [
                                    Positioned.fill(
                                      child: Align(
                                        alignment: Alignment.topCenter,
                                        child: ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 1200,
                                          ),
                                          child: child!,
                                        ),
                                      ),
                                    ),
                                    if (offline)
                                      const Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: OfflineBanner(),
                                      ),
                                    if (auth.accessRevoked)
                                      const Positioned.fill(
                                        child: AccountAccessGuard(
                                          child: SizedBox.shrink(),
                                        ),
                                      ),
                                  ],
                                );
                              },
                            ),
                  ),

              // ✅ CHANGED — themeMode now comes from ThemeController instead of
              // being hardcoded to ThemeMode.system, so Settings → Appearance
              // can let the user override it (Light / Dark / System).
              theme: AppTheme.lightThemeFor(localeController.locale),
              darkTheme: AppTheme.darkThemeFor(localeController.locale),
              themeMode: themeController.themeMode,
              locale: localeController.locale,
              supportedLocales: const [Locale('en'), Locale('ur')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              localeResolutionCallback:
                  (locale, supported) => supported.firstWhere(
                    (item) => item.languageCode == locale?.languageCode,
                    orElse: () => supported.first,
                  ),

              home: const SplashScreen(), // 👈 SAME as tumhara code

              routes: {
                '/splash': (context) => const SplashScreen(),
                '/login': (context) => const LoginScreen(),
                '/role-select':
                    (context) =>
                        const AccountAccessGuard(child: RoleSelectionScreen()),
                '/donor':
                    (context) => const AccountAccessGuard(
                      role: 'donor',
                      child: DonorDashboardScreen(),
                    ),
                '/receiver':
                    (context) => const AccountAccessGuard(
                      role: 'receiver',
                      child: ReceiverDashboardScreen(),
                    ),

                // Admin Routes
                '/admin/login': (context) => const AdminWebLogin(),
                '/admin/dashboard':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebDashboard(),
                    ),
                '/admin/users':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebUsers(),
                    ),
                '/admin/requests':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebRequests(),
                    ),
                '/admin/donations':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebDonations(),
                    ),
                '/admin/analytics':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebAnalytics(),
                    ),
                '/admin/reports':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebReports(),
                    ),
                '/admin/notifications':
                    (context) => const AccountAccessGuard(
                      role: 'admin',
                      child: AdminWebNotifications(),
                    ),
              },
            ),
      ),
    );
  }
}
