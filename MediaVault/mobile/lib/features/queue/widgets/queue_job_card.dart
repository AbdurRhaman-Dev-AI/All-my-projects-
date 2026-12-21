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
    this.onSaveToPhone,
  });

  final QueueJob job;
  final VoidCallback? onCancel;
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

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: job.thumbnailUrl != null
                      ? CachedNetworkImage(
                          imageUrl: job.thumbnailUrl!,
                          httpHeaders: const {
                            'Referrer-Policy': 'no-referrer'
                          },
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => _StatusIconBox(
                            status: job.status,
                            color: statusColor,
                          ),
                        )
                      : _StatusIconBox(status: job.status, color: statusColor),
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
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(
                          label: job.status.label,
                          color: statusColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      job.caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          humanizeFormatId(job.formatId),
                          style: AppTheme.monoStyle(
                            fontSize: 10,
                            color: scheme.outline,
                          ),
                        ),
                        Text(
                          _telemetryText(),
                          style: AppTheme.monoStyle(
                            fontSize: 10,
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
          const SizedBox(height: 11),
          ProgressStrip(
            value: job.status == QueueStatus.queued
                ? null
                : (job.percent / 100.0).clamp(0.0, 1.0),
            color: statusColor,
          ),
          if (job.status.isActive && onCancel != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onCancel,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onSurfaceVariant,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Cancel'),
              ),
            ),
          ],
          if (job.status == QueueStatus.completed && job.mediaId != null) ...[
            if (job.exportedPaths.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Saved: ${job.exportedPaths.first}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.monoStyle(
                  fontSize: 10,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (onSaveToPhone != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: onSaveToPhone,
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  icon: const Icon(Icons.save_alt_rounded, size: 17),
                  label: const Text('Save to Downloads'),
                ),
              ),
            ],
          ],
          if (job.error != null && job.error!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                job.error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  color: scheme.error,
                ),
              ),
            ),
          ],
        ],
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
      child: Icon(icon, size: 22, color: color),
    );
  }
}
