import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/models/queue_job.dart';
import '../../shared/widgets/empty_state.dart';
import '../../state/library_provider.dart';
import '../../state/queue_provider.dart';
import '../../state/settings_provider.dart';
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

  Future<void> _exportJob(
    BuildContext context,
    WidgetRef ref,
    QueueJob job,
  ) async {
    final mediaId = job.mediaId;
    if (mediaId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final items = ref.read(libraryProvider).items;
      final item = items.where((x) => x.id == mediaId).firstOrNull;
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
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Queue',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        '${queue.activeCount} active · ${queue.jobs.length} total',
                        style: AppTheme.monoStyle(
                          fontSize: 10.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => _openBatch(context, ref),
                  icon: const Icon(Icons.layers_rounded, size: 17),
                  label: const Text('Batch'),
                ),
                if (queue.hasDone)
                  IconButton(
                    onPressed: () =>
                        ref.read(queueProvider.notifier).clearCompleted(),
                    tooltip: 'Clear completed',
                    icon: const Icon(Icons.cleaning_services_rounded, size: 19),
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
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    itemCount: queue.jobs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final job = queue.jobs[index];
                      return QueueJobCard(
                        job: job,
                        onCancel: job.status.isActive
                            ? () => ref
                                .read(queueProvider.notifier)
                                .cancel(job.jobId)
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
