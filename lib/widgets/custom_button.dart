import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Primary filled button with an inline loading state.
class CustomButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool isLoading;
  final Color? backgroundColor;
  final Color? textColor;
  final double? width;
  final double? height;
  final double borderRadius;
  final TextStyle? textStyle;
  final Color? loadingColor;
  final IconData? icon;

  const CustomButton({
    super.key,
    required this.text,
    this.onPressed,
    this.isLoading = false,
    this.backgroundColor,
    this.textColor,
    this.width,
    this.height,
    this.borderRadius = 12,
    this.textStyle,
    this.loadingColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final fg = textColor ?? Colors.white;
    final label = Text(
      text,
      style:
          textStyle ??
          const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    );
    // Minimum (not fixed) height so the label never clips at large text
    // scales; the width stays as requested.
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: height ?? 52),
      child: SizedBox(
        width: width ?? double.infinity,
        child: ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: backgroundColor ?? AppColors.primaryRed,
            foregroundColor: fg,
            disabledBackgroundColor: (backgroundColor ?? AppColors.primaryRed)
                .withValues(alpha: 0.6),
            disabledForegroundColor: fg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(borderRadius),
            ),
            elevation: 0,
            minimumSize: Size(0, height ?? 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          child: isLoading
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      loadingColor ?? fg,
                    ),
                  ),
                )
              : icon == null
              ? label
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 20),
                    const SizedBox(width: 8),
                    Flexible(child: label),
                  ],
                ),
        ),
      ),
    );
  }
}
