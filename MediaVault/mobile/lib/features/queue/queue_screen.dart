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
        onSubmit: ({required urls, required formatId, required tags}) async {
          await ref.read(queueProvider.notifier).enqueueBatch(
                urls: urls,
                formatId: formatId,
                tags: tags,
              );
        },
      ),
    );
    if (count != null && count > 0 && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Queued $count link${count == 1 ? '' : 's'}')),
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
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Queue',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      Text(
                        '${queue.activeCount} active · ${queue.jobs.length} total',
                        style: AppTheme.monoStyle(
                          fontSize: 10,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openBatch(context, ref),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.layers_rounded, size: 16),
                  label: const Text('Batch', style: TextStyle(fontSize: 12.5)),
                ),
                if (queue.hasDone)
                  IconButton(
                    onPressed: () =>
                        ref.read(queueProvider.notifier).clearCompleted(),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Clear completed',
                    icon: const Icon(Icons.cleaning_services_rounded, size: 18),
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
                        'Paste a link in Vault or tap Batch to queue multiple links at once.',
                    actionLabel: 'Batch Download',
                    onAction: () => _openBatch(context, ref),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                    itemCount: queue.jobs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final job = queue.jobs[index];
                      return QueueJobCard(
                        job: job,
                        onCancel: job.status.isActive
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
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
