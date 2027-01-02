import 'package:flutter/material.dart';

/// Unified healthcare + fintech color palette for Blood Connect.
class AppColors {
  // Primary Healthcare Brand Crimson
  static const Color primaryRed = Color(0xFFC81E32);
  static const Color primaryRedDeep = Color(0xFF9E1324);
  static const Color primaryDarkRed = Color(0xFF8B0000);
  static const Color primaryLightRed = Color(0xFFFF6B7A);
  static const Color darkModePrimary = Color(0xFFFF8A95);

  // Secondary Accents
  static const Color secondaryBlue = Color(0xFF2563EB);
  static const Color secondaryGreen = Color(0xFF16A34A);

  // Light Mode Canvas & Fintech Surfaces
  static const Color backgroundLight = Color(0xFFF7F8FA);
  static const Color backgroundWhite = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF1F4F8);
  static const Color border = Color(0xFFE2E7EE);
  static const Color borderStrong = Color(0xFFCBD5E1);

  // Dark Mode Slate Canvas & Surfaces
  static const Color backgroundDark = Color(0xFF0F141B);
  static const Color surfaceDark = Color(0xFF171E28);
  static const Color surfaceElevatedDark = Color(0xFF1E2734);
  static const Color borderDark = Color(0xFF2A3544);

  // Ink Text Colors
  static const Color textPrimary = Color(0xFF141821);
  static const Color textSecondary = Color(0xFF526071);
  static const Color textLight = Color(0xFF94A3B8);
  static const Color textHint = Color(0xFF94A3B8);

  // Semantic Healthcare Status Colors
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFD97706);
  static const Color error = Color(0xFFDC2626);
  static const Color info = Color(0xFF2563EB);

  static const Color successDark = Color(0xFF4ADE80);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color errorDark = Color(0xFFF87171);
  static const Color infoDark = Color(0xFF60A5FA);

  // Elevation & Shadow Tokens
  static const Color shadowLight = Color(0x0D141821);
  static const Color shadowMedium = Color(0x1A141821);
  static const Color shadowRed = Color(0x2EC81E32);

  // Ambient Light & Selective Glass Tokens
  static const Color ambientCrimsonLight = Color(0x14C81E32);
  static const Color ambientCrimsonDark = Color(0x29FF6B7A);
  static const Color ambientEmergencyLight = Color(0x1ADC2626);
  static const Color ambientEmergencyDark = Color(0x2EEB445A);
  static const Color glassLightFill = Color(0xD6FFFFFF);
  static const Color glassDarkFill = Color(0xCC171E28);
  static const Color glassLightBorder = Color(0xB3FFFFFF);
  static const Color glassDarkBorder = Color(0x40FFFFFF);

  // Brand & Status Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryRed, primaryRedDeep],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkGradient = LinearGradient(
    colors: [primaryDarkRed, Color(0xFF5E0A14)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient heroGradient = LinearGradient(
    colors: [primaryRed, primaryRedDeep, primaryDarkRed],
    stops: [0.0, 0.55, 1.0],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const Color onboardingRed = primaryRedDeep;

  static const LinearGradient redToOrangeGradient = LinearGradient(
    colors: [primaryRed, warning],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient blueGradient = LinearGradient(
    colors: [secondaryBlue, Color(0xFF1D4ED8)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient greenGradient = LinearGradient(
    colors: [secondaryGreen, Color(0xFF15803D)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    colors: [backgroundLight, backgroundWhite],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient darkBackgroundGradient = LinearGradient(
    colors: [backgroundDark, surfaceDark],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// Returns an adaptive status tone with legible contrast in Light and Dark mode.
  static Color adaptiveSuccess(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? successDark : success;

  static Color adaptiveWarning(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? warningDark : warning;

  static Color adaptiveError(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? errorDark : error;

  static Color adaptiveInfo(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? infoDark : info;

  /// Resolves semantic status colors consistently across Light and Dark modes
  /// for Success, Error, Warning, Information, Pending, Accepted, Completed, Rejected.
  static Color semanticStatusColor(BuildContext context, String status) {
    switch (status.trim().toLowerCase()) {
      case 'success':
      case 'verified':
      case 'approved':
      case 'accepted':
      case 'agreed':
      case 'completed':
      case 'fulfilled':
      case 'donated':
      case 'eligible':
      case 'active':
        return adaptiveSuccess(context);
      case 'warning':
      case 'pending':
      case 'requested':
      case 'in_progress':
      case 'partially_fulfilled':
      case 'en_route':
      case 'arrived':
      case 'waiting':
        return adaptiveWarning(context);
      case 'error':
      case 'rejected':
      case 'cancelled':
      case 'expired':
      case 'failed':
      case 'critical':
      case 'emergency':
      case 'suspended':
        return adaptiveError(context);
      case 'info':
      case 'information':
      case 'open':
      case 'created':
      default:
        return adaptiveInfo(context);
    }
  }
}
