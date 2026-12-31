/// Centralized 8-point spacing, radius, icon, and layout constraints.
///
/// Strict 8-pt base rhythm:
/// - `4px` (`xs`): micro gaps
/// - `8px` (`sm`): compact spacing
/// - `16px` (`lg`): standard padding
/// - `24px` (`xxl`): section spacing
/// - `32px` (`xxxl`): major separation
/// - `40px` (`sectionLarge`): larger layout block spacing
/// - `48px` (`huge`): generous layout spacing & minimum touch targets
class AppSpacing {
  AppSpacing._();

  // Padding / gap scale
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double sectionLarge = 40;
  static const double huge = 48;

  // Canonical 8-pt aliases
  static const double g4 = 4;
  static const double g8 = 8;
  static const double g16 = 16;
  static const double g24 = 24;
  static const double g32 = 32;
  static const double g40 = 40;
  static const double g48 = 48;

  // Border radius scale
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 20;
  static const double radiusPill = 24;
  static const double radiusFull = 999;

  // Icon sizes
  static const double iconSm = 16;
  static const double iconMd = 24;
  static const double iconLg = 32;
  static const double iconXl = 48;

  // Elevation levels
  static const double elevationNone = 0;
  static const double elevationLow = 2;
  static const double elevationMedium = 4;
  static const double elevationHigh = 8;

  // Accessibility & Layout constraints
  static const double touchTargetMin = 48;
  static const double maxAuthWidth = 480;
  static const double maxContentWidth = 720;
}
