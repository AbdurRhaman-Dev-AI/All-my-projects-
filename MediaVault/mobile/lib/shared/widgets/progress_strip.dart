import 'package:flutter/material.dart';

import '../../app/theme.dart';

class ProgressStrip extends StatelessWidget {
  const ProgressStrip({
    super.key,
    this.value,
    this.color,
    this.height = 3.5,
  });

  /// Value between 0.0 and 1.0, or null for an indeterminate animation.
  final double? value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: LinearProgressIndicator(
        value: value?.clamp(0.0, 1.0),
        minHeight: height,
        backgroundColor: scheme.outlineVariant.withValues(alpha: 0.45),
        valueColor: AlwaysStoppedAnimation<Color>(color ?? AppColors.primary),
      ),
    );
  }
}
