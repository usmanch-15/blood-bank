import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_colors.dart';
import 'app_spacing.dart';
import 'app_surfaces.dart';

class AppTheme {
  static const Color crimsonDark = AppColors.primaryRedDeep;

  static const TextTheme _textTheme = TextTheme(
    displaySmall: TextStyle(
      fontSize: 30,
      fontWeight: FontWeight.w800,
      height: 1.15,
      letterSpacing: -0.6,
    ),
    headlineLarge: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      height: 1.18,
      letterSpacing: -0.5,
    ),
    headlineMedium: TextStyle(
      fontSize: 24,
      fontWeight: FontWeight.w800,
      height: 1.22,
      letterSpacing: -0.4,
    ),
    headlineSmall: TextStyle(
      fontSize: 21,
      fontWeight: FontWeight.w700,
      height: 1.25,
      letterSpacing: -0.3,
    ),
    titleLarge: TextStyle(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      height: 1.28,
      letterSpacing: -0.2,
    ),
    titleMedium: TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w600,
      height: 1.35,
      letterSpacing: -0.1,
    ),
    titleSmall: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.35,
    ),
    bodyLarge: TextStyle(
      fontSize: 15.5,
      fontWeight: FontWeight.w400,
      height: 1.45,
    ),
    bodyMedium: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.45,
    ),
    bodySmall: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w400,
      height: 1.4,
    ),
    labelLarge: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelMedium: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
    ),
    labelSmall: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.3,
    ),
  );

  static CardThemeData _cardTheme(ColorScheme scheme) => CardThemeData(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
    ),
    color: scheme.surfaceContainerLow,
    surfaceTintColor: Colors.transparent,
    margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
  );

  static ChipThemeData _chipTheme(ColorScheme scheme) => ChipThemeData(
    backgroundColor: scheme.surfaceContainer,
    selectedColor: scheme.primaryContainer,
    side: BorderSide(color: scheme.outlineVariant),
    labelStyle: TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: scheme.onSurface,
    ),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
    ),
  );

  static DialogThemeData _dialogTheme(ColorScheme scheme) => DialogThemeData(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
      side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
    ),
    backgroundColor: scheme.surfaceContainerLow,
    surfaceTintColor: Colors.transparent,
    elevation: 2,
  );

  static BottomSheetThemeData _bottomSheetTheme(ColorScheme scheme) =>
      BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppSpacing.radiusXl),
          ),
        ),
        elevation: 4,
      );

  static InputDecorationTheme _inputTheme(
    ColorScheme scheme,
    Brightness brightness,
  ) {
    final isDark = brightness == Brightness.dark;
    return InputDecorationTheme(
      filled: true,
      fillColor: isDark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
      hintStyle: TextStyle(
        color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
        fontSize: 14.5,
      ),
      labelStyle: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: scheme.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(color: scheme.error, width: 1.8),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.lg,
      ),
    );
  }

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = AppSurfaces.scheme(brightness);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      textTheme: _textTheme.apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        surfaceTintColor: Colors.transparent,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        systemOverlayStyle: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        ),
        // Intentionally omit explicit color so AppBar foregroundColor (white
        // on crimson headers or scheme.onSurface on default bars) applies cleanly.
        titleTextStyle: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryRed,
          foregroundColor: Colors.white,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          minimumSize: const Size(
            AppSpacing.touchTargetMin,
            AppSpacing.touchTargetMin,
          ),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primaryRed,
          foregroundColor: Colors.white,
          disabledBackgroundColor: scheme.surfaceContainerHighest,
          disabledForegroundColor: scheme.onSurfaceVariant,
          minimumSize: const Size(
            AppSpacing.touchTargetMin,
            AppSpacing.touchTargetMin,
          ),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1,
          ),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
            AppSpacing.touchTargetMin,
            AppSpacing.touchTargetMin,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          ),
          textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(
            AppSpacing.touchTargetMin,
            AppSpacing.touchTargetMin,
          ),
          foregroundColor: scheme.primary,
          textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor:
            isDark ? scheme.surfaceContainerHigh : const Color(0xFF1E2734),
        contentTextStyle: TextStyle(
          color: isDark ? scheme.onSurface : Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.7),
        thickness: 1,
        space: 1,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
            AppSpacing.touchTargetMin,
            AppSpacing.touchTargetMin,
          ),
        ),
      ),
      inputDecorationTheme: _inputTheme(scheme, brightness),
      cardTheme: _cardTheme(scheme),
      chipTheme: _chipTheme(scheme),
      dialogTheme: _dialogTheme(scheme),
      bottomSheetTheme: _bottomSheetTheme(scheme),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  /// Returns the base brightness-resolved glass surface background.
  static Color glassFill(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppColors.glassDarkFill
          : AppColors.glassLightFill;

  /// Returns a crisp hairline border suited for translucent glass surfaces.
  static Color glassBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppColors.glassDarkBorder
          : Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.72);

  /// Returns soft radial ambient crimson tint scaled for the active brightness.
  static Color ambientCrimson(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppColors.ambientCrimsonDark
          : AppColors.ambientCrimsonLight;

  static Color ambientEmergency(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? AppColors.ambientEmergencyDark
          : AppColors.ambientEmergencyLight;

  static final ThemeData lightTheme = _buildTheme(Brightness.light);
  static final ThemeData darkTheme = _buildTheme(Brightness.dark);
}

/// Centralized four-level typography scale (Display, Title, Body, Caption)
/// with language-aware Urdu/RTL metrics so Urdu glyphs retain generous line height
/// and zero negative letter-spacing compression.
abstract final class AppTypography {
  static bool _isUrdu(BuildContext context) =>
      Localizations.maybeLocaleOf(context)?.languageCode == 'ur';

  /// Level 1 — Display: dashboard welcome headings, main titles, emergency headers.
  static TextStyle display(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.headlineMedium;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w800,
          height: urdu ? 1.38 : 1.2,
          letterSpacing: urdu ? 0 : -0.4,
        );
  }

  /// Level 2 — Title: section headings, card titles, metric titles.
  static TextStyle title(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.titleMedium;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w700,
          height: urdu ? 1.42 : 1.28,
          letterSpacing: urdu ? 0 : -0.15,
        );
  }

  /// Level 3 — Body: descriptions, form content, request details, regular text.
  static TextStyle body(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.bodyMedium;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w400))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          height: urdu ? 1.55 : 1.45,
          letterSpacing: 0,
        );
  }

  /// Level 4 — Caption: timestamps, metadata, supporting labels, secondary info.
  static TextStyle caption(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.bodySmall;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
          height: urdu ? 1.48 : 1.38,
          letterSpacing: urdu ? 0 : 0.1,
        );
  }

  /// Page Heading: primary AppBar / top-of-page title (20px Bold).
  static TextStyle pageHeading(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.titleLarge;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w700,
          height: urdu ? 1.4 : 1.24,
          letterSpacing: urdu ? 0 : -0.25,
        );
  }

  /// Subheading: card subtitles, grouped list subheaders (15px SemiBold).
  static TextStyle subheading(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.titleSmall;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w600,
          height: urdu ? 1.44 : 1.32,
          letterSpacing: urdu ? 0 : -0.1,
        );
  }

  /// Label / Button text: concise action labels and form field captions (13.5px SemiBold).
  static TextStyle label(BuildContext context, {Color? color}) {
    final base = Theme.of(context).textTheme.labelLarge;
    final urdu = _isUrdu(context);
    return (base ?? const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))
        .copyWith(
          color: color ?? Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w600,
          height: urdu ? 1.42 : 1.3,
          letterSpacing: urdu ? 0 : 0.05,
        );
  }
}
