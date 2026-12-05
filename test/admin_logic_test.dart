import 'dart:async';
import 'dart:convert';

import 'package:bloodbank/screens/admin/admin_logic.dart';
import 'package:bloodbank/screens/admin/widgets/admin_widgets.dart';
import 'package:bloodbank/screens/donor/verification_upload_screen.dart';
import 'package:bloodbank/screens/donor/widgets/awareness_banners.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 4, 10);

  group('banners', () {
    test('isBannerLive honours active/start/end', () {
      expect(isBannerLive({'active': true}, now), isTrue);
      expect(isBannerLive({'active': false}, now), isFalse);
      expect(isBannerLive({'active': true, 'startAt': Timestamp.fromDate(now.add(const Duration(hours: 1)))}, now), isFalse);
      expect(isBannerLive({'active': true, 'endAt': now.toIso8601String()}, now), isFalse);
      expect(isBannerLive({'active': true, 'endAt': now.add(const Duration(days: 1)).toIso8601String()}, now), isTrue);
    });

    test('liveBanners sorts by priority desc', () {
      final out = liveBanners([
        {'id': 'a', 'active': true, 'priority': 10},
        {'id': 'b', 'active': true, 'priority': 90},
        {'id': 'c', 'active': false, 'priority': 100},
      ], now);
      expect(out.map((b) => b['id']), ['b', 'a']);
    });

    test('localized falls back to English', () {
      final b = {'titleEn': 'Give', 'titleUr': 'دیں', 'bodyEn': 'Body', 'bodyUr': ''};
      expect(localized(b, 'title', urdu: true), 'دیں');
      expect(localized(b, 'title', urdu: false), 'Give');
      expect(localized(b, 'body', urdu: true), 'Body');
    });
  });

  group('export', () {
    test('toCsv quotes, unions columns, id first, guards formulas', () {
      final csv = toCsv([
        {'name': 'A, B', 'id': '1'},
        {'id': '2', 'note': 'say "hi"', 'formula': '=SUM(A1)', 'n': -3},
      ]);
      final lines = const LineSplitter().convert(csv);
      expect(lines[0], 'id,name,note,formula,n');
      expect(lines[1], '1,"A, B",,,');
      expect(lines[2], '2,,"say ""hi""","\'=SUM(A1)",-3');
    });

    test('toPrettyJson converts Timestamps', () {
      final json = toPrettyJson([
        {'at': Timestamp.fromDate(now), 'n': 1}
      ]);
      expect(jsonDecode(json), [
        {'at': '2026-12-04T10:00:00.000Z', 'n': 1}
      ]);
    });
  });

  group('helpers', () {
    test('bars normalise to max', () {
      final b = bars({'a': 2, 'b': 4, 'c': 0}, order: ['a', 'b', 'c', 'd']);
      expect(b.map((e) => e.fraction), [0.5, 1.0, 0.0, 0.0]);
      expect(bars({'a': 0}).single.fraction, 0);
      expect(bars(null), isEmpty);
    });

    test('validateNote', () {
      expect(validateNote('  '), isNotNull);
      expect(validateNote('ok'), isNull);
      expect(validateNote('', required: false), isNull);
      expect(validateNote('x' * 1001), isNotNull);
    });

    test('prefixEnd, humanize, fmtDate', () {
      expect(prefixEnd('ab'), 'ab');
      expect(humanize('pending_review'), 'Pending review');
      expect(humanize(null), '—');
      expect(fmtDate(null), '—');
      expect(fmtDate('2026-01-02T00:00:00'), '2026-01-02');
    });

    test('requestMatches', () {
      final r = {'bloodGroup': 'A+', 'urgency': 'critical', 'patientName': 'Ali', 'hospitalName': 'Mayo'};
      expect(requestMatches(r), isTrue);
      expect(requestMatches(r, bloodGroup: 'B+'), isFalse);
      expect(requestMatches(r, urgency: 'critical', search: 'mayo'), isTrue);
      expect(requestMatches(r, search: 'jinnah'), isFalse);
    });

    test('evidence content types', () {
      expect(evidenceContentType('a.JPG'), 'image/jpeg');
      expect(evidenceContentType('a.png'), 'image/png');
      expect(evidenceContentType('a.exe'), isNull);
    });
  });

  testWidgets('AdminBarChart renders labels and values', (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(body: AdminBarChart(title: 'By status', data: {'pending': 3, 'fulfilled': 1})),
    ));
    expect(find.text('By status'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
  });

  testWidgets('AwarenessBanners shows live banners and records view + click', (t) async {
    final events = <String>[];
    final ctrl = StreamController<List<Map<String, dynamic>>>();
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AwarenessBanners(stream: ctrl.stream, onEvent: (id, e) => events.add('$id:$e')),
      ),
    ));
    ctrl.add([
      {'id': 'b1', 'active': true, 'priority': 80, 'titleEn': 'Donate today', 'bodyEn': 'Save three lives'},
      {'id': 'b2', 'active': false, 'priority': 99, 'titleEn': 'Hidden', 'bodyEn': 'x'},
    ]);
    await t.pump();
    await t.pump();
    expect(find.text('Donate today'), findsOneWidget);
    expect(find.text('Hidden'), findsNothing);
    expect(events, ['b1:view']);
    await t.tap(find.text('Donate today'));
    await t.pumpAndSettle();
    expect(events, ['b1:view', 'b1:click']);
    expect(find.byType(AlertDialog), findsOneWidget);
    await ctrl.close();
  });

  testWidgets('AwarenessBanners renders nothing when empty', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: AwarenessBanners(stream: Stream.value(const []), onEvent: (_, _) {})),
    ));
    await t.pump();
    expect(find.byType(Card), findsNothing);
  });
}
