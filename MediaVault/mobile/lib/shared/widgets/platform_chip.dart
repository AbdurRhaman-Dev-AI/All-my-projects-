import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';

class PlatformChip extends StatelessWidget {
  const PlatformChip({
    super.key,
    required this.platform,
    this.siteName,
    this.compact = false,
  });

  final String platform;
  final String? siteName;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final meta = resolvePlatformMeta(platform, siteName: siteName);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.black.withValues(alpha: 0.58)
            : Colors.white.withValues(alpha: 0.90),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: meta.color.withValues(alpha: 0.35),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(meta.icon, size: compact ? 13 : 15, color: meta.color),
          if (!compact) ...[
            const SizedBox(width: 6),
            Text(
              meta.label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}
