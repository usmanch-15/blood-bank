import 'dart:async';

import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/screens/settings/settings_logic.dart';
import 'package:bloodbank/services/account_service.dart';
import 'package:bloodbank/services/locale_controller.dart';
import 'package:bloodbank/services/theme_controller.dart';
import 'package:bloodbank/widgets/offline_banner.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeController', () {
    test('defaults to system and persists choice', () async {
      SharedPreferences.setMockInitialValues({});
      final c = ThemeController();
      await c.load();
      expect(c.mode, ThemeMode.system);
      var notified = 0;
      c.addListener(() => notified++);
      await c.setMode(ThemeMode.dark);
      expect(notified, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ThemeController.prefsKey), 'dark');

      final reloaded = ThemeController();
      await reloaded.load();
      expect(reloaded.mode, ThemeMode.dark);
    });

    test('unknown saved value falls back to system', () async {
      SharedPreferences.setMockInitialValues({ThemeController.prefsKey: 'neon'});
      final c = ThemeController(initial: ThemeMode.light);
      await c.load();
      expect(c.mode, ThemeMode.system);
    });

    test('dark theme is dark', () {
      expect(AppTheme.dark().brightness, Brightness.dark);
      expect(AppTheme.light().brightness, Brightness.light);
    });
  });

  group('LocaleController', () {
    test('defaults to English and persists Urdu', () async {
      SharedPreferences.setMockInitialValues({});
      final c = LocaleController();
      await c.load();
      expect(c.locale.languageCode, 'en');
      await c.setLocale(const Locale('ur'));
      expect(c.isUrdu, isTrue);
      final reloaded = LocaleController();
      await reloaded.load();
      expect(reloaded.locale.languageCode, 'ur');
    });

    test('unsupported locale maps to English', () async {
      SharedPreferences.setMockInitialValues({});
      final c = LocaleController(initial: const Locale('ur'));
      await c.setLocale(const Locale('fr'));
      expect(c.locale.languageCode, 'en');
    });
  });

  group('notification prefs', () {
    test('legacy keys and missing keys', () {
      expect(prefValue({}, 'sos'), isTrue);
      expect(prefValue({'donationUpdates': false}, 'rewards'), isFalse);
      expect(prefValue({'donationUpdates': false, 'rewards': true}, 'rewards'),
          isTrue);
      expect(prefsEnabled({}), isTrue);
    });

    test('master off turns every category off (backend has no master key)', () {
      final out = updatedPrefs(const {}, 'enabled', false);
      expect(out, {
        'enabled': false,
        'sos': false,
        'bloodRequests': false,
        'rewards': false,
        'announcements': false,
        'donationUpdates': false,
        'bloodDrives': false,
      });
      final back = updatedPrefs(out, 'enabled', true);
      expect(back.values.every((v) => v), isTrue);
    });

    test('single category toggles and mirrors legacy alias', () {
      final out = updatedPrefs(const {}, 'announcements', false);
      expect(out['announcements'], isFalse);
      expect(out['bloodDrives'], isFalse);
      expect(out['sos'], isTrue);
      expect(out['enabled'], isTrue);
    });

    test('turning the last category off disables master', () {
      var p = <String, bool>{};
      for (final k in NotificationPrefKeys.categories) {
        p = updatedPrefs(p, k, false);
      }
      expect(p['enabled'], isFalse);
      expect(updatedPrefs(p, 'sos', true)['enabled'], isTrue);
    });
  });

  test('share location off clears coordinates', () {
    expect(shareLocationUpdate(false),
        {'shareLocation': false, 'approxLat': null, 'approxLng': null});
    expect(shareLocationUpdate(true, approxLat: 31.52, approxLng: 74.35),
        {'shareLocation': true, 'approxLat': 31.52, 'approxLng': 74.35});
    expect(shareLocationUpdate(true), {'shareLocation': true});
  });

  test('export file name', () {
    expect(AccountService.exportFileName(DateTime(2026, 3, 7)),
        'blood-connect-data-2026-03-07.json');
    expect(AccountService.prettyJson({'a': 1}), '{\n  "a": 1\n}');
  });

  group('OfflineBanner', () {
    test('isOfflineResult', () {
      expect(isOfflineResult([ConnectivityResult.none]), isTrue);
      expect(isOfflineResult([]), isTrue);
      expect(isOfflineResult([ConnectivityResult.wifi]), isFalse);
      expect(
          isOfflineResult([ConnectivityResult.none, ConnectivityResult.mobile]),
          isFalse);
    });

    testWidgets('shows and hides with connectivity', (tester) async {
      final ctrl = StreamController<List<ConnectivityResult>>();
      await tester.pumpWidget(MaterialApp(
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, child) =>
            OfflineBanner(connectivityStream: ctrl.stream, child: child!),
        home: const Scaffold(body: Text('home')),
      ));
      final text = const AppLocalizations(Locale('en')).t('offline.banner');
      expect(find.text(text), findsNothing);
      ctrl.add([ConnectivityResult.none]);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
      expect(find.text('home'), findsOneWidget);
      ctrl.add([ConnectivityResult.wifi]);
      await tester.pumpAndSettle();
      expect(find.text(text), findsNothing);
      await ctrl.close();
    });
  });
}
