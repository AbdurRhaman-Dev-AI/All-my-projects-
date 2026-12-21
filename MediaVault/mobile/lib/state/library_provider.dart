import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/api_constants.dart';
import '../data/models/media_item.dart';
import 'settings_provider.dart';

class LibraryState {
  const LibraryState({
    this.items = const [],
    this.stats = const LibraryStats(),
    this.platformFilter = 'all',
    this.mediaTypeFilter = 'all',
    this.isLoading = false,
    this.error,
  });

  final List<MediaItem> items;
  final LibraryStats stats;
  final String platformFilter;
  final String mediaTypeFilter;
  final bool isLoading;
  final String? error;

  bool get hasActiveFilter =>
      platformFilter != 'all' || mediaTypeFilter != 'all';

  LibraryState copyWith({
    List<MediaItem>? items,
    LibraryStats? stats,
    String? platformFilter,
    String? mediaTypeFilter,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return LibraryState(
      items: items ?? this.items,
      stats: stats ?? this.stats,
      platformFilter: platformFilter ?? this.platformFilter,
      mediaTypeFilter: mediaTypeFilter ?? this.mediaTypeFilter,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class LibraryNotifier extends Notifier<LibraryState> {
  List<MediaItem> _allItems = const [];

  @override
  LibraryState build() {
    Future.microtask(() => refresh(forceReload: true));
    return const LibraryState(isLoading: true);
  }

  void _applyFilters() {
    final repo = ref.read(localVaultRepositoryProvider);
    final filtered = repo.filterItems(
      _allItems,
      platform: state.platformFilter,
      mediaType: state.mediaTypeFilter,
    );
    state = state.copyWith(
      items: filtered,
      stats: repo.computeStats(_allItems),
      isLoading: false,
      clearError: true,
    );
  }

  Future<void> refresh({bool forceReload = false}) async {
    final repo = ref.read(localVaultRepositoryProvider);
    if (_allItems.isEmpty) {
      state = state.copyWith(isLoading: true, clearError: true);
    }
    try {
      _allItems = await repo.loadAll(forceReload: forceReload);
      _applyFilters();
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: e.toString(),
      );
    }
  }

  /// Selects a platform filter pill and clears mediaTypeFilter so tapping
  /// e.g. `Instagram (1)` ALWAYS displays all Instagram items.
  void selectPlatformFilter(String platform) {
    final target = normalizePlatform(platform);
    if (state.platformFilter == target && state.mediaTypeFilter == 'all') {
      state = state.copyWith(platformFilter: 'all', mediaTypeFilter: 'all');
    } else {
      state = state.copyWith(platformFilter: target, mediaTypeFilter: 'all');
    }
    _applyFilters();
  }

  /// Selects a media type filter pill (Videos/Audio/Images) and clears
  /// platformFilter so there are never conflicting hidden filters.
  void selectMediaTypeFilter(String mediaType) {
    final target = mediaType.trim().toLowerCase();
    if (state.mediaTypeFilter == target && state.platformFilter == 'all') {
      state = state.copyWith(mediaTypeFilter: 'all', platformFilter: 'all');
    } else {
      state = state.copyWith(mediaTypeFilter: target, platformFilter: 'all');
    }
    _applyFilters();
  }

  void clearFilters() {
    if (!state.hasActiveFilter) return;
    state = state.copyWith(platformFilter: 'all', mediaTypeFilter: 'all');
    _applyFilters();
  }

  Future<MediaItem> updateItem(
    String mediaId, {
    required List<String> tags,
    required String notes,
  }) async {
    final repo = ref.read(localVaultRepositoryProvider);
    final updated = await repo.updateItem(mediaId, tags: tags, notes: notes);
    _allItems = [
      for (final item in _allItems) item.id == mediaId ? updated : item,
    ];
    _applyFilters();
    return updated;
  }

  Future<void> deleteItem(String mediaId) async {
    final repo = ref.read(localVaultRepositoryProvider);
    await repo.deleteItem(mediaId);
    _allItems = _allItems.where((i) => i.id != mediaId).toList();
    _applyFilters();
  }
}

final libraryProvider =
    NotifierProvider<LibraryNotifier, LibraryState>(LibraryNotifier.new);
