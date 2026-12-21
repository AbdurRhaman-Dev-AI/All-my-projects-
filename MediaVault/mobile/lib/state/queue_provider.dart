import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/api_constants.dart';
import '../core/extractors/cookie_helper.dart';
import '../core/extractors/media_extractor_service.dart';
import '../core/platform/android_bridge.dart';
import '../data/models/format_option.dart';
import '../data/models/inspect_result.dart';
import '../data/models/queue_job.dart';
import 'library_provider.dart';
import 'settings_provider.dart';

class QueueState {
  const QueueState({
    this.jobs = const [],
    this.error,
  });

  final List<QueueJob> jobs;
  final String? error;

  int get activeCount => jobs.where((j) => j.status.isActive).length;
  int get pausedCount => jobs.where((j) => j.status.isPaused).length;
  int get inFlightCount => jobs.where((j) => j.status.isInFlight).length;
  bool get hasDone => jobs.any(
        (j) =>
            j.status == QueueStatus.completed || j.status == QueueStatus.failed,
      );

  QueueState copyWith({
    List<QueueJob>? jobs,
    String? error,
    bool clearError = false,
  }) {
    return QueueState(
      jobs: jobs ?? this.jobs,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class QueueNotifier extends Notifier<QueueState> {
  StreamSubscription<Map<String, dynamic>>? _eventsSub;
  final Map<String, QueueJob> _pendingProgress = {};
  Timer? _flushTimer;
  int _counter = 0;
  bool _initialized = false;

  @override
  QueueState build() {
    ref.onDispose(() {
      _flushTimer?.cancel();
      _flushTimer = null;
      _pendingProgress.clear();
      _eventsSub?.cancel();
      _eventsSub = null;
    });
    Future.microtask(_bootstrap);
    return const QueueState();
  }

  void _flushPendingProgress() {
    _flushTimer = null;
    if (_pendingProgress.isEmpty) return;
    final updates = Map<String, QueueJob>.from(_pendingProgress);
    _pendingProgress.clear();

    final list = [...state.jobs];
    final existingIdx = <String, int>{};
    for (var i = 0; i < list.length; i++) {
      existingIdx[list[i].jobId] = i;
    }
    final prepends = <QueueJob>[];
    updates.forEach((id, job) {
      final idx = existingIdx[id];
      if (idx != null) {
        list[idx] = job;
      } else {
        prepends.add(job);
      }
    });
    state = state.copyWith(jobs: prepends.isEmpty ? list : [...prepends, ...list]);
  }

  void _scheduleProgressUpdate(QueueJob updated) {
    final existing = state.jobs.where((j) => j.jobId == updated.jobId).firstOrNull;
    // Flush immediately on status transitions or newly added jobs
    if (existing == null ||
        existing.status != updated.status ||
        updated.status != QueueStatus.downloading) {
      _pendingProgress.remove(updated.jobId);
      _upsertInState(updated);
      return;
    }
    _pendingProgress[updated.jobId] = updated;
    _flushTimer ??= Timer(const Duration(milliseconds: 200), _flushPendingProgress);
  }

  Future<void> _bootstrap() async {
    if (_initialized) return;
    _initialized = true;
    final vault = ref.read(localVaultRepositoryProvider);
    final rootPath = await vault.getRootPath();

    if (Platform.isAndroid) {
      await AndroidBridge.instance.initVaultRoot(rootPath);
      _eventsSub =
          AndroidBridge.instance.downloadEventsStream.listen(_handleNativeEvent);
      try {
        final snapshot = await AndroidBridge.instance.getQueueSnapshot();
        final jobs = snapshot.map(QueueJob.fromJson).toList();
        state = state.copyWith(jobs: jobs);
      } catch (_) {
        final fallback = await vault.loadQueueHistory();
        state = state.copyWith(jobs: fallback);
      }
    } else {
      final fallback = await vault.loadQueueHistory();
      state = state.copyWith(jobs: fallback);
    }
  }

  void _handleNativeEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    switch (type) {
      case 'jobUpdate':
        final rawJob = event['job'];
        if (rawJob is Map) {
          final updated = QueueJob.fromJson(
            Map<String, dynamic>.from(rawJob),
          );
          _scheduleProgressUpdate(updated);
        }
      case 'jobRemoved':
        final id = event['job_id']?.toString();
        if (id != null) {
          _pendingProgress.remove(id);
          state = state.copyWith(
            jobs: state.jobs.where((j) => j.jobId != id).toList(),
          );
        }
      case 'historyCleared':
        _pendingProgress.clear();
        state = state.copyWith(
          jobs: state.jobs.where((j) => j.status.isInFlight).toList(),
        );
      case 'libraryUpdated':
        ref.read(libraryProvider.notifier).refresh(forceReload: true);
    }
  }

  void _upsertInState(QueueJob job) {
    final idx = state.jobs.indexWhere((j) => j.jobId == job.jobId);
    if (idx >= 0) {
      final list = [...state.jobs];
      list[idx] = job;
      state = state.copyWith(jobs: list);
    } else {
      state = state.copyWith(jobs: [job, ...state.jobs]);
    }
  }

  String _nextId() {
    _counter++;
    return '${DateTime.now().microsecondsSinceEpoch}_$_counter';
  }

  Map<String, dynamic> _buildDownloadSpec({
    required InspectResult inspected,
    required FormatOption selected,
    required bool autoExport,
    required String? customTreeUri,
  }) {
    final imgs = (selected.customImageUrls != null &&
            selected.customImageUrls!.isNotEmpty)
        ? selected.customImageUrls!
        : inspected.imageUrls;
    final headers = selected.headers.isNotEmpty
        ? selected.headers
        : inspected.downloadHeaders;

    String mode;
    if (selected.kind == 'image' && imgs.isNotEmpty) {
      mode = 'image';
    } else if (selected.kind == 'audio' && selected.extractAudioOnly) {
      mode = 'audio_extract';
    } else if (selected.kind == 'audio') {
      mode = 'audio';
    } else if (selected.videoUrl != null &&
        selected.audioUrl != null &&
        selected.audioUrl!.isNotEmpty) {
      mode = 'dual_mux';
    } else {
      mode = 'video';
    }

    return {
      'mode': mode,
      'video_url': selected.videoUrl,
      'audio_url': selected.audioUrl,
      'image_urls': imgs,
      'file_ext': selected.fileExt.isNotEmpty
          ? selected.fileExt
          : (selected.kind == 'audio'
              ? 'm4a'
              : selected.kind == 'image'
                  ? 'jpg'
                  : 'mp4'),
      'headers': headers,
      'auto_export': autoExport,
      'custom_tree_uri': customTreeUri,
      'estimated_size_bytes': selected.estimatedSizeBytes ?? 0,
      'duration': inspected.duration ?? 0,
    };
  }

  QueueJob _buildJobObject({
    required String jobId,
    required InspectResult inspected,
    required FormatOption selected,
    required List<String> tags,
    required String notes,
    required bool autoExport,
    required String? customTreeUri,
    DateTime? createdAt,
  }) {
    final normPlatform = normalizePlatform(
      inspected.platform,
      sourceDomain: inspected.sourceDomain,
    );
    final meta = resolvePlatformMeta(normPlatform, siteName: inspected.siteName);
    final spec = _buildDownloadSpec(
      inspected: inspected,
      selected: selected,
      autoExport: autoExport,
      customTreeUri: customTreeUri,
    );
    final mediaType = selected.kind == 'image'
        ? ((spec['image_urls'] as List).length > 1 ? 'carousel' : 'image')
        : selected.kind == 'audio'
            ? 'audio'
            : 'video';

    return QueueJob(
      jobId: jobId,
      url: inspected.url,
      platform: normPlatform,
      sourceDomain: inspected.sourceDomain,
      siteName: meta.label,
      creator: inspected.creator,
      caption: inspected.caption,
      thumbnailUrl: inspected.thumbnailUrl,
      formatId: selected.id,
      status: QueueStatus.queued,
      percent: 0.0,
      createdAt: createdAt ?? DateTime.now(),
      totalBytes: selected.estimatedSizeBytes ?? 0,
      mediaType: mediaType,
      resolution: selected.resolutionTag ?? inspected.resolution,
      tags: tags,
      notes: notes,
      downloadSpec: spec,
    );
  }

  Future<QueueJob> enqueue({
    required InspectResult inspected,
    required String formatId,
    List<String> tags = const [],
    String notes = '',
    bool downloadSubtitles = false,
  }) async {
    await _bootstrap();
    if (Platform.isAndroid) {
      unawaited(AndroidBridge.instance.requestNotificationPermission());
    }

    final selected =
        MediaExtractorService.instance.selectFormat(inspected, formatId);
    final settings = ref.read(settingsProvider);
    final mediaKind = selected.kind == 'image'
        ? 'image'
        : (selected.kind == 'audio' ? 'audio' : 'video');
    final job = _buildJobObject(
      jobId: _nextId(),
      inspected: inspected,
      selected: selected,
      tags: tags,
      notes: notes,
      autoExport: settings.autoExportToDownloads,
      customTreeUri: settings.folderUriFor(mediaKind),
    );

    _upsertInState(job);
    if (Platform.isAndroid) {
      await AndroidBridge.instance.enqueueDownload(job.toJson());
    } else {
      await ref.read(localVaultRepositoryProvider).saveQueueHistory(state.jobs);
    }
    return job;
  }

  /// Unlimited batch queue: expands any YouTube / YT Music playlist or Mix URLs
  /// (default 20 items, or `0` for all), persists all jobs immediately, inspects
  /// them rapidly (10 concurrent, skipping redundant size HEAD probes), and
  /// hands every job directly to the Android foreground service (up to 20 at once).
  Future<List<QueueJob>> enqueueBatch({
    required List<String> urls,
    required String formatId,
    List<String> tags = const [],
    int playlistLimit = 20,
  }) async {
    await _bootstrap();
    if (Platform.isAndroid) {
      unawaited(AndroidBridge.instance.requestNotificationPermission());
    }

    final vault = ref.read(localVaultRepositoryProvider);
    final cookiesPath =
        await vault.hasCookies() ? await vault.getCookiesPath() : null;

    final expanded = await MediaExtractorService.instance.expandBatchUrls(
      urls,
      playlistLimit: playlistLimit,
      cookiesPath: cookiesPath,
    );
    if (expanded.urls.isEmpty) {
      throw Exception('No downloadable video or playlist links found.');
    }

    final created = <QueueJob>[];
    for (final url in expanded.urls) {
      final site = detectSiteInfo(url);
      final norm = normalizePlatform(site.platform, sourceDomain: site.domain);
      final job = QueueJob(
        jobId: _nextId(),
        url: url,
        platform: norm,
        sourceDomain: site.domain,
        siteName: site.siteName,
        creator: '@${site.domain}',
        caption: url,
        formatId: formatId,
        status: QueueStatus.queued,
        percent: 0.0,
        createdAt: DateTime.now(),
        tags: tags,
      );
      created.add(job);
    }

    state = state.copyWith(jobs: [...created, ...state.jobs], clearError: true);
    unawaited(_processBatchInspections(created, formatId, tags));
    return created;
  }

  Future<void> _processBatchInspections(
    List<QueueJob> jobs,
    String formatId,
    List<String> tags,
  ) async {
    const concurrency = 10;
    var index = 0;

    Future<void> worker() async {
      while (true) {
        if (index >= jobs.length) return;
        final job = jobs[index++];
        final current =
            state.jobs.where((j) => j.jobId == job.jobId).firstOrNull;
        if (current == null ||
            current.status == QueueStatus.failed ||
            current.status == QueueStatus.paused) {
          continue;
        }
        try {
          final vault = ref.read(localVaultRepositoryProvider);
          final cookiesPath =
              await vault.hasCookies() ? await vault.getCookiesPath() : null;
          final inspected = await MediaExtractorService.instance.inspect(
            job.url,
            cookiesPath: cookiesPath,
            probeSizes: false,
          );
          final selected =
              MediaExtractorService.instance.selectFormat(inspected, formatId);
          final settings = ref.read(settingsProvider);
          final mediaKind = selected.kind == 'image'
              ? 'image'
              : (selected.kind == 'audio' ? 'audio' : 'video');
          final resolved = _buildJobObject(
            jobId: job.jobId,
            inspected: inspected,
            selected: selected,
            tags: tags,
            notes: '',
            autoExport: settings.autoExportToDownloads,
            customTreeUri: settings.folderUriFor(mediaKind),
            createdAt: job.createdAt,
          );
          _upsertInState(resolved);
          if (Platform.isAndroid) {
            await AndroidBridge.instance.enqueueDownload(resolved.toJson());
          }
        } catch (e) {
          final failed = job.copyWith(
            status: QueueStatus.failed,
            error: classifyExtractError(e),
          );
          _upsertInState(failed);
        }
      }
    }

    await Future.wait(
      List.generate(concurrency.clamp(1, jobs.length), (_) => worker()),
    );
    if (!Platform.isAndroid) {
      await ref.read(localVaultRepositoryProvider).saveQueueHistory(state.jobs);
    }
  }

  Future<void> pause(String jobId) async {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx < 0) return;
    final paused = state.jobs[idx].copyWith(
      status: QueueStatus.paused,
      clearSpeed: true,
      clearEta: true,
    );
    _upsertInState(paused);
    if (Platform.isAndroid) {
      await AndroidBridge.instance.pauseDownload(jobId);
    } else {
      await ref.read(localVaultRepositoryProvider).saveQueueHistory(state.jobs);
    }
  }

  Future<void> resume(String jobId) async {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx < 0) return;
    final original = state.jobs[idx];
    final needsRefresh = original.downloadSpec == null ||
        (original.error ?? '').contains('403') ||
        (original.error ?? '').contains('410') ||
        (original.error ?? '').toLowerCase().contains('expired');

    _upsertInState(
      original.copyWith(
        status: QueueStatus.queued,
        clearError: true,
        clearSpeed: true,
        clearEta: true,
      ),
    );

    if (Platform.isAndroid) {
      if (!needsRefresh) {
        await AndroidBridge.instance.resumeDownload(jobId);
        return;
      }
      try {
        final refreshed = await _reinspectForJob(original);
        _upsertInState(refreshed);
        await AndroidBridge.instance.resumeDownload(
          jobId,
          refreshedPayload: refreshed.toJson(),
        );
      } catch (e) {
        _upsertInState(
          original.copyWith(
            status: QueueStatus.failed,
            error: classifyExtractError(e),
          ),
        );
      }
    }
  }

  Future<void> retry(String jobId) async {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx < 0) return;
    final original = state.jobs[idx];
    if (original.status.isActive) return;

    _upsertInState(
      original.copyWith(
        status: QueueStatus.queued,
        percent: 0.0,
        downloadedBytes: 0,
        clearSpeed: true,
        clearEta: true,
        clearError: true,
      ),
    );

    if (Platform.isAndroid) {
      try {
        final refreshed = await _reinspectForJob(original);
        _upsertInState(refreshed);
        await AndroidBridge.instance.resumeDownload(
          jobId,
          refreshedPayload: refreshed.toJson(),
        );
      } catch (e) {
        _upsertInState(
          original.copyWith(
            status: QueueStatus.failed,
            error: classifyExtractError(e),
          ),
        );
      }
    }
  }

  Future<QueueJob> _reinspectForJob(QueueJob original) async {
    final vault = ref.read(localVaultRepositoryProvider);
    final cookiesPath =
        await vault.hasCookies() ? await vault.getCookiesPath() : null;
    final inspected = await MediaExtractorService.instance.inspect(
      original.url,
      cookiesPath: cookiesPath,
    );
    final selected = MediaExtractorService.instance
        .selectFormat(inspected, original.formatId);
    final settings = ref.read(settingsProvider);
    final mediaKind = selected.kind == 'image'
        ? 'image'
        : (selected.kind == 'audio' ? 'audio' : 'video');
    return _buildJobObject(
      jobId: original.jobId,
      inspected: inspected,
      selected: selected,
      tags: original.tags,
      notes: original.notes,
      autoExport: settings.autoExportToDownloads,
      customTreeUri: settings.folderUriFor(mediaKind),
      createdAt: original.createdAt,
    );
  }

  Future<void> cancel(String jobId) async {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx >= 0) {
      _upsertInState(
        state.jobs[idx].copyWith(
          status: QueueStatus.failed,
          error: 'Cancelled',
          clearSpeed: true,
          clearEta: true,
        ),
      );
    }
    if (Platform.isAndroid) {
      await AndroidBridge.instance.cancelDownload(jobId);
    } else {
      await ref.read(localVaultRepositoryProvider).saveQueueHistory(state.jobs);
    }
  }

  Future<void> removeJob(String jobId) async {
    state = state.copyWith(
      jobs: state.jobs.where((j) => j.jobId != jobId).toList(),
    );
    if (Platform.isAndroid) {
      await AndroidBridge.instance.removeJob(jobId);
    } else {
      await ref.read(localVaultRepositoryProvider).saveQueueHistory(state.jobs);
    }
  }

  Future<void> clearCompleted() async {
    state = state.copyWith(
      jobs: state.jobs.where((j) => j.status.isInFlight).toList(),
    );
    if (Platform.isAndroid) {
      await AndroidBridge.instance.clearCompleted();
    } else {
      await ref.read(localVaultRepositoryProvider).saveQueueHistory(state.jobs);
    }
  }
}

final queueProvider =
    NotifierProvider<QueueNotifier, QueueState>(QueueNotifier.new);
