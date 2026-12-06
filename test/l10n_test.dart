import 'dart:io';

import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/l10n/strings_en.dart';
import 'package:bloodbank/l10n/strings_ur.dart';
import 'package:bloodbank/models/misuse_report_model.dart';
import 'package:bloodbank/screens/legal/legal_screens.dart';
import 'package:bloodbank/screens/settings/help_screen.dart';
import 'package:bloodbank/screens/settings/settings_logic.dart';
import 'package:bloodbank/utils/validators.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> _placeholders(String s) =>
    RegExp(r'\{(\w+)\}').allMatches(s).map((m) => m.group(1)!).toSet();

void main() {
  test('English and Urdu have the same keys and placeholders', () {
    expect(urStrings.keys.toSet().difference(enStrings.keys.toSet()), isEmpty,
        reason: 'Urdu keys missing in English');
    expect(enStrings.keys.toSet().difference(urStrings.keys.toSet()), isEmpty,
        reason: 'English keys missing in Urdu');
    for (final k in enStrings.keys) {
      expect(_placeholders(urStrings[k]!), _placeholders(enStrings[k]!),
          reason: 'placeholders differ for $k');
      expect(urStrings[k]!.trim(), isNotEmpty, reason: k);
    }
  });

  test('every literal key used in lib/ exists', () {
    // Any quoted 'prefix.rest' whose prefix is a known key namespace.
    final prefixes = enStrings.keys.map((k) => k.split('.').first).toSet();
    final keyPattern = RegExp(r"""['"]([a-z][A-Za-z]*\.[A-Za-z0-9_.]+)['"]""");
    final pluralPattern = RegExp(r"""\btp\(\s*['"]([A-Za-z0-9_.]+)['"]""");
    final missing = <String>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart') || f.path.contains('/l10n/')) {
        continue;
      }
      final src = f.readAsStringSync();
      final plurals = pluralPattern.allMatches(src).map((m) => m.group(1)!).toSet();
      for (final m in keyPattern.allMatches(src)) {
        final key = m.group(1)!;
        if (key.endsWith('.')) continue; // prefix of a dynamic key
        if (!prefixes.contains(key.split('.').first)) continue;
        final ok = enStrings.containsKey(key) ||
            (plurals.contains(key) &&
                enStrings.containsKey('$key.one') &&
                enStrings.containsKey('$key.other'));
        if (!ok) missing.add('$key (${f.path})');
      }
    }
    expect(missing, isEmpty);
  });

  test('dynamic keys resolve', () {
    final keys = <String>[
      for (final m in ['light', 'dark', 'system']) 'settings.theme.$m',
      for (final c in ['en', 'ur']) 'language.$c',
      for (final k in NotificationPrefKeys.categories) ...[
        'settings.notifications.$k',
        'settings.notifications.$k.subtitle',
      ],
      for (final t in MisuseReportModel.reportTypes) 'reports.type.$t',
      for (final s in MisuseReportModel.statuses) 'reports.status.$s',
      for (final id in HelpScreen.faqIds) ...['help.faq.$id.q', 'help.faq.$id.a'],
      for (var i = 1; i <= TermsScreen.sectionCount; i++) ...[
        'legal.terms.s$i.title',
        'legal.terms.s$i.body',
      ],
      for (var i = 1; i <= PrivacyPolicyScreen.sectionCount; i++) ...[
        'legal.privacy.s$i.title',
        'legal.privacy.s$i.body',
      ],
    ];
    for (final k in keys) {
      expect(enStrings.containsKey(k), isTrue, reason: k);
    }
  });

  test('t() substitutes placeholders and falls back to English', () {
    const en = AppLocalizations(Locale('en'));
    const ur = AppLocalizations(Locale('ur'));
    expect(en.t('otp.resendIn', {'seconds': 30}), 'Resend code in 30s');
    expect(ur.t('otp.resendIn', {'seconds': 30}), contains('30'));
    expect(ur.t('nav.home'), 'ہوم');
    expect(en.t('no.such.key'), 'no.such.key');
  });

  test('msg() translates validator messages in Urdu only', () {
    const en = AppLocalizations(Locale('en'));
    const ur = AppLocalizations(Locale('ur'));
    final error = Validators.validateEmail('');
    expect(en.msg(error), error);
    expect(ur.msg(error), urMessages[error]);
    expect(ur.msg(null), isNull);
    expect(ur.msg('Unknown message'), 'Unknown message');
    for (final rule in Validators.passwordRules('')) {
      expect(urMessages.containsKey(rule.label), isTrue, reason: rule.label);
    }
  });

  testWidgets('Urdu locale makes the app right-to-left', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      locale: Locale('ur'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: TermsScreen(),
    ));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.byType(ListView));
    expect(Directionality.of(ctx), TextDirection.rtl);
    expect(find.text(urStrings['legal.terms']!), findsOneWidget);
  });
}
