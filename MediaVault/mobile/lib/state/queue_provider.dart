import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/api_constants.dart';
import '../data/models/inspect_result.dart';
import '../data/models/queue_job.dart';
import 'library_provider.dart';
import 'settings_provider.dart';

class QueueState {
  const QueueState({
    this.jobs = const [],
    this.isLoading = false,
    this.error,
  });

  final List<QueueJob> jobs;
  final bool isLoading;
  final String? error;

  int get activeCount => jobs.where((j) => j.status.isActive).length;
  int get completedCount =>
      jobs.where((j) => j.status == QueueStatus.completed).length;
  bool get hasDone => jobs.any(
        (j) =>
            j.status == QueueStatus.completed || j.status == QueueStatus.failed,
      );

  QueueState copyWith({
    List<QueueJob>? jobs,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return QueueState(
      jobs: jobs ?? this.jobs,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class QueueNotifier extends Notifier<QueueState> {
  Timer? _pollTimer;
  int _lastCompletedCount = 0;

  @override
  QueueState build() {
    ref.watch(settingsProvider.select((s) => s.serverUrl));
    ref.onDispose(_stopPolling);
    Future.microtask(refresh);
    return const QueueState(isLoading: true);
  }

  void _ensurePolling() {
    if (_pollTimer != null) return;
    _pollTimer = Timer.periodic(ApiConstants.queuePollInterval, (_) {
      refresh(silent: true);
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> refresh({bool silent = false}) async {
    if (!silent) {
      state = state.copyWith(isLoading: true, clearError: true);
    }
    try {
      final jobs = await ref.read(repositoryProvider).getQueue();
      final completed =
          jobs.where((j) => j.status == QueueStatus.completed).length;
      final hasActive = jobs.any((j) => j.status.isActive);

      state = state.copyWith(
        jobs: jobs,
        isLoading: false,
        clearError: true,
      );

      if (completed > _lastCompletedCount) {
        ref.read(libraryProvider.notifier).refresh();
      }
      _lastCompletedCount = completed;

      if (hasActive) {
        _ensurePolling();
      } else {
        _stopPolling();
      }
    } catch (e) {
      if (!silent) {
        state = state.copyWith(isLoading: false, error: e.toString());
      }
      _stopPolling();
    }
  }

  Future<QueueJob> enqueue({
    required InspectResult inspected,
    required String formatId,
    List<String> tags = const [],
    String notes = '',
    bool downloadSubtitles = false,
    bool forceMode = false,
  }) async {
    final job = await ref.read(repositoryProvider).startDownload(
          inspected: inspected,
          formatId: formatId,
          tags: tags,
          notes: notes,
          downloadSubtitles: downloadSubtitles,
          forceMode: forceMode,
        );
    state = state.copyWith(jobs: [job, ...state.jobs], clearError: true);
    _ensurePolling();
    return job;
  }

  Future<List<QueueJob>> enqueueBatch({
    required List<String> urls,
    required String formatId,
    List<String> tags = const [],
    bool downloadSubtitles = false,
  }) async {
    final created = await ref.read(repositoryProvider).startBatchDownload(
          urls: urls,
          formatId: formatId,
          tags: tags,
          downloadSubtitles: downloadSubtitles,
        );
    state = state.copyWith(jobs: [...created, ...state.jobs], clearError: true);
    _ensurePolling();
    return created;
  }

  Future<void> clearCompleted() async {
    await ref.read(repositoryProvider).clearCompletedQueue();
    await refresh();
  }
}

final queueProvider =
    NotifierProvider<QueueNotifier, QueueState>(QueueNotifier.new);
