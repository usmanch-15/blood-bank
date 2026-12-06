import 'package:bloodbank/constants/app_colors.dart';
import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/models/blood_request_model.dart';
import 'package:bloodbank/models/commitment_model.dart';
import 'package:bloodbank/screens/donor/widgets/donor_widgets.dart';
import 'package:bloodbank/screens/legal/legal_screens.dart';
import 'package:bloodbank/screens/receiver/blood_request_form_screen.dart';
import 'package:bloodbank/screens/requests/widgets/donor_travel_panel.dart';
import 'package:bloodbank/screens/settings/help_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _statusColors = <String, Color>{
  'success': AppColors.success,
  'warning': AppColors.warning,
  'error': AppColors.error,
  'info': AppColors.info,
  'blue': AppColors.secondaryBlue,
  'grey': AppColors.textSecondary,
  'red': AppColors.primaryRed,
};

Widget _app(
  Widget home, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1.0,
}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
            seedColor: AppColors.primaryRed, brightness: brightness),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: home,
    );

BloodRequestModel _request() => BloodRequestModel(
      id: 'r1',
      requesterId: 'q1',
      requesterName: 'Ali',
      bloodGroup: 'O-',
      hospitalName: 'Mayo Hospital',
      urgency: 'urgent',
      unitsRequired: 2,
      requiredBy: DateTime(2030, 1, 1, 10),
    );

Future<void> _expectGuidelines(WidgetTester tester,
    {bool contrast = true}) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  if (contrast) {
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }
}

void main() {
  group('colour contrast', () {
    test('status text colours reach WCAG AA on their tinted chip', () {
      for (final b in Brightness.values) {
        final base =
            b == Brightness.dark ? const Color(0xFF1E1E1E) : Colors.white;
        for (final e in _statusColors.entries) {
          final fg = AppColors.readableOn(e.value, b);
          final bg = Color.alphaBlend(e.value.withValues(alpha: 0.15), base);
          expect(AppColors.contrastRatio(fg, bg), greaterThanOrEqualTo(4.5),
              reason: '${e.key} in $b');
        }
      }
    });

    test('white text on the brand red button meets AA', () {
      expect(AppColors.contrastRatio(Colors.white, AppColors.primaryRed),
          greaterThanOrEqualTo(4.5));
    });

    for (final b in Brightness.values) {
      testWidgets('status chips pass textContrastGuideline ($b)',
          (tester) async {
        await tester.pumpWidget(_app(
          Scaffold(
            body: Wrap(children: [
              for (final e in _statusColors.entries)
                StatusChip(label: 'Status ${e.key}', color: e.value),
            ]),
          ),
          brightness: b,
        ));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  });

  group('tap targets and labels', () {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('RequestCard (${locale.languageCode})', (tester) async {
        await tester.pumpWidget(_app(
          Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
              RequestCard(
                request: _request(),
                distanceKm: 3.2,
                onTap: () {},
                actions: [
                  FilledButton(onPressed: () {}, child: const Text('Accept')),
                ],
              ),
            ]),
          ),
          locale: locale,
        ));
        await tester.pumpAndSettle();
        await _expectGuidelines(tester);
      });
    }

    testWidgets('UnitsStepper', (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: Center(child: UnitsStepper(value: 2, onChanged: (_) {})),
      )));
      await _expectGuidelines(tester);
    });

    testWidgets('DonorTravelPanel trip buttons', (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: SingleChildScrollView(
          child: DonorTravelPanel(
            request: _request(),
            commitment: CommitmentModel(
                requestId: 'r1', donorId: 'd1', status: 'agreed'),
          ),
        ),
      )));
      await tester.pump();
      await _expectGuidelines(tester);
    });

    testWidgets('Help screen in Urdu', (tester) async {
      await tester.pumpWidget(
          _app(const HelpScreen(), locale: const Locale('ur')));
      await tester.pumpAndSettle();
      await _expectGuidelines(tester);
    });
  });

  group('large text (2.0x) does not overflow', () {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('RequestCard + Terms (${locale.languageCode})',
          (tester) async {
        tester.view.physicalSize = const Size(360 * 3, 720 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(
          Scaffold(
            body: ListView(padding: const EdgeInsets.all(16), children: [
              RequestCard(
                request: _request(),
                distanceKm: 12,
                actions: [
                  FilledButton(onPressed: () {}, child: const Text('Accept')),
                  OutlinedButton(onPressed: () {}, child: const Text('Decline')),
                ],
              ),
            ]),
          ),
          locale: locale,
          textScale: 2.0,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
            _app(const TermsScreen(), locale: locale, textScale: 2.0));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
