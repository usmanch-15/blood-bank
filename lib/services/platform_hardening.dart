import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// App Check + Crashlytics start-up (spec 7). Called once from `main()` after
/// `Firebase.initializeApp` succeeded. Never throws: a failure here must not
/// stop the app from starting.
///
/// Build-time switches (`--dart-define`):
/// - `RECAPTCHA_SITE_KEY` — reCAPTCHA v3 site key; App Check runs on web only
///   when it is set.
/// - `CRASHLYTICS_IN_DEBUG=true` — also report crashes from debug builds.
///
/// App Check is NOT enforced by the backend yet (functions param
/// `ENFORCE_APP_CHECK`, default false): review the App Check metrics first.
class PlatformHardening {
  PlatformHardening._();

  static const String recaptchaSiteKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');
  static const bool crashlyticsInDebug = bool.fromEnvironment('CRASHLYTICS_IN_DEBUG');

  /// Crashlytics has no web SDK; in debug it is opt-in.
  static bool get crashlyticsEnabled => !kIsWeb && (!kDebugMode || crashlyticsInDebug);

  static Future<void> init() async {
    await _initAppCheck();
    await _initCrashlytics();
  }

  static Future<void> _initAppCheck() async {
    try {
      if (kIsWeb) {
        if (recaptchaSiteKey.isEmpty) return; // no key → skip on web
        await FirebaseAppCheck.instance.activate(
          webProvider: ReCaptchaV3Provider(recaptchaSiteKey),
        );
        return;
      }
      await FirebaseAppCheck.instance.activate(
        androidProvider: kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
        appleProvider: kDebugMode ? AppleProvider.debug : AppleProvider.deviceCheck,
      );
    } catch (e) {
      debugPrint('App Check activation failed: $e');
    }
  }

  static Future<void> _initCrashlytics() async {
    if (kIsWeb) return;
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await crashlytics.setCrashlyticsCollectionEnabled(crashlyticsEnabled);
      if (!crashlyticsEnabled) return;
      FlutterError.onError = crashlytics.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };
    } catch (e) {
      debugPrint('Crashlytics setup failed: $e');
    }
  }
}
