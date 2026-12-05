import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'strings_en.dart';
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

  /// Translates a known English message (validator / auth error); unknown
  /// messages are returned unchanged. Null stays null (valid field).
  String? msg(String? english) {
    if (english == null || !isUrdu) return english;
    return urMessages[english] ?? english;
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
