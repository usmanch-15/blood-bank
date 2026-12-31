import 'package:bloodbank/constants/app_colors.dart';
import 'package:bloodbank/constants/app_theme.dart';
import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/screens/admin/web/widgets/admin_console_ui.dart';
import 'package:bloodbank/screens/settings/about_screen.dart';
import 'package:bloodbank/screens/settings/help_support_screen.dart';
import 'package:bloodbank/screens/settings/legal/legal_document_screen.dart';
import 'package:bloodbank/widgets/dashboard_components.dart';
import 'package:bloodbank/widgets/donor_feed_widgets.dart';
import 'package:bloodbank/widgets/status_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _harness({
  required Widget child,
  required Locale locale,
  required ThemeData theme,
  double textScale = 1.0,
}) {
  return MaterialApp(
    locale: locale,
    theme: theme,
    supportedLocales: const [Locale('en'), Locale('ur')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: widget!,
    ),
    home: child,
  );
}

void main() {
  test('AppLocalizations Urdu entries have no English placeholders or stage refs', () {
    final en = AppLocalizations(const Locale('en'));
    final ur = AppLocalizations(const Locale('ur'));

    expect(en.matchingMedicalNote, isNotEmpty);
    expect(ur.matchingMedicalNote, isNot(en.matchingMedicalNote));
    expect(ur.callUnavailableUntilAcceptance, isNot(en.callUnavailableUntilAcceptance));
    expect(en.callUnavailableUntilAcceptance, isNot(contains('Stage')));
    expect(ur.callUnavailableUntilAcceptance, isNot(contains('Stage')));
    expect(ur.sendRequest, isNot(en.sendRequest));
    expect(ur.sendRequest, isNot('Send request'));
  });

  testWidgets('AboutScreen and HelpSupportScreen render in Light and Dark modes at 390px and 2.0x text scale', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      await tester.pumpWidget(
        _harness(
          locale: const Locale('ur'),
          theme: theme,
          textScale: 2.0,
          child: const AboutScreen(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(Directionality.of(tester.element(find.byType(AboutScreen))), TextDirection.rtl);

      await tester.pumpWidget(
        _harness(
          locale: const Locale('en'),
          theme: theme,
          textScale: 2.0,
          child: const HelpSupportScreen(),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Admin console UI primitives scale cleanly across 320px, 768px, and 1280px viewports', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final size in const [Size(320, 640), Size(768, 1024), Size(1280, 800)]) {
      tester.view.physicalSize = size;
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          _harness(
            locale: const Locale('en'),
            theme: theme,
            textScale: 1.5,
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AdminPageHeader(
                      eyebrow: 'Analytics',
                      title: 'Blood Connect Analytics',
                      subtitle: 'Donor and fulfilment overview',
                      live: true,
                      actions: [
                        AdminFilterBox(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<int>(
                              value: 30,
                              items: const [
                                DropdownMenuItem(value: 30, child: Text('30 days')),
                              ],
                              onChanged: (_) {},
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        AdminMetricCard(
                          label: 'Total Donors',
                          value: '128',
                          icon: Icons.people_alt_rounded,
                          color: AppColors.primaryRed,
                        ),
                        const AdminPanelCard(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              AdminStatusPill(status: 'pending_review'),
                              AdminStatusPill(status: 'fulfilled'),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    DashboardPanel(
                      child: MetricStatCard(
                        label: 'Donations',
                        value: '4',
                        icon: Icons.water_drop_outlined,
                        accent: AppColors.primaryRed,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('Stage 7 LegalDocumentScreen, DonorFeedStateView, and StatusBadge render in Light and Dark at 320px/2.0x', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final locale in const [Locale('en'), Locale('ur')]) {
      for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
        await tester.pumpWidget(
          _harness(
            locale: locale,
            theme: theme,
            textScale: 2.0,
            child: const LegalDocumentScreen(
              title: 'Privacy Policy',
              content: 'Sample legal terms and donor privacy notice.',
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(
          _harness(
            locale: locale,
            theme: theme,
            textScale: 2.0,
            child: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: Column(
                  children: [
                    DonorFeedStateView(loading: false, error: 'offline'),
                    SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        StatusBadge.verified(),
                        UrgencyBadge(urgency: 'life_threatening'),
                        BloodTypeBadge(bloodGroup: 'O-'),
                        DonorMarkerAvatar(bloodGroup: 'A+'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
    }
  });
}
