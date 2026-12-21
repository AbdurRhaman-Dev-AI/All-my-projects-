import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/queue_job.dart';
import '../../../shared/widgets/glass_card.dart';
import '../../../shared/widgets/progress_strip.dart';
import '../../../shared/widgets/status_pill.dart';

class QueueJobCard extends StatelessWidget {
  const QueueJobCard({
    super.key,
    required this.job,
    this.onPause,
    this.onResume,
    this.onCancel,
    this.onRetry,
    this.onOpen,
    this.onSaveToPhone,
    this.onRemove,
  });

  final QueueJob job;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;
  final VoidCallback? onSaveToPhone;
  final VoidCallback? onRemove;

  Color _statusColor() {
    switch (job.status) {
      case QueueStatus.downloading:
        return AppColors.primary;
      case QueueStatus.processing:
        return AppColors.secondary;
      case QueueStatus.paused:
        return AppColors.warning;
      case QueueStatus.completed:
        return AppColors.success;
      case QueueStatus.failed:
        return AppColors.danger;
      case QueueStatus.queued:
        return const Color(0xFF8B91A0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final statusColor = _statusColor();

    return RepaintBoundary(
      child: GlassCard(
        padding: const EdgeInsets.all(13),
        borderRadius: 16,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: job.thumbnailUrl != null
                        ? CachedNetworkImage(
                            imageUrl: job.thumbnailUrl!,
                            memCacheWidth: 180,
                            httpHeaders: const {
                              'Referrer-Policy': 'no-referrer'
                            },
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => _StatusIconBox(
                              status: job.status,
                              color: statusColor,
                            ),
                          )
                        : _StatusIconBox(
                            status: job.status,
                            color: statusColor,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              job.creator,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          StatusPill(
                            label: job.status.label,
                            color: statusColor,
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        job.caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        _formatSummary(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.monoStyle(
                          fontSize: 12,
                          color: scheme.outline,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _telemetryText(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.monoStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ProgressStrip(
              value: job.status == QueueStatus.queued
                  ? null
                  : (job.percent / 100.0).clamp(0.0, 1.0),
              color: statusColor,
            ),
            if (job.status.isInFlight) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (job.status == QueueStatus.paused && onResume != null) ...[
                    FilledButton.tonalIcon(
                      onPressed: onResume,
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            AppColors.primary.withValues(alpha: 0.2),
                        foregroundColor: AppColors.secondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Resume'),
                    ),
                    const SizedBox(width: 8),
                  ] else if ((job.status == QueueStatus.downloading ||
                          job.status == QueueStatus.queued) &&
                      onPause != null) ...[
                    OutlinedButton.icon(
                      onPressed: onPause,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.warning,
                        side: BorderSide(
                          color: AppColors.warning.withValues(alpha: 0.5),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.pause_rounded, size: 18),
                      label: const Text('Pause'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (onCancel != null)
                    TextButton.icon(
                      onPressed: onCancel,
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.onSurfaceVariant,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 17),
                      label: const Text('Cancel'),
                    ),
                ],
              ),
            ],
            if (job.status == QueueStatus.completed && job.mediaId != null) ...[
              if (job.exportedPaths.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        _savedBadgeLabel(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.monoStyle(
                          fontSize: 11.5,
                          color: AppColors.success,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  if (onRemove != null)
                    IconButton(
                      onPressed: onRemove,
                      tooltip: 'Remove from history',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: scheme.outline,
                      ),
                    ),
                  const Spacer(),
                  if (onOpen != null)
                    OutlinedButton.icon(
                      onPressed: onOpen,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Open'),
                    ),
                  if (job.exportedPaths.isEmpty && onSaveToPhone != null) ...[
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: onSaveToPhone,
                      icon: const Icon(Icons.save_alt_rounded, size: 17),
                      label: const Text('Save'),
                    ),
                  ],
                ],
              ),
            ],
            if (job.error != null && job.error!.isNotEmpty) ...[
              const SizedBox(height: 9),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: scheme.error,
                      ),
                    ),
                    if (job.status == QueueStatus.failed) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (onRemove != null)
                            TextButton(
                              onPressed: onRemove,
                              style: TextButton.styleFrom(
                                foregroundColor: scheme.onSurfaceVariant,
                              ),
                              child: const Text('Remove'),
                            ),
                          if (onResume != null && job.downloadedBytes > 0)
                            TextButton.icon(
                              onPressed: onResume,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.warning,
                              ),
                              icon: const Icon(Icons.play_arrow_rounded, size: 17),
                              label: const Text('Resume'),
                            ),
                          if (onRetry != null)
                            TextButton.icon(
                              onPressed: onRetry,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primary,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text('Retry'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _savedBadgeLabel() {
    final path = job.exportedPaths.first;
    final dest = job.mediaType == 'audio' ? 'Saved to Music' : 'Saved to Gallery';
    return '$dest · $path';
  }

  String _formatSummary() {
    final fmt = humanizeFormatId(job.formatId);
    if (job.resolution != null &&
        job.resolution!.isNotEmpty &&
        !fmt.toUpperCase().contains(job.resolution!.toUpperCase())) {
      return '$fmt · ${job.resolution}';
    }
    return fmt;
  }

  String _telemetryText() {
    final parts = <String>[];
    if (job.downloadedBytes > 0 && job.totalBytes > 0) {
      parts.add(
        '${formatBytes(job.downloadedBytes)} / ${formatBytes(job.totalBytes)}',
      );
    } else if (job.downloadedBytes > 0) {
      parts.add(formatBytes(job.downloadedBytes));
    }
    parts.add('${job.percent.round()}%');
    if (job.speed != null && job.speed!.isNotEmpty) parts.add(job.speed!);
    if (job.eta != null && job.eta!.isNotEmpty) parts.add('ETA ${job.eta!}');
    return parts.join(' · ');
  }
}

class _StatusIconBox extends StatelessWidget {
  const _StatusIconBox({required this.status, required this.color});

  final QueueStatus status;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final icon = switch (status) {
      QueueStatus.completed => Icons.check_circle_rounded,
      QueueStatus.failed => Icons.error_rounded,
      QueueStatus.paused => Icons.pause_circle_rounded,
      _ => Icons.downloading_rounded,
    };
    return Container(
      color: color.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Icon(icon, size: 24, color: color),
    );
  }
}
