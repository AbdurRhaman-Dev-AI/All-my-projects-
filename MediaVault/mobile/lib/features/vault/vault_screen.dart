import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/constants/api_constants.dart';
import '../../core/utils/formatters.dart';
import '../../shared/widgets/empty_state.dart';
import '../../state/inspector_provider.dart';
import '../../state/library_provider.dart';
import '../../state/queue_provider.dart';
import '../../state/settings_provider.dart';
import '../queue/widgets/batch_download_sheet.dart';
import 'media_detail_screen.dart';
import 'widgets/inspect_sheet.dart';
import 'widgets/media_grid_card.dart';
import 'widgets/url_ingest_bar.dart';

class VaultScreen extends ConsumerStatefulWidget {
  const VaultScreen({
    super.key,
    required this.onGoToQueue,
    required this.onGoToSettings,
  });

  final VoidCallback onGoToQueue;
  final VoidCallback onGoToSettings;

  @override
  ConsumerState<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends ConsumerState<VaultScreen> {
  Future<void> _handleInspect(String rawUrl) async {
    final res = await ref.read(inspectorProvider.notifier).inspect(rawUrl);
    if (!mounted || res == null) return;

    final defaultFormat = ref.read(settingsProvider).defaultFormat;
    final queued = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InspectSheet(
        result: res,
        defaultFormat: defaultFormat,
        folderLabelResolver: (mediaType) =>
            ref.read(settingsProvider).folderLabelFor(mediaType),
        onChangeFolder: (mediaType) async {
          final picked = await ref
              .read(settingsProvider.notifier)
              .pickFolderFor(mediaType);
          return picked?.label;
        },
        onDownload: ({
          required formatId,
          required tags,
          required notes,
          required downloadSubtitles,
        }) async {
          await ref.read(queueProvider.notifier).enqueue(
                inspected: res,
                formatId: formatId,
                tags: tags,
                notes: notes,
                downloadSubtitles: downloadSubtitles,
              );
        },
        onDownloadPlaylist: res.playlistVideoUrls.length > 1
            ? (formatId) async {
                await ref.read(queueProvider.notifier).enqueueBatch(
                      urls: res.playlistVideoUrls,
                      formatId: formatId,
                    );
              }
            : null,
      ),
    );

    if (queued == true && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: const Text('Downloading & auto-saving to Gallery...'),
          action: SnackBarAction(
            label: 'Queue',
            textColor: AppColors.primary,
            onPressed: widget.onGoToQueue,
          ),
        ),
      );
    }
  }

  Future<void> _openBatch() async {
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
    if (count != null && count > 0 && mounted) {
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      widget.onGoToQueue();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            'Queued $count item${count == 1 ? '' : 's'} — auto-saving to Gallery',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final library = ref.watch(libraryProvider);
    final inspector = ref.watch(inspectorProvider);
    final engineStatus =
        ref.watch(settingsProvider.select((s) => s.engineStatus));

    final width = MediaQuery.sizeOf(context).width;
    final crossAxisCount = width >= 600 ? 3 : 2;

    final (dotColor, statusText) = switch (engineStatus) {
      EngineStatus.ready => (AppColors.success, 'Ready'),
      EngineStatus.error => (AppColors.danger, 'Error'),
    };

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () =>
            ref.read(libraryProvider.notifier).refresh(forceReload: true),
        color: AppColors.primary,
        child: CustomScrollView(
          cacheExtent: 500,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Clean Minimal Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(11),
                      child: Image.asset(
                        'assets/icon/app_icon.png',
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MediaVault',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            '${library.stats.totalItems} items · ${formatBytes(library.stats.totalSizeBytes)}',
                            style: AppTheme.monoStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _openBatch,
                      style: FilledButton.styleFrom(
                        backgroundColor:
                            AppColors.primary.withValues(alpha: 0.18),
                        foregroundColor: AppColors.secondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        minimumSize: const Size(0, 36),
                      ),
                      icon: const Icon(Icons.layers_rounded, size: 17),
                      label: const Text(
                        'Batch',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      onTap: widget.onGoToSettings,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dotColor,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              statusText,
                              style: AppTheme.monoStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // URL Ingest Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: UrlIngestBar(
                  isInspecting: inspector.isInspecting,
                  onInspect: _handleInspect,
                ),
              ),
            ),

            // Inline inspect error banner
            if (inspector.error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            inspector.error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () =>
                              ref.read(inspectorProvider.notifier).clearError(),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Filter Pills (no search bar)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      _FilterPill(
                        label: 'All',
                        selected: !library.hasActiveFilter,
                        onTap: () =>
                            ref.read(libraryProvider.notifier).clearFilters(),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Videos',
                        selected: library.mediaTypeFilter == 'video',
                        onTap: () => ref
                            .read(libraryProvider.notifier)
                            .selectMediaTypeFilter('video'),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Audio',
                        selected: library.mediaTypeFilter == 'audio',
                        onTap: () => ref
                            .read(libraryProvider.notifier)
                            .selectMediaTypeFilter('audio'),
                      ),
                      const SizedBox(width: 8),
                      _FilterPill(
                        label: 'Images',
                        selected: library.mediaTypeFilter == 'image',
                        onTap: () => ref
                            .read(libraryProvider.notifier)
                            .selectMediaTypeFilter('image'),
                      ),
                      for (final p in library.stats.platforms) ...[
                        const SizedBox(width: 8),
                        _FilterPill(
                          label:
                              '${resolvePlatformMeta(p.platform, siteName: p.siteName).label} (${p.count})',
                          selected: library.platformFilter == p.platform,
                          onTap: () => ref
                              .read(libraryProvider.notifier)
                              .selectPlatformFilter(p.platform),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            // Body Content
            if (library.isLoading && library.items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              )
            else if (library.items.isEmpty && library.stats.totalItems > 0)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.filter_list_off_rounded,
                  title: 'No items in this filter',
                  subtitle:
                      'Try switching back to All to see all ${library.stats.totalItems} saved items.',
                  actionLabel: 'Show All',
                  onAction: () =>
                      ref.read(libraryProvider.notifier).clearFilters(),
                ),
              )
            else if (library.items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.cloud_download_outlined,
                  title: 'Your Vault is empty',
                  subtitle:
                      'Paste any YouTube, Instagram, Pinterest, TikTok, Facebook, or X link above — or share directly from those apps.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.76,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final item = library.items[index];
                      return MediaGridCard(
                        item: item,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MediaDetailScreen(item: item),
                            ),
                          );
                        },
                      );
                    },
                    childCount: library.items.length,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.16)
                : scheme.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primary : scheme.outlineVariant,
              width: selected ? 1.2 : 0.9,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? (isDark ? AppColors.secondary : AppColors.primary)
                      : scheme.onSurfaceVariant,
                ),
          ),
        ),
      ),
    );
  }
}
