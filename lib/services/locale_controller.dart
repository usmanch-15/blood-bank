import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App language (English / Urdu), persisted in SharedPreferences.
/// Urdu switches the whole app to right-to-left via MaterialApp.locale.
class LocaleController extends ChangeNotifier {
  LocaleController({Locale initial = const Locale('en')}) : _locale = initial;

  static const String prefsKey = 'app_locale';
  static const List<Locale> supported = [Locale('en'), Locale('ur')];

  Locale _locale;
  Locale get locale => _locale;
  bool get isUrdu => _locale.languageCode == 'ur';

  static Locale parse(String? code) =>
      supported.firstWhere((l) => l.languageCode == code,
          orElse: () => supported.first);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = parse(prefs.getString(prefsKey));
    if (saved != _locale) {
      _locale = saved;
      notifyListeners();
    }
  }

  Future<void> setLocale(Locale locale) async {
    final next = parse(locale.languageCode);
    if (next == _locale) return;
    _locale = next;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, next.languageCode);
  }
}
