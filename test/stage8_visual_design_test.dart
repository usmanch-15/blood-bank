import 'package:bloodbank/constants/app_colors.dart';
import 'package:bloodbank/constants/app_spacing.dart';
import 'package:bloodbank/constants/app_theme.dart';
import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/screens/admin/web/widgets/admin_console_ui.dart';
import 'package:bloodbank/widgets/dashboard_components.dart';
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
    builder:
        (context, widget) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: widget!,
        ),
    home: child,
  );
}

void main() {
  test('8-point grid tokens match Stage 8 spacing hierarchy', () {
    expect(AppSpacing.xs, 4);
    expect(AppSpacing.sm, 8);
    expect(AppSpacing.lg, 16);
    expect(AppSpacing.xxl, 24);
    expect(AppSpacing.xxxl, 32);
    expect(AppSpacing.sectionLarge, 40);
    expect(AppSpacing.huge, 48);
    expect(AppSpacing.touchTargetMin, 48);
  });

  testWidgets('AppTypography four-level scale respects English and Urdu RTL metrics', (tester) async {
    late TextStyle enDisplay, enTitle, enBody, enCaption;
    late TextStyle urDisplay, urTitle, urBody, urCaption;

    await tester.pumpWidget(
      _harness(
        locale: const Locale('en'),
        theme: AppTheme.lightTheme,
        child: Builder(
          builder: (context) {
            enDisplay = AppTypography.display(context);
            enTitle = AppTypography.title(context);
            enBody = AppTypography.body(context);
            enCaption = AppTypography.caption(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();

    await tester.pumpWidget(
      _harness(
        locale: const Locale('ur'),
        theme: AppTheme.darkTheme,
        child: Builder(
          builder: (context) {
            urDisplay = AppTypography.display(context);
            urTitle = AppTypography.title(context);
            urBody = AppTypography.body(context);
            urCaption = AppTypography.caption(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pump();

    expect(enDisplay.fontSize! > enTitle.fontSize!, isTrue);
    expect(enTitle.fontSize! > enBody.fontSize!, isTrue);
    expect(enBody.fontSize! >= enCaption.fontSize!, isTrue);

    expect(urDisplay.letterSpacing, 0);
    expect(urTitle.letterSpacing, 0);
    expect(urDisplay.height! >= enDisplay.height!, isTrue);
    expect(urBody.height! >= enBody.height!, isTrue);
    expect(urCaption.color, isNotNull);
  });

  testWidgets(
    'Stage 8 AmbientBackdrop, AmbientHeroCard, GlassSurface, FloatingGlassNavBar, and Admin primitives render cleanly across 320px to 1280px',
    (tester) async {
      const viewports = [
        Size(320, 640),
        Size(360, 760),
        Size(390, 844),
        Size(412, 915),
        Size(768, 1024),
        Size(1280, 800),
      ];

      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final size in viewports) {
        tester.view.physicalSize = size;
        for (final locale in const [Locale('en'), Locale('ur')]) {
          for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
            await tester.pumpWidget(
              _harness(
                locale: locale,
                theme: theme,
                textScale: size.width <= 360 ? 1.5 : 2.0,
                child: Scaffold(
                  extendBody: true,
                  bottomNavigationBar: FloatingGlassNavBar(
                    selectedIndex: 0,
                    onDestinationSelected: (_) {},
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.bloodtype_outlined),
                        label: 'Requests',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.history),
                        label: 'History',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person_outline),
                        label: 'Profile',
                      ),
                    ],
                  ),
                  body: AmbientBackdrop(
                    child: Builder(
                      builder:
                          (context) => SingleChildScrollView(
                            padding: dashboardInsets(context, bottom: 104),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AmbientHeroCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        dashboardText(
                                          context,
                                          'Hello, Donor',
                                          'سلام، عطیہ دہندہ',
                                        ),
                                        style: AppTypography.display(context),
                                      ),
                                      const SizedBox(height: AppSpacing.sm),
                                      const Wrap(
                                        spacing: AppSpacing.sm,
                                        runSpacing: AppSpacing.sm,
                                        children: [
                                          StatusBadge.verified(),
                                          BloodTypeBadge(bloodGroup: 'O+'),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const GlassSurface(
                                  padding: EdgeInsets.all(AppSpacing.lg),
                                  child: Row(
                                    children: [
                                      Icon(Icons.my_location_rounded),
                                      SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Text('Glass overlay control'),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                const AdminGlassBar(
                                  child: AdminPageHeader(
                                    eyebrow: 'Admin',
                                    title: 'Blood Connect Console',
                                    live: true,
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                const AdminAmbientHero(
                                  child: AdminMetricCard(
                                    label: 'Total Donors',
                                    value: '256',
                                    icon: Icons.favorite_rounded,
                                    color: AppColors.primaryRed,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            expect(tester.takeException(), isNull);
          }
        }
      }
    },
  );
}
