import 'package:flutter/material.dart';

import '../../app/theme.dart';

class ProgressStrip extends StatelessWidget {
  const ProgressStrip({
    super.key,
    this.value,
    this.color,
    this.height = 3.0,
  });

  /// Value between 0.0 and 1.0, or null for an indeterminate animation.
  final double? value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = scheme.outlineVariant.withValues(alpha: 0.45);
    final animColor = AlwaysStoppedAnimation<Color>(color ?? AppColors.primary);

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: value == null
          ? LinearProgressIndicator(
              minHeight: height,
              backgroundColor: bg,
              valueColor: animColor,
            )
          : TweenAnimationBuilder<double>(
              tween: Tween<double>(end: value!.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              builder: (_, animated, __) => LinearProgressIndicator(
                value: animated,
                minHeight: height,
                backgroundColor: bg,
                valueColor: animColor,
              ),
            ),
    );
  }
}
