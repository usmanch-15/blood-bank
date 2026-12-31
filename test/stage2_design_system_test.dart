import 'package:bloodbank/constants/app_theme.dart';
import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/widgets/app_custom_widgets.dart';
import 'package:bloodbank/widgets/dashboard_components.dart';
import 'package:bloodbank/widgets/empty_state.dart';
import 'package:bloodbank/widgets/loading_shimmer.dart';
import 'package:bloodbank/widgets/premium_states.dart';
import 'package:bloodbank/widgets/premium_ui.dart' as premium;
import 'package:bloodbank/widgets/status_badge.dart' as badge;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Light and Dark themes maintain contrast and AppBar foreground flexibility', () {
    final light = AppTheme.lightTheme;
    final dark = AppTheme.darkTheme;

    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.colorScheme.surface, isNot(equals(dark.colorScheme.surface)));
    // Title text style must inherit AppBar foregroundColor rather than forcing dark ink on colored headers.
    expect(light.appBarTheme.titleTextStyle?.color, isNull);
    expect(dark.appBarTheme.titleTextStyle?.color, isNull);

    final darkFilledBg = dark.filledButtonTheme.style?.backgroundColor?.resolve({});
    final darkFilledFg = dark.filledButtonTheme.style?.foregroundColor?.resolve({});
    expect(darkFilledBg, isNot(equals(darkFilledFg)));
  });

  test('UrgencyBadge resolves to a single shared type from both exports', () {
    const badgeFromStatus = badge.UrgencyBadge(urgency: 'Critical');
    const badgeFromPremium = premium.UrgencyBadge(urgency: 'Critical');
    expect(badgeFromStatus.runtimeType, equals(badgeFromPremium.runtimeType));
  });

  for (final dark in [false, true]) {
    for (final lang in ['en', 'ur']) {
      testWidgets(
        'Stage 2 design system components render cleanly in $lang / dark=$dark at 320px width',
        (tester) async {
          tester.view.physicalSize = const Size(320, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);

          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ur')],
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              builder:
                  (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: const TextScaler.linear(2)),
                    child: child!,
                  ),
              home: Scaffold(
                appBar: AppBar(title: const Text('Blood Connect')),
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const MetricStatCard(
                        label: 'Verified Donations',
                        value: '12',
                        icon: Icons.bloodtype_outlined,
                      ),
                      const SizedBox(height: 12),
                      const StatCard(
                        label: 'Reward Points',
                        value: '250',
                        icon: Icons.stars_outlined,
                      ),
                      const SizedBox(height: 12),
                      const ProfileCard(
                        name: 'Ahmed Khan',
                        subtitle: 'Verified Donor',
                      ),
                      const RequestCard(
                        bloodGroup: 'AB+',
                        hospitalName: 'Nishtar Hospital Multan',
                        location: 'Multan, Pakistan',
                        status: 'Pending',
                        urgency: 'life_threatening',
                      ),
                      DonorCard(
                        name: 'Hamza Tariq',
                        bloodGroup: 'O-',
                        subtitle: 'Approx. 4 km away',
                        onCall: () {},
                      ),
                      const Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          badge.StatusBadge.verified(),
                          badge.UrgencyBadge(urgency: 'Urgent'),
                          badge.BloodTypeBadge(bloodGroup: 'B+'),
                          premium.VerifiedBadge(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      PrimaryButton(
                        text: 'Create Blood Request',
                        icon: Icons.add_rounded,
                        onPressed: () {},
                      ),
                      const SizedBox(height: 8),
                      SecondaryButton(
                        text: 'Find Nearby Donors',
                        onPressed: () {},
                      ),
                      const SizedBox(height: 12),
                      const EmptyState(
                        title: 'No items yet',
                        message: 'Matching updates will appear here.',
                      ),
                      AppErrorState(onRetry: () {}),
                      PremiumEmptyState(title: 'Nothing queued', onAction: () {}),
                      PremiumErrorState(onRetry: () {}),
                      const LoadingShimmer.card(height: 64),
                      const PremiumLoading(rows: 1),
                    ],
                  ),
                ),
              ),
            ),
          );

          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          expect(find.text('Critical'), findsOneWidget);
        },
      );
    }
  }
}
