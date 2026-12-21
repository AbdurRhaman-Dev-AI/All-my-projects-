import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/media_item.dart';
import 'settings_provider.dart';

class LibraryState {
  const LibraryState({
    this.items = const [],
    this.stats = const LibraryStats(),
    this.searchQuery = '',
    this.platformFilter = 'all',
    this.mediaTypeFilter = 'all',
    this.isLoading = false,
    this.error,
  });

  final List<MediaItem> items;
  final LibraryStats stats;
  final String searchQuery;
  final String platformFilter;
  final String mediaTypeFilter;
  final bool isLoading;
  final String? error;

  LibraryState copyWith({
    List<MediaItem>? items,
    LibraryStats? stats,
    String? searchQuery,
    String? platformFilter,
    String? mediaTypeFilter,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return LibraryState(
      items: items ?? this.items,
      stats: stats ?? this.stats,
      searchQuery: searchQuery ?? this.searchQuery,
      platformFilter: platformFilter ?? this.platformFilter,
      mediaTypeFilter: mediaTypeFilter ?? this.mediaTypeFilter,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class LibraryNotifier extends Notifier<LibraryState> {
  @override
  LibraryState build() {
    ref.watch(settingsProvider.select((s) => s.serverUrl));
    Future.microtask(refresh);
    return const LibraryState(isLoading: true);
  }

  Future<void> refresh() async {
    final repo = ref.read(repositoryProvider);
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        repo.getMedia(
          query: state.searchQuery,
          platform: state.platformFilter,
          mediaType: state.mediaTypeFilter,
        ),
        repo.getStats(),
      ]);
      state = state.copyWith(
        items: results[0] as List<MediaItem>,
        stats: results[1] as LibraryStats,
        isLoading: false,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  Future<void> setSearchQuery(String query) async {
    if (query == state.searchQuery) return;
    state = state.copyWith(searchQuery: query);
    await refresh();
  }

  Future<void> setPlatformFilter(String platform) async {
    if (platform == state.platformFilter) return;
    state = state.copyWith(platformFilter: platform);
    await refresh();
  }

  Future<void> setMediaTypeFilter(String mediaType) async {
    if (mediaType == state.mediaTypeFilter) return;
    state = state.copyWith(mediaTypeFilter: mediaType);
    await refresh();
  }

  Future<MediaItem> updateItem(
    String mediaId, {
    required List<String> tags,
    required String notes,
  }) async {
    final repo = ref.read(repositoryProvider);
    final updated = await repo.updateMedia(mediaId, tags: tags, notes: notes);
    state = state.copyWith(
      items: [
        for (final item in state.items) item.id == mediaId ? updated : item,
      ],
    );
    return updated;
  }

  Future<void> deleteItem(String mediaId) async {
    final previous = state.items;
    state = state.copyWith(
      items: previous.where((x) => x.id != mediaId).toList(),
    );
    try {
      await ref.read(repositoryProvider).deleteMedia(mediaId);
      final stats = await ref.read(repositoryProvider).getStats();
      state = state.copyWith(stats: stats);
    } catch (e) {
      state = state.copyWith(items: previous, error: e.toString());
      rethrow;
    }
  }
}

final libraryProvider =
    NotifierProvider<LibraryNotifier, LibraryState>(LibraryNotifier.new);
