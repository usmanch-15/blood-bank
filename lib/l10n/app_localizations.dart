import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart';

import 'strings_en.dart';
import 'strings/server_errors.dart' show urMessagePatterns;
import 'strings_ur.dart';

/// Lightweight map-based localizations (English + Urdu).
///
/// Usage: `context.l10n.t('settings.title')` or with placeholders
/// `context.l10n.t('otp.sentTo', {'phone': phone})` for "{phone}" in the text.
///
/// Urdu is a right-to-left language: Flutter's GlobalWidgetsLocalizations
/// flips the whole app's Directionality when MaterialApp.locale is `ur`.
///
/// [msg] translates English messages produced by code that is not
/// localization-aware (Validators, AuthService) by exact-text lookup.
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const List<Locale> supportedLocales = [Locale('en'), Locale('ur')];

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = [
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  /// Falls back to English when no delegate is installed (e.g. widget tests).
  static AppLocalizations of(BuildContext context) =>
      Localizations.of<AppLocalizations>(context, AppLocalizations) ??
      const AppLocalizations(Locale('en'));

  bool get isUrdu => locale.languageCode == 'ur';

  /// Locale name for intl formatters, e.g. `DateFormat('d MMM', l.localeName)`.
  /// English uses `en_US`, the only intl locale available without async
  /// initialisation (widget tests); Urdu data is loaded by
  /// GlobalMaterialLocalizations at runtime.
  String get localeName => isUrdu ? 'ur' : 'en_US';

  Map<String, String> get _table => isUrdu ? urStrings : enStrings;

  /// Translated text for [key]; missing keys fall back to English, then the key.
  String t(String key, [Map<String, Object?> args = const {}]) {
    var s = _table[key] ?? enStrings[key];
    if (s == null) {
      assert(() {
        debugPrint('AppLocalizations: missing key "$key"');
        return true;
      }());
      s = key;
    }
    if (args.isEmpty) return s;
    args.forEach((k, v) => s = s!.replaceAll('{$k}', '${v ?? ''}'));
    return s!;
  }

  /// Plural-aware lookup: uses `key.one` when [count] is 1, else
  /// `key.other`, and fills `{count}` with the number formatted for the locale.
  String tp(String key, num count, [Map<String, Object?> args = const {}]) {
    final form = count == 1 ? 'one' : 'other';
    return t('$key.$form', {
      'count': NumberFormat.decimalPattern(localeName).format(count),
      ...args,
    });
  }

  /// Non-null form of [msg] for text that is never null.
  String m(String english) => msg(english)!;

  /// Translates a known English message (validator / auth error); unknown
  /// messages are returned unchanged. Null stays null (valid field).
  String? msg(String? english) {
    if (english == null || !isUrdu) return english;
    final exact = urMessages[english];
    if (exact != null) return exact;
    for (final (pattern, template) in urMessagePatterns) {
      final m = pattern.firstMatch(english);
      if (m == null) continue;
      var out = template;
      for (var i = 1; i <= m.groupCount; i++) {
        out = out.replaceAll('{$i}', m.group(i) ?? '');
      }
      return out;
    }
    return english;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => AppLocalizations.supportedLocales
      .any((l) => l.languageCode == locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(locale));

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}
