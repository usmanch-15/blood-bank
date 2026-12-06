import 'package:bloodbank/screens/admin/widgets/response_analytics_card.dart';
import 'package:bloodbank/services/platform_hardening.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ResponseAnalyticsCard formatters', () {
    test('pct', () {
      expect(ResponseAnalyticsCard.pct(0.75), '75%');
      expect(ResponseAnalyticsCard.pct(0.625), '62.5%');
      expect(ResponseAnalyticsCard.pct(1), '100%');
      expect(ResponseAnalyticsCard.pct(null), '—');
    });
    test('duration', () {
      expect(ResponseAnalyticsCard.duration(12.4), '12 min');
      expect(ResponseAnalyticsCard.duration(90), '1.5 h');
      expect(ResponseAnalyticsCard.duration(3 * 1440), '3.0 d');
      expect(ResponseAnalyticsCard.duration(null), '—');
    });
  });

  testWidgets('renders overall metrics and the by-urgency table', (tester) async {
    const stats = {
      'requests': 4,
      'withAcceptance': 3,
      'responseRate': 0.75,
      'avgMinutesToFirstAcceptance': 30,
      'medianMinutesToFirstAcceptance': 20,
      'fulfilled': 2,
      'fulfilmentRate': 0.5,
      'avgMinutesToFulfilment': 195,
      'medianMinutesToFulfilment': 195,
    };
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ResponseAnalyticsCard(response: {
            'overall': stats,
            'byUrgency': {'critical': stats},
          }),
        ),
      ),
    ));
    expect(find.text('Response rate & timing'), findsOneWidget);
    expect(find.text('Response rate (3/4)'), findsOneWidget);
    expect(find.text('75%'), findsWidgets);
    expect(find.text('Critical'), findsOneWidget);
    expect(find.text('Low'), findsOneWidget);
  });

  testWidgets('shows a note when the backend sends no response block', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ResponseAnalyticsCard(response: null))));
    expect(find.textContaining('No response data'), findsOneWidget);
  });

  test('Crashlytics is off on debug test runs unless opted in', () {
    expect(PlatformHardening.crashlyticsInDebug, isFalse);
    expect(PlatformHardening.crashlyticsEnabled, isFalse);
    expect(PlatformHardening.recaptchaSiteKey, isEmpty);
  });
}
