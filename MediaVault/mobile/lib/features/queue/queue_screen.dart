import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models/queue_job.dart';
import '../../shared/widgets/empty_state.dart';
import '../../state/queue_provider.dart';
import '../../state/settings_provider.dart';
import '../vault/media_detail_screen.dart';
import 'widgets/batch_download_sheet.dart';
import 'widgets/queue_job_card.dart';

class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  Future<void> _openBatch(BuildContext context, WidgetRef ref) async {
    final defaultFormat = ref.read(settingsProvider).defaultFormat;
    final count = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => BatchDownloadSheet(
        defaultFormat: defaultFormat,
        onSubmit: ({
          required urls,
          required formatId,
          required tags,
          required playlistLimit,
        }) async {
          final created = await ref.read(queueProvider.notifier).enqueueBatch(
                urls: urls,
                formatId: formatId,
                tags: tags,
                playlistLimit: playlistLimit,
              );
          return created.length;
        },
      ),
    );
    if (count != null && count > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Queued $count item${count == 1 ? '' : 's'} — downloading at once',
          ),
        ),
      );
    }
  }

  Future<void> _openJobMedia(
    BuildContext context,
    WidgetRef ref,
    QueueJob job,
  ) async {
    final mediaId = job.mediaId;
    if (mediaId == null) return;
    final all = await ref.read(localVaultRepositoryProvider).loadAll();
    final item = all.where((x) => x.id == mediaId).firstOrNull;
    if (item == null || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MediaDetailScreen(item: item)),
    );
  }

  Future<void> _exportJob(
    BuildContext context,
    WidgetRef ref,
    QueueJob job,
  ) async {
    final mediaId = job.mediaId;
    if (mediaId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final all = await ref.read(localVaultRepositoryProvider).loadAll();
      final item = all.where((x) => x.id == mediaId).firstOrNull;
      if (item == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Item not found in Vault.')),
        );
        return;
      }
      final customUri =
          ref.read(settingsProvider).folderUriFor(item.mediaType);
      final saved = await ref
          .read(localVaultRepositoryProvider)
          .exportFilesToDownloads(
            item.primaryFilePaths,
            mediaType: item.mediaType,
            customTreeUri: customUri,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            saved.isNotEmpty
                ? 'Saved to ${saved.first}'
                : 'No files found to save.',
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Save failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(queueProvider);
    final theme = Theme.of(context);

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Queue',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${queue.activeCount} active · ${queue.pausedCount} paused · ${queue.jobs.length} history',
                        style: AppTheme.monoStyle(
                          fontSize: 12.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openBatch(context, ref),
                  icon: const Icon(Icons.layers_rounded, size: 19),
                  label: const Text(
                    'Batch',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                  ),
                ),
                if (queue.hasDone)
                  IconButton(
                    onPressed: () =>
                        ref.read(queueProvider.notifier).clearCompleted(),
                    tooltip: 'Clear completed',
                    icon: const Icon(Icons.cleaning_services_rounded, size: 21),
                  ),
              ],
            ),
          ),
          Expanded(
            child: queue.jobs.isEmpty
                ? EmptyState(
                    icon: Icons.queue_rounded,
                    title: 'No downloads yet',
                    subtitle:
                        'Paste a link in Vault or tap Batch to queue as many links as you want.',
                    actionLabel: 'Batch Download',
                    onAction: () => _openBatch(context, ref),
                  )
                : ListView.separated(
                    cacheExtent: 400,
                    addAutomaticKeepAlives: false,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: queue.jobs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final job = queue.jobs[index];
                      return QueueJobCard(
                        job: job,
                        onPause: (job.status == QueueStatus.downloading ||
                                job.status == QueueStatus.queued)
                            ? () => ref
                                .read(queueProvider.notifier)
                                .pause(job.jobId)
                            : null,
                        onResume: (job.status == QueueStatus.paused ||
                                job.status == QueueStatus.failed)
                            ? () => ref
                                .read(queueProvider.notifier)
                                .resume(job.jobId)
                            : null,
                        onCancel: job.status.isInFlight
                            ? () => ref
                                .read(queueProvider.notifier)
                                .cancel(job.jobId)
                            : null,
                        onRetry: job.status == QueueStatus.failed
                            ? () => ref
                                .read(queueProvider.notifier)
                                .retry(job.jobId)
                            : null,
                        onOpen: job.status == QueueStatus.completed
                            ? () => _openJobMedia(context, ref, job)
                            : null,
                        onSaveToPhone: job.status == QueueStatus.completed
                            ? () => _exportJob(context, ref, job)
                            : null,
                        onRemove: !job.status.isActive
                            ? () => ref
                                .read(queueProvider.notifier)
                                .removeJob(job.jobId)
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
