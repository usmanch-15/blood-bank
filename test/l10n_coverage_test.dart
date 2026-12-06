import 'dart:io';

import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/l10n/strings/server_errors.dart';
import 'package:bloodbank/l10n/strings_en.dart';
import 'package:bloodbank/l10n/strings_ur.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Literals that may appear in UI text unchanged in every language.
const Set<String> _allowlist = {
  'SOS',
  '1122',
  'Blood Connect', // brand
  'BLOOD HERO', // splash brand mark
  'CSV',
  'JSON',
  'PDF',
  'OK',
  'km',
  '03XXXXXXXXX',
  'https://', // URL format hint
  'BLOODBANK-CERT:', // certificate code format hint
  'OpenStreetMap contributors', // map licence attribution
};

/// Constructor arguments / named parameters that show text to the user.
final _uiText = RegExp(
  r'''(?:\bText\(\s*|\b(?:tooltip|labelText|hintText|helperText|semanticLabel|semanticsLabel|errorText|title|subtitle|message|label)\s*:\s*)(?:const\s+)?(['"])((?:\\.|(?!\1).)*)\1''',
);

/// What remains of a literal once interpolations and allowlisted tokens are
/// removed; null if nothing English (two or more letters) is left.
String? _englishIn(String literal) {
  // The line regex cannot follow quotes nested inside `${...}`; such a
  // fragment is an interpolation of data, not prose.
  if ('\${'.allMatches(literal).length > '}'.allMatches(literal).length) {
    return null;
  }
  var s = literal
      .replaceAll(RegExp(r'\$\{[^}]*\}'), ' ')
      .replaceAll(RegExp(r'\$[A-Za-z_]\w*'), ' ')
      .replaceAll(RegExp(r'\\[nt]'), ' ');
  for (final a in _allowlist) {
    s = s.replaceAll(a, ' ');
  }
  // Blood groups (A+, AB-, O+) and units such as "5 km" are not translated.
  s = s.replaceAll(RegExp(r'\b(?:AB|A|B|O)[+-]'), ' ');
  // Looks like an l10n key or an identifier rather than prose.
  if (RegExp(r'^[a-z][A-Za-z0-9_]*(\.[A-Za-z0-9_]+)+$').hasMatch(s.trim())) {
    return null;
  }
  return RegExp(r'[A-Za-z]{2,}').hasMatch(s) ? s.trim() : null;
}

Iterable<File> _dartFiles(String dir) => Directory(dir)
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

void main() {
  test('every English key has an Urdu translation and vice versa', () {
    final en = enStrings.keys.toSet();
    final ur = urStrings.keys.toSet();
    expect(en.difference(ur), isEmpty, reason: 'missing in strings_ur');
    expect(ur.difference(en), isEmpty, reason: 'missing in strings_en');
    for (final k in en) {
      expect(urStrings[k]!.trim(), isNotEmpty, reason: k);
    }
  });

  test('Urdu translations are written in Urdu script', () {
    final arabicScript = RegExp(r'[؀-ۿ]');
    final untranslated = <String>[];
    for (final e in urStrings.entries) {
      // Pure tokens (SOS, numbers, placeholders) need no Urdu letters.
      final letters = e.value
          .replaceAll(RegExp(r'\{\w+\}'), '')
          .replaceAll(RegExp(r'[^A-Za-z؀-ۿ]'), '');
      if (letters.isEmpty || _allowlist.contains(e.value.trim())) continue;
      if (!arabicScript.hasMatch(e.value) && e.value == enStrings[e.key]) {
        untranslated.add(e.key);
      }
    }
    expect(untranslated, isEmpty, reason: 'Urdu value identical to English');
  });

  test('no hard-coded English UI text in lib/screens and lib/widgets', () {
    final offenders = <String>[];
    for (final dir in ['lib/screens', 'lib/widgets']) {
      for (final f in _dartFiles(dir)) {
        // Whole-file scan so `Text(\n  'literal')` split over lines is caught.
        final src = f.readAsStringSync();
        final lines = src.split('\n');
        for (final m in _uiText.allMatches(src)) {
          final lineNo = '\n'.allMatches(src.substring(0, m.start)).length;
          final line = lines[lineNo + '\n'.allMatches(m.group(0)!).length];
          if (lines[lineNo].trimLeft().startsWith('//')) continue;
          if (line.contains('l10n-ignore') ||
              lines[lineNo].contains('l10n-ignore')) {
            continue;
          }
          final english = _englishIn(m.group(2)!);
          if (english != null) {
            offenders.add('${f.path}:${lineNo + 1}: "${m.group(2)}"');
          }
        }
      }
    }
    expect(offenders, isEmpty,
        reason: 'Use context.l10n.t(...) for user-visible text, or mark a '
            'deliberate English literal (data, licence text) with '
            '"// l10n-ignore".\n${offenders.join('\n')}');
  });

  test('known server error messages are translated', () {
    const ur = AppLocalizations(Locale('ur'));
    const en = AppLocalizations(Locale('en'));
    for (final english in urServerErrorsMessages.keys) {
      expect(ur.m(english), isNot(english), reason: english);
      expect(en.m(english), english);
    }
    expect(ur.m('You can donate again in 12 day(s) (90-day rule).'),
        allOf(contains('12'), isNot(contains('donate'))));
    expect(ur.m('Your blood group is not compatible with AB-.'), contains('AB-'));
    expect(ur.m('Some brand-new server message.'), 'Some brand-new server message.');
  });

  test('tp() chooses singular / plural forms', () {
    const en = AppLocalizations(Locale('en'));
    const ur = AppLocalizations(Locale('ur'));
    expect(en.tp('common.unitsCount', 1), '1 unit');
    expect(en.tp('common.unitsCount', 3), '3 units');
    expect(en.tp('common.pointsCount', 1500), '1,500 points');
    expect(ur.tp('common.unitsCount', 3), contains('3'));
  });
}
