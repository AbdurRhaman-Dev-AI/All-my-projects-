import 'dart:async';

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
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 120), () {
      ref.read(libraryProvider.notifier).setSearchQuery(value);
    });
  }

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
      ),
    );

    if (queued == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Downloading on your device...'),
          action: SnackBarAction(
            label: 'Queue',
            textColor: AppColors.primary,
            onPressed: widget.onGoToQueue,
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
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Compact Header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Image.asset(
                        'assets/icon/app_icon.png',
                        width: 34,
                        height: 34,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'MediaVault',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.4,
                            ),
                          ),
                          Text(
                            '${library.stats.totalItems} items · ${formatBytes(library.stats.totalSizeBytes)}',
                            style: AppTheme.monoStyle(
                              fontSize: 10,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InkWell(
                      onTap: widget.onGoToSettings,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dotColor,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              statusText,
                              style: AppTheme.monoStyle(
                                fontSize: 10,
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

            // Compact URL Ingest Bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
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
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 16,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            inspector.error!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () =>
                              ref.read(inspectorProvider.notifier).clearError(),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                          icon: const Icon(Icons.close_rounded, size: 15),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Compact Search (no full-screen rebuild per keystroke)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search captions, @creator, #tags...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    prefixIconConstraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 34,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    suffixIcon: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _searchController,
                      builder: (_, value, __) => value.text.isEmpty
                          ? const SizedBox.shrink()
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                ref
                                    .read(libraryProvider.notifier)
                                    .setSearchQuery('');
                              },
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.close_rounded, size: 16),
                            ),
                    ),
                  ),
                ),
              ),
            ),

            // Compact Filter Pills
            SliverToBoxAdapter(
              child: SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  children: [
                    _FilterPill(
                      label: 'All',
                      selected: library.mediaTypeFilter == 'all' &&
                          library.platformFilter == 'all',
                      onTap: () {
                        ref
                            .read(libraryProvider.notifier)
                            .setMediaTypeFilter('all');
                        ref
                            .read(libraryProvider.notifier)
                            .setPlatformFilter('all');
                      },
                    ),
                    const SizedBox(width: 6),
                    _FilterPill(
                      label: 'Videos',
                      selected: library.mediaTypeFilter == 'video',
                      onTap: () => ref
                          .read(libraryProvider.notifier)
                          .setMediaTypeFilter(
                            library.mediaTypeFilter == 'video'
                                ? 'all'
                                : 'video',
                          ),
                    ),
                    const SizedBox(width: 6),
                    _FilterPill(
                      label: 'Audio',
                      selected: library.mediaTypeFilter == 'audio',
                      onTap: () => ref
                          .read(libraryProvider.notifier)
                          .setMediaTypeFilter(
                            library.mediaTypeFilter == 'audio'
                                ? 'all'
                                : 'audio',
                          ),
                    ),
                    const SizedBox(width: 6),
                    _FilterPill(
                      label: 'Images',
                      selected: library.mediaTypeFilter == 'image',
                      onTap: () => ref
                          .read(libraryProvider.notifier)
                          .setMediaTypeFilter(
                            library.mediaTypeFilter == 'image'
                                ? 'all'
                                : 'image',
                          ),
                    ),
                    for (final p in library.stats.platforms) ...[
                      const SizedBox(width: 6),
                      _FilterPill(
                        label:
                            '${resolvePlatformMeta(p.platform, siteName: p.siteName).label} (${p.count})',
                        selected: library.platformFilter == p.platform,
                        onTap: () => ref
                            .read(libraryProvider.notifier)
                            .setPlatformFilter(
                              library.platformFilter == p.platform
                                  ? 'all'
                                  : p.platform,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            // Body Content
            if (library.isLoading && library.items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              )
            else if (library.items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.cloud_download_outlined,
                  title: 'Your Vault is empty',
                  subtitle:
                      'Paste any YouTube, Instagram, TikTok, Facebook, or X link above — or share directly from those apps.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.80,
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
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primary.withValues(alpha: isDark ? 0.25 : 0.16)
                : scheme.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primary : scheme.outlineVariant,
              width: selected ? 1.1 : 0.8,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            softWrap: false,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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
