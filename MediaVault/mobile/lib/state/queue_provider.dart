import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/platform/android_bridge.dart';
import '../core/utils/ytdlp_parser.dart';
import '../data/models/inspect_result.dart';
import '../data/models/media_item.dart';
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
  StreamSubscription<EngineProgress>? _progressSub;
  int _counter = 0;

  @override
  QueueState build() {
    AndroidBridge.instance.init();
    _progressSub = AndroidBridge.instance.engineProgressStream.listen(_onProgress);
    ref.onDispose(() => _progressSub?.cancel());
    return const QueueState();
  }

  String _nextId() {
    _counter++;
    return '${DateTime.now().microsecondsSinceEpoch}_$_counter';
  }

  void _onProgress(EngineProgress p) {
    final idx = state.jobs.indexWhere((j) => j.jobId == p.jobId);
    if (idx < 0) return;
    final current = state.jobs[idx];
    if (!current.status.isActive) return;

    final etaStr = p.etaSeconds > 0
        ? '${p.etaSeconds ~/ 60}:${(p.etaSeconds % 60).toString().padLeft(2, '0')}'
        : null;
    final nextStatus = p.percent >= 99.0
        ? QueueStatus.processing
        : QueueStatus.downloading;

    final updated = current.copyWith(
      status: nextStatus,
      percent: p.percent.clamp(0.0, 99.5),
      eta: etaStr,
    );
    final list = [...state.jobs];
    list[idx] = updated;
    state = state.copyWith(jobs: list);
  }

  void _updateJob(String jobId, QueueJob Function(QueueJob) transform) {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx < 0) return;
    final list = [...state.jobs];
    list[idx] = transform(list[idx]);
    state = state.copyWith(jobs: list);
  }

  Future<QueueJob> enqueue({
    required InspectResult inspected,
    required String formatId,
    List<String> tags = const [],
    String notes = '',
    bool downloadSubtitles = false,
  }) async {
    final jobId = _nextId();
    final job = QueueJob(
      jobId: jobId,
      url: inspected.url,
      platform: inspected.platform,
      sourceDomain: inspected.sourceDomain,
      siteName: inspected.siteName,
      creator: inspected.creator,
      caption: inspected.caption,
      thumbnailUrl: inspected.thumbnailUrl,
      formatId: formatId,
      status: QueueStatus.queued,
      percent: 0.0,
      createdAt: DateTime.now(),
    );

    state = state.copyWith(jobs: [job, ...state.jobs], clearError: true);
    unawaited(
      _runJob(
        job: job,
        tags: tags,
        notes: notes,
        downloadSubtitles: downloadSubtitles,
        resolution: inspected.resolution,
        duration: inspected.duration,
      ),
    );
    return job;
  }

  Future<List<QueueJob>> enqueueBatch({
    required List<String> urls,
    required String formatId,
    List<String> tags = const [],
  }) async {
    final created = <QueueJob>[];
    for (final url in urls) {
      final site = detectSiteInfo(url);
      final job = QueueJob(
        jobId: _nextId(),
        url: url,
        platform: site.platform,
        sourceDomain: site.domain,
        siteName: site.siteName,
        creator: '@${site.domain}',
        caption: url,
        formatId: formatId,
        status: QueueStatus.queued,
        percent: 0.0,
        createdAt: DateTime.now(),
      );
      created.add(job);
    }

    state = state.copyWith(jobs: [...created, ...state.jobs], clearError: true);
    for (final job in created) {
      unawaited(
        _runJob(job: job, tags: tags, notes: '', downloadSubtitles: false),
      );
    }
    return created;
  }

  Future<void> _runJob({
    required QueueJob job,
    required List<String> tags,
    required String notes,
    required bool downloadSubtitles,
    String? resolution,
    int? duration,
  }) async {
    final vault = ref.read(localVaultRepositoryProvider);
    final mediaId = 'mv_${job.jobId}';
    final outDir = await vault.createMediaDir(mediaId);

    _updateJob(job.jobId, (j) => j.copyWith(status: QueueStatus.downloading));

    try {
      final rawStem = job.caption
          .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
          .replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
      final baseStem = (rawStem.isEmpty || rawStem.startsWith('http'))
          ? 'mediavault'
          : rawStem.substring(0, rawStem.length.clamp(0, 42));
      final shortId =
          job.jobId.length > 8 ? job.jobId.substring(job.jobId.length - 8) : job.jobId;
      final safeStem = '${baseStem}_$shortId';

      final cookiesPath =
          await vault.hasCookies() ? await vault.getCookiesPath() : null;

      final producedPaths = await AndroidBridge.instance.downloadMedia(
        jobId: job.jobId,
        url: job.url,
        outputDir: outDir,
        safeStem: safeStem,
        formatSelector: formatSelectors[job.formatId] ?? 'bv*+ba/b',
        audioBitrate: audioBitrates[job.formatId],
        downloadSubtitles: downloadSubtitles,
        cookiesPath: cookiesPath,
      );

      _updateJob(
        job.jobId,
        (j) => j.copyWith(status: QueueStatus.processing, percent: 99.5, clearEta: true),
      );

      final mediaOnly = producedPaths.where((p) {
        final lower = p.toLowerCase();
        return !lower.endsWith('.srt') && !lower.endsWith('.vtt');
      }).toList();
      final primary = mediaOnly.isNotEmpty ? mediaOnly : producedPaths;

      String mediaType;
      if (audioBitrates.containsKey(job.formatId)) {
        mediaType = 'audio';
      } else if (primary.length > 1 &&
          primary.every((p) => RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false).hasMatch(p))) {
        mediaType = 'carousel';
      } else if (primary.every((p) => RegExp(r'\.(jpg|jpeg|png|webp)$', caseSensitive: false).hasMatch(p))) {
        mediaType = 'image';
      } else {
        mediaType = 'video';
      }

      int totalSize = 0;
      for (final p in producedPaths) {
        final f = File(p);
        if (await f.exists()) totalSize += await f.length();
      }

      final thumbPath = await vault.cacheThumbnail(
        mediaId,
        thumbnailUrl: job.thumbnailUrl,
        localFiles: primary,
        mediaType: mediaType,
      );

      List<String> exported = const [];
      final settings = ref.read(settingsProvider);
      if (settings.autoExportToDownloads) {
        try {
          exported = await vault.exportFilesToDownloads(
            primary,
            mediaType: mediaType,
            customTreeUri: settings.folderUriFor(mediaType),
          );
        } catch (_) {
          // Keep item in Vault even if public folder export fails.
        }
      }

      final item = MediaItem(
        id: mediaId,
        platform: job.platform,
        sourceDomain: job.sourceDomain,
        siteName: job.siteName,
        originalUrl: job.url,
        creator: job.creator,
        caption: job.caption,
        mediaType: mediaType,
        filePaths: producedPaths,
        thumbnailPath: thumbPath,
        fileSize: totalSize,
        resolution: resolution,
        duration: duration,
        tags: tags,
        notes: notes,
        createdAt: DateTime.now(),
      );

      await vault.saveItem(item);
      await ref.read(libraryProvider.notifier).refresh();

      _updateJob(
        job.jobId,
        (j) => j.copyWith(
          status: QueueStatus.completed,
          percent: 100.0,
          mediaId: mediaId,
          exportedPaths: exported,
          clearEta: true,
        ),
      );
    } catch (e) {
      final dir = Directory(outDir);
      if (await dir.exists()) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
      _updateJob(
        job.jobId,
        (j) => j.copyWith(
          status: QueueStatus.failed,
          error: classifyYtdlpError(e.toString()),
          clearEta: true,
        ),
      );
    }
  }

  Future<void> cancel(String jobId) async {
    await AndroidBridge.instance.cancelDownload(jobId);
    _updateJob(
      jobId,
      (j) => j.copyWith(
        status: QueueStatus.failed,
        error: 'Cancelled',
        clearEta: true,
      ),
    );
  }

  void clearCompleted() {
    state = state.copyWith(
      jobs: state.jobs.where((j) => j.status.isActive).toList(),
    );
  }
}

final queueProvider =
    NotifierProvider<QueueNotifier, QueueState>(QueueNotifier.new);
