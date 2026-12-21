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
        borderRadius: 18,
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
                  top: 8,
                  left: 8,
                  child: PlatformChip(
                    platform: item.platform,
                    siteName: item.siteName,
                    compact: true,
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(_typeIcon, size: 13, color: Colors.white),
                  ),
                ),
                if (duration.isNotEmpty || item.primaryFilePaths.length > 1)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        duration.isNotEmpty
                            ? duration
                            : '${item.primaryFilePaths.length} items',
                        style: AppTheme.monoStyle(
                          fontSize: 10,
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
            padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.caption.isNotEmpty ? item.caption : 'Saved media',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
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
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      formatBytes(item.fileSize),
                      style: AppTheme.monoStyle(
                        fontSize: 10,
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
          fadeInDuration: const Duration(milliseconds: 140),
          placeholder: (_, __) => Container(color: fallbackColor),
          errorWidget: (_, __, ___) =>
              _PlaceholderArt(icon: _typeIcon, color: fallbackColor),
        );
      }
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          cacheWidth: 420,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              _PlaceholderArt(icon: _typeIcon, color: fallbackColor),
        );
      }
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
        size: 30,
        color: Theme.of(context)
            .colorScheme
            .onSurfaceVariant
            .withValues(alpha: 0.45),
      ),
    );
  }
}
