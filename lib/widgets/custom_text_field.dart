import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/app_spacing.dart';

enum TextFieldVariant { outlined, filled }

/// ✅ ENHANCED — kept every existing parameter name/behavior unchanged
/// (controller, label, hint, prefixIcon, suffixIcon, obscureText, enabled,
/// keyboardType, validator, onChanged, maxLines) so the 4 existing call
/// sites in donor_profile_screen.dart keep working exactly as before.
/// Added: helperText, errorText display polish, counter/maxLength,
/// filled/outlined variant switch, and a focus-aware border color.
class CustomTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final bool obscureText;
  final bool enabled;
  final bool readOnly;
  final TextInputType? keyboardType;
  final FocusNode? focusNode;
  final String? Function(String?)? validator;
  final void Function(String)? onChanged;
  final int? maxLines;

  // ✅ NEW
  final String? helperText;
  final int? maxLength;
  final TextFieldVariant variant;
  final List<TextInputFormatter>? inputFormatters;

  const CustomTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.prefixIcon,
    this.suffixIcon,
    this.obscureText = false,
    this.enabled = true,
    this.readOnly = false,
    this.keyboardType,
    this.focusNode,
    this.validator,
    this.onChanged,
    this.maxLines = 1,
    this.helperText,
    this.maxLength,
    this.variant = TextFieldVariant.filled,
    this.inputFormatters,
  });

  @override
  Widget build(BuildContext context) {
    final isFilled = variant == TextFieldVariant.filled;
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return TextFormField(
      controller: controller,
      obscureText: obscureText,
      enabled: enabled,
      readOnly: readOnly,
      keyboardType: keyboardType,
      focusNode: focusNode,
      inputFormatters: inputFormatters,
      validator: validator,
      onChanged: onChanged,
      maxLines: maxLines,
      maxLength: maxLength,
      style: Theme.of(context).textTheme.bodyLarge,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        helperMaxLines: 2,
        prefixIcon:
            prefixIcon != null
                ? Icon(
                  prefixIcon,
                  size: AppSpacing.iconSm + 4,
                  color: colors.onSurfaceVariant,
                )
                : null,
        suffixIcon: suffixIcon,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: colors.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: colors.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: colors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(color: colors.error, width: 1.8),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          borderSide: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        filled: true,
        fillColor:
            enabled
                ? (isFilled
                    ? (isDark
                        ? colors.surfaceContainer
                        : colors.surfaceContainerLowest)
                    : Colors.transparent)
                : colors.surfaceContainerHighest.withValues(alpha: 0.5),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
      ),
    );
  }
}
