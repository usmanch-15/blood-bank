import 'package:flutter/material.dart';
import '../utils/app_animations.dart';

/// ✅ NEW — skeleton loading placeholders. Implemented with a plain
/// AnimationController (no extra pubspec dependency needed) rather than
/// pulling in the `shimmer` package just for this.
class LoadingShimmer extends StatefulWidget {
  final double width;
  final double height;
  final BorderRadius? borderRadius;

  const LoadingShimmer({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius,
  });

  /// Preset: a card-shaped shimmer block (for list items while loading).
  const LoadingShimmer.card({super.key, this.height = 90})
    : width = double.infinity,
      borderRadius = const BorderRadius.all(Radius.circular(12));

  /// Preset: a circular avatar-shaped shimmer.
  const LoadingShimmer.circle({super.key, double size = 48})
    : width = size,
      height = size,
      borderRadius = null;

  @override
  State<LoadingShimmer> createState() => _LoadingShimmerState();
}

class _LoadingShimmerState extends State<LoadingShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!AppMotion.reduceMotion(context)) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCircle =
        widget.borderRadius == null && widget.width == widget.height;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor =
        isDark ? const Color(0xFF1E2734) : const Color(0xFFE9EDF2);
    final highlightColor =
        isDark ? const Color(0xFF2B3748) : const Color(0xFFF6F8FA);
    if (AppMotion.reduceMotion(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
          borderRadius:
              isCircle ? null : (widget.borderRadius ?? BorderRadius.circular(8)),
          color: baseColor,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value; // 0 -> 1 looping
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
            borderRadius:
                isCircle
                    ? null
                    : (widget.borderRadius ?? BorderRadius.circular(8)),
            gradient: LinearGradient(
              begin: Alignment(-1 + t * 2, 0),
              end: Alignment(1 + t * 2, 0),
              colors: [baseColor, highlightColor, baseColor],
              stops: const [0.2, 0.5, 0.8],
            ),
          ),
        );
      },
    );
  }
}

/// A ready-made "list of cards" skeleton — drop this in wherever a
/// StreamBuilder/FutureBuilder is in its loading (`ConnectionState.waiting`) state.
class LoadingShimmerList extends StatelessWidget {
  final int itemCount;

  const LoadingShimmerList({super.key, this.itemCount = 4});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        itemCount,
        (i) => const Padding(
          padding: EdgeInsets.only(bottom: 12),
          child: LoadingShimmer.card(),
        ),
      ),
    );
  }
}

/// Memory-bounded lazy network image with shimmer loading placeholder and safe error fallback.
class LazyNetworkImage extends StatelessWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final int? cacheWidth;
  final int? cacheHeight;
  final Widget? fallback;

  const LazyNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.cacheWidth,
    this.cacheHeight,
    this.fallback,
  });

  @override
  Widget build(BuildContext context) {
    if (imageUrl.trim().isEmpty) {
      return fallback ?? const SizedBox.shrink();
    }
    final image = Image.network(
      imageUrl,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return LoadingShimmer(
          width: width ?? double.infinity,
          height: height ?? 100,
          borderRadius: borderRadius,
        );
      },
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || AppMotion.reduceMotion(context)) {
          return child;
        }
        return AnimatedOpacity(
          opacity: frame == null ? 0 : 1,
          duration: AppMotion.fast,
          curve: AppMotion.snappy,
          child: child,
        );
      },
      errorBuilder: (_, __, ___) => fallback ?? const SizedBox.shrink(),
    );
    if (borderRadius == null) return image;
    return ClipRRect(borderRadius: borderRadius!, child: image);
  }
}
