import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/media_item.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/platform_chip.dart';

class MediaGridCard extends StatelessWidget {
  const MediaGridCard({
    super.key,
    required this.item,
    required this.onTap,
  });

  final MediaItem item;
  final VoidCallback onTap;

  IconData get _typeIcon {
    switch (item.mediaType) {
      case 'audio':
        return Icons.music_note_rounded;
      case 'carousel':
        return Icons.collections_rounded;
      case 'image':
        return Icons.image_rounded;
      default:
        return Icons.play_arrow_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final duration = formatDuration(item.duration);

    return RepaintBoundary(
      child: GlassCard(
        padding: EdgeInsets.zero,
        borderRadius: 14,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildThumb(scheme.surfaceContainerHigh),
                  Positioned(
                    top: 6,
                    left: 6,
                    child: PlatformChip(
                      platform: item.platform,
                      siteName: item.siteName,
                      compact: true,
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(_typeIcon, size: 12, color: Colors.white),
                    ),
                  ),
                  if (duration.isNotEmpty || item.primaryFilePaths.length > 1)
                    Positioned(
                      bottom: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          duration.isNotEmpty
                              ? duration
                              : '${item.primaryFilePaths.length}',
                          style: AppTheme.monoStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.caption.isNotEmpty ? item.caption : 'Saved media',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.creator,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        formatBytes(item.fileSize),
                        style: AppTheme.monoStyle(
                          fontSize: 12,
                          color: scheme.outline,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumb(Color fallbackColor) {
    final path = item.thumbnailPath;
    if (path != null && path.isNotEmpty) {
      if (path.startsWith('http://') || path.startsWith('https://')) {
        return CachedNetworkImage(
          imageUrl: path,
          memCacheWidth: 420,
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 120),
          placeholder: (_, __) => Container(color: fallbackColor),
          errorWidget: (_, __, ___) =>
              _PlaceholderArt(icon: _typeIcon, color: fallbackColor),
        );
      }
      // Avoid synchronous existsSync() disk I/O during grid scrolling
      return Image.file(
        File(path),
        cacheWidth: 420,
        gaplessPlayback: true,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            _PlaceholderArt(icon: _typeIcon, color: fallbackColor),
      );
    }
    return _PlaceholderArt(icon: _typeIcon, color: fallbackColor);
  }
}

class _PlaceholderArt extends StatelessWidget {
  const _PlaceholderArt({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color,
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: 26,
        color: Theme.of(context)
            .colorScheme
            .onSurfaceVariant
            .withValues(alpha: 0.45),
      ),
    );
  }
}
