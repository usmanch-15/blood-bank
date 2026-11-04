import 'package:flutter/material.dart';

class AnimatedCountChip extends StatelessWidget {
  final String label;
  final int count;

  const AnimatedCountChip({
    super.key,
    required this.label,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Chip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: '),
          TweenAnimationBuilder<int>(
            tween: IntTween(begin: 0, end: count),
            duration:
                reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
            builder:
                (_, value, __) => Text(
                  '$value',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
          ),
        ],
      ),
    );
  }
}
