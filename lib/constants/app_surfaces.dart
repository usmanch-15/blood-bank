import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Neutral healthcare-fintech surface tokens keeping emergency urgency and
/// primary actions visually distinct with verified contrast in Light & Dark mode.
abstract final class AppSurfaces {
  static ColorScheme scheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return ColorScheme.fromSeed(
      seedColor: AppColors.primaryRed,
      brightness: brightness,
    ).copyWith(
      primary: dark ? AppColors.darkModePrimary : AppColors.primaryRed,
      onPrimary: dark ? const Color(0xFF520812) : Colors.white,
      primaryContainer:
          dark ? const Color(0xFF4D1420) : const Color(0xFFFCE8EB),
      onPrimaryContainer:
          dark ? const Color(0xFFFFD9DD) : const Color(0xFF7A0F1D),
      secondary: dark ? AppColors.infoDark : AppColors.secondaryBlue,
      onSecondary: dark ? const Color(0xFF0A2547) : Colors.white,
      secondaryContainer:
          dark ? const Color(0xFF172B4D) : const Color(0xFFDBEAFE),
      onSecondaryContainer:
          dark ? const Color(0xFFDBEAFE) : const Color(0xFF1E3A8A),
      error: dark ? AppColors.errorDark : AppColors.error,
      onError: dark ? const Color(0xFF4A0D0D) : Colors.white,
      errorContainer:
          dark ? const Color(0xFF4B161B) : const Color(0xFFFEE2E2),
      onErrorContainer:
          dark ? const Color(0xFFFECACA) : const Color(0xFF7F1D1D),
      surface: dark ? AppColors.backgroundDark : AppColors.backgroundLight,
      surfaceContainerLowest:
          dark ? const Color(0xFF0B0F14) : AppColors.backgroundWhite,
      surfaceContainerLow:
          dark ? AppColors.surfaceDark : AppColors.backgroundWhite,
      surfaceContainer:
          dark ? AppColors.surfaceElevatedDark : AppColors.surfaceAlt,
      surfaceContainerHigh:
          dark ? const Color(0xFF253040) : const Color(0xFFE7ECF2),
      surfaceContainerHighest:
          dark ? const Color(0xFF2E3B4E) : const Color(0xFFDDE3EC),
      onSurface: dark ? const Color(0xFFF1F5F9) : AppColors.textPrimary,
      onSurfaceVariant: dark ? AppColors.textLight : AppColors.textSecondary,
      outline: dark ? const Color(0xFF64748B) : const Color(0xFF7B8794),
      outlineVariant: dark ? AppColors.borderDark : AppColors.border,
    );
  }
}
