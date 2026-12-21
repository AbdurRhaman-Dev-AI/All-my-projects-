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
      query: state.searchQuery,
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

  void setSearchQuery(String query) {
    if (query == state.searchQuery) return;
    state = state.copyWith(searchQuery: query);
    _applyFilters();
  }

  void setPlatformFilter(String platform) {
    if (platform == state.platformFilter) return;
    state = state.copyWith(platformFilter: platform);
    _applyFilters();
  }

  void setMediaTypeFilter(String mediaType) {
    if (mediaType == state.mediaTypeFilter) return;
    state = state.copyWith(mediaTypeFilter: mediaType);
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
