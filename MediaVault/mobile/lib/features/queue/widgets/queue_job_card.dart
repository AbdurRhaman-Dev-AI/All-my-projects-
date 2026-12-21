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
    this.onCancel,
    this.onRetry,
    this.onOpen,
    this.onSaveToPhone,
  });

  final QueueJob job;
  final VoidCallback? onCancel;
  final VoidCallback? onRetry;
  final VoidCallback? onOpen;
  final VoidCallback? onSaveToPhone;

  Color _statusColor() {
    switch (job.status) {
      case QueueStatus.downloading:
        return AppColors.primary;
      case QueueStatus.processing:
        return AppColors.secondary;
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
        padding: const EdgeInsets.all(11),
        borderRadius: 14,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: job.thumbnailUrl != null
                        ? CachedNetworkImage(
                            imageUrl: job.thumbnailUrl!,
                            memCacheWidth: 160,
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
                const SizedBox(width: 10),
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
                              style: theme.textTheme.labelSmall?.copyWith(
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
                      const SizedBox(height: 2),
                      Text(
                        job.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            humanizeFormatId(job.formatId),
                            style: AppTheme.monoStyle(
                              fontSize: 9.5,
                              color: scheme.outline,
                            ),
                          ),
                          Text(
                            _telemetryText(),
                            style: AppTheme.monoStyle(
                              fontSize: 9.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ProgressStrip(
              value: job.status == QueueStatus.queued
                  ? null
                  : (job.percent / 100.0).clamp(0.0, 1.0),
              color: statusColor,
            ),
            if (job.status.isActive && onCancel != null) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onCancel,
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.onSurfaceVariant,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 14),
                  label: const Text('Cancel', style: TextStyle(fontSize: 11.5)),
                ),
              ),
            ],
            if (job.status == QueueStatus.completed && job.mediaId != null) ...[
              if (job.exportedPaths.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Saved: ${job.exportedPaths.first}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.monoStyle(
                    fontSize: 9.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (onOpen != null) ...[
                    OutlinedButton.icon(
                      onPressed: onOpen,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        minimumSize: const Size(0, 30),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 15),
                      label: const Text('Open', style: TextStyle(fontSize: 11.5)),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (onSaveToPhone != null)
                    FilledButton.tonalIcon(
                      onPressed: onSaveToPhone,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        minimumSize: const Size(0, 30),
                      ),
                      icon: const Icon(Icons.save_alt_rounded, size: 14),
                      label: const Text('Save', style: TextStyle(fontSize: 11.5)),
                    ),
                ],
              ),
            ],
            if (job.error != null && job.error!.isNotEmpty) ...[
              const SizedBox(height: 7),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        job.error!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: scheme.error,
                        ),
                      ),
                    ),
                    if (job.status == QueueStatus.failed && onRetry != null) ...[
                      const SizedBox(width: 6),
                      TextButton.icon(
                        onPressed: onRetry,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 28),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 14),
                        label: const Text(
                          'Retry',
                          style: TextStyle(fontSize: 11.5),
                        ),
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

  String _telemetryText() {
    final parts = <String>['${job.percent.round()}%'];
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
      _ => Icons.downloading_rounded,
    };
    return Container(
      color: color.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: color),
    );
  }
}
