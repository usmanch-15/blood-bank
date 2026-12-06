import 'package:flutter/material.dart';

/// Application color palette
class AppColors {
  // Primary Colors
  static const Color primaryRed = Color(0xFFDC143C); // Crimson Red
  static const Color primaryDarkRed = Color(0xFF8B0000);
  static const Color primaryLightRed = Color(0xFFFF6B6B);

  // Secondary Colors
  static const Color secondaryBlue = Color(0xFF2196F3);
  static const Color secondaryGreen = Color(0xFF4CAF50);

  // Background Colors
  static const Color backgroundLight = Color(0xFFF5F5F5);
  static const Color backgroundWhite = Color(0xFFFFFFFF);
  static const Color backgroundDark = Color(0xFF121212);

  /// Light fill for text inputs.
  static const Color surfaceField = Color(0xFFFAFAFA);

  // Text Colors
  static const Color textPrimary = Color(0xFF212121);
  static const Color textSecondary = Color(0xFF757575);
  static const Color textLight = Color(0xFFBDBDBD);

  // Status Colors
  static const Color success = Color(0xFF4CAF50);
  static const Color warning = Color(0xFFFF9800);
  static const Color error = Color(0xFFF44336);
  static const Color info = Color(0xFF2196F3);

  // Gradient
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryRed, primaryDarkRed],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Additional Colors for Onboarding
  static const Color onboardingRed = Color(0xFFD32F2F); // Added for onboarding

  /// A shade of [color] usable as *text* on a pale tint of itself (status
  /// chips, badges) with at least WCAG AA 4.5:1 contrast: darkened in light
  /// mode, lightened in dark mode. Background colours stay unchanged.
  static Color readableOn(Color color, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1E1E1E) : Colors.white;
    // Chips paint a ~12-15% tint of the colour behind the text.
    final bg = Color.alphaBlend(color.withValues(alpha: 0.15), base);
    var hsl = HSLColor.fromColor(color);
    for (var i = 0; i < 20; i++) {
      final c = hsl.toColor();
      if (contrastRatio(c, bg) >= 4.6) return c;
      final l = (hsl.lightness + (dark ? 0.05 : -0.05)).clamp(0.0, 1.0);
      hsl = hsl.withLightness(l);
    }
    return hsl.toColor();
  }

  /// WCAG 2.x contrast ratio between two opaque colours (1..21).
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }
}
