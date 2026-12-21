import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/extractors/cookie_helper.dart';
import '../core/extractors/media_extractor_service.dart';
import '../core/platform/android_bridge.dart';
import '../core/utils/formatters.dart';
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
  final Map<String, CancelToken> _cancelTokens = {};
  final Map<String, int> _lastUiUpdateMs = {};
  int _counter = 0;

  @override
  QueueState build() {
    ref.onDispose(() {
      for (final token in _cancelTokens.values) {
        if (!token.isCancelled) token.cancel('Disposed');
      }
      _cancelTokens.clear();
    });
    return const QueueState();
  }

  String _nextId() {
    _counter++;
    return '${DateTime.now().microsecondsSinceEpoch}_$_counter';
  }

  void _updateJob(String jobId, QueueJob Function(QueueJob) transform) {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx < 0) return;
    final list = [...state.jobs];
    list[idx] = transform(list[idx]);
    state = state.copyWith(jobs: list);
  }

  void _emitProgress(
    String jobId, {
    required double percent,
    required int receivedBytes,
    required int totalBytes,
    required DateTime startedAt,
    QueueStatus status = QueueStatus.downloading,
  }) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final prevMs = _lastUiUpdateMs[jobId] ?? 0;
    if (percent < 99.0 && nowMs - prevMs < 120) return;
    _lastUiUpdateMs[jobId] = nowMs;

    final elapsedSec =
        (DateTime.now().difference(startedAt).inMilliseconds / 1000.0)
            .clamp(0.25, 86400.0);
    final bytesPerSec = receivedBytes / elapsedSec;
    final speedStr =
        bytesPerSec > 0 ? '${formatBytes(bytesPerSec.round())}/s' : null;
    String? etaStr;
    if (totalBytes > receivedBytes && bytesPerSec > 1024) {
      final remSec = ((totalBytes - receivedBytes) / bytesPerSec).round();
      if (remSec > 0 && remSec < 36000) {
        etaStr =
            '${remSec ~/ 60}:${(remSec % 60).toString().padLeft(2, '0')}';
      }
    }

    _updateJob(
      jobId,
      (j) => j.copyWith(
        status: status,
        percent: percent.clamp(0.0, 99.5),
        speed: speedStr,
        eta: etaStr,
      ),
    );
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
        preInspected: inspected,
        tags: tags,
        notes: notes,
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
      unawaited(_runJob(job: job, tags: tags, notes: ''));
    }
    return created;
  }

  Future<void> _runJob({
    required QueueJob job,
    InspectResult? preInspected,
    required List<String> tags,
    required String notes,
  }) async {
    final vault = ref.read(localVaultRepositoryProvider);
    final mediaId = 'mv_${job.jobId}';
    final outDir = await vault.createMediaDir(mediaId);
    final cancelToken = CancelToken();
    _cancelTokens[job.jobId] = cancelToken;
    final startedAt = DateTime.now();

    _updateJob(job.jobId, (j) => j.copyWith(status: QueueStatus.downloading));

    try {
      final cookiesPath =
          await vault.hasCookies() ? await vault.getCookiesPath() : null;

      // Batch jobs inspect right before downloading so metadata is live.
      final inspected = preInspected ??
          await MediaExtractorService.instance.inspect(
            job.url,
            cookiesPath: cookiesPath,
          );

      if (preInspected == null) {
        _updateJob(
          job.jobId,
          (j) => j.copyWith(
            creator: inspected.creator,
            caption: inspected.caption,
            thumbnailUrl: inspected.thumbnailUrl,
          ),
        );
      }

      final selected = MediaExtractorService.instance
          .selectFormat(inspected, job.formatId);
      final safeStem = _buildSafeStem(inspected.caption, job.jobId);
      final headers = selected.headers.isNotEmpty
          ? selected.headers
          : inspected.downloadHeaders;
      final dio = MediaExtractorService.instance.dio;

      List<String> producedPaths = [];
      String mediaType = 'video';

      // Case A: Images / Carousels / YouTube Community Posts
      if (selected.kind == 'image' && inspected.imageUrls.isNotEmpty) {
        final urls = inspected.imageUrls;
        final totalCount = urls.length;
        int totalReceived = 0;

        for (var i = 0; i < totalCount; i++) {
          if (cancelToken.isCancelled) {
            throw DioException(
              requestOptions: RequestOptions(path: urls[i]),
              type: DioExceptionType.cancel,
            );
          }
          final imgUrl = urls[i];
          final ext = _guessImageExt(imgUrl, selected.fileExt);
          final suffix = totalCount > 1 ? '_${i + 1}' : '';
          final destPath = '$outDir/$safeStem$suffix.$ext';

          await _downloadSingleFile(
            dio: dio,
            url: imgUrl,
            destPath: destPath,
            headers: headers,
            cancelToken: cancelToken,
            onProgress: (received, total) {
              final ratio = total > 0 ? received / total : 0.0;
              final overallPct = ((i + ratio) / totalCount) * 100.0;
              _emitProgress(
                job.jobId,
                percent: overallPct,
                receivedBytes: totalReceived + received,
                totalBytes: 0,
                startedAt: startedAt,
              );
            },
          );
          final f = File(destPath);
          if (await f.exists()) totalReceived += await f.length();
          producedPaths.add(destPath);
        }
        mediaType = producedPaths.length > 1 ? 'carousel' : 'image';
      }
      // Case B: Audio-Only (direct M4A or MP3 stream)
      else if (selected.kind == 'audio') {
        final audioUrl = selected.audioUrl ?? selected.videoUrl;
        if (audioUrl == null || audioUrl.isEmpty) {
          throw Exception('No downloadable audio stream URL found.');
        }
        final ext = selected.fileExt.isNotEmpty ? selected.fileExt : 'm4a';
        final destPath = '$outDir/$safeStem.$ext';
        await _downloadSingleFile(
          dio: dio,
          url: audioUrl,
          destPath: destPath,
          headers: headers,
          cancelToken: cancelToken,
          onProgress: (received, total) {
            final pct = total > 0 ? (received / total) * 100.0 : 50.0;
            _emitProgress(
              job.jobId,
              percent: pct,
              receivedBytes: received,
              totalBytes: total,
              startedAt: startedAt,
            );
          },
        );
        producedPaths = [destPath];
        mediaType = 'audio';
      }
      // Case C: Dual-Stream HD Video + Audio (parallel download + hardware MediaMuxer)
      else if (selected.videoUrl != null &&
          selected.audioUrl != null &&
          selected.audioUrl!.isNotEmpty) {
        final tmpVideo = '$outDir/_video.tmp.mp4';
        final tmpAudio = '$outDir/_audio.tmp.m4a';
        final finalMp4 = '$outDir/$safeStem.mp4';

        int vRec = 0, vTot = 0, aRec = 0, aTot = 0;
        void reportCombined() {
          final tot = vTot + aTot;
          final rec = vRec + aRec;
          final pct = tot > 0 ? (rec / tot) * 95.0 : 40.0;
          _emitProgress(
            job.jobId,
            percent: pct,
            receivedBytes: rec,
            totalBytes: tot,
            startedAt: startedAt,
          );
        }

        await Future.wait([
          _downloadSingleFile(
            dio: dio,
            url: selected.videoUrl!,
            destPath: tmpVideo,
            headers: headers,
            cancelToken: cancelToken,
            onProgress: (r, t) {
              vRec = r;
              vTot = t;
              reportCombined();
            },
          ),
          _downloadSingleFile(
            dio: dio,
            url: selected.audioUrl!,
            destPath: tmpAudio,
            headers: headers,
            cancelToken: cancelToken,
            onProgress: (r, t) {
              aRec = r;
              aTot = t;
              reportCombined();
            },
          ),
        ]);

        _updateJob(
          job.jobId,
          (j) => j.copyWith(
            status: QueueStatus.processing,
            percent: 96.5,
            clearEta: true,
          ),
        );

        await AndroidBridge.instance.muxVideoAudio(
          videoPath: tmpVideo,
          audioPath: tmpAudio,
          outputPath: finalMp4,
        );

        // Clean temporary split streams
        for (final p in [tmpVideo, tmpAudio]) {
          final f = File(p);
          if (await f.exists()) await f.delete();
        }
        producedPaths = [finalMp4];
        mediaType = 'video';
      }
      // Case D: Single-Stream Video (Instagram, X, Facebook, TikTok, direct MP4)
      else if (selected.videoUrl != null && selected.videoUrl!.isNotEmpty) {
        final ext = selected.fileExt.isNotEmpty ? selected.fileExt : 'mp4';
        final destPath = '$outDir/$safeStem.$ext';
        await _downloadSingleFile(
          dio: dio,
          url: selected.videoUrl!,
          destPath: destPath,
          headers: headers,
          cancelToken: cancelToken,
          onProgress: (received, total) {
            final pct = total > 0 ? (received / total) * 100.0 : 50.0;
            _emitProgress(
              job.jobId,
              percent: pct,
              receivedBytes: received,
              totalBytes: total,
              startedAt: startedAt,
            );
          },
        );
        producedPaths = [destPath];
        mediaType = 'video';
      } else {
        throw Exception('No downloadable media URL available for this format.');
      }

      _updateJob(
        job.jobId,
        (j) => j.copyWith(
          status: QueueStatus.processing,
          percent: 99.0,
          clearEta: true,
        ),
      );

      int totalSize = 0;
      for (final p in producedPaths) {
        final f = File(p);
        if (await f.exists()) totalSize += await f.length();
      }
      if (totalSize <= 0) {
        throw Exception('Downloaded file was empty. Please try again.');
      }

      final thumbPath = await vault.cacheThumbnail(
        mediaId,
        thumbnailUrl: inspected.thumbnailUrl,
        localFiles: producedPaths,
        mediaType: mediaType,
      );

      List<String> exported = const [];
      final settings = ref.read(settingsProvider);
      if (settings.autoExportToDownloads) {
        try {
          exported = await vault.exportFilesToDownloads(
            producedPaths,
            mediaType: mediaType,
            customTreeUri: settings.folderUriFor(mediaType),
          );
        } catch (_) {
          // Keep item safely inside the in-app Vault even if SAF export fails.
        }
      }

      final item = MediaItem(
        id: mediaId,
        platform: inspected.platform,
        sourceDomain: inspected.sourceDomain,
        siteName: inspected.siteName,
        originalUrl: inspected.url,
        creator: inspected.creator,
        caption: inspected.caption,
        mediaType: mediaType,
        filePaths: producedPaths,
        thumbnailPath: thumbPath,
        fileSize: totalSize,
        resolution: selected.resolutionTag ?? inspected.resolution,
        duration: inspected.duration,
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
      final cancelled = e is DioException && e.type == DioExceptionType.cancel;
      _updateJob(
        job.jobId,
        (j) => j.copyWith(
          status: QueueStatus.failed,
          error: cancelled ? 'Cancelled' : classifyExtractError(e),
          clearEta: true,
        ),
      );
    } finally {
      _cancelTokens.remove(job.jobId);
      _lastUiUpdateMs.remove(job.jobId);
    }
  }

  Future<void> _downloadSingleFile({
    required Dio dio,
    required String url,
    required String destPath,
    required Map<String, String> headers,
    required CancelToken cancelToken,
    required void Function(int received, int total) onProgress,
  }) async {
    final isGoogleVideo = url.contains('googlevideo.com/');
    if (isGoogleVideo) {
      final totalLen = await _resolveContentLength(
        dio: dio,
        url: url,
        headers: headers,
        cancelToken: cancelToken,
      );
      if (totalLen != null && totalLen > 0) {
        await _downloadChunkedGoogleVideo(
          dio: dio,
          url: url,
          destPath: destPath,
          totalLen: totalLen,
          headers: headers,
          cancelToken: cancelToken,
          onProgress: onProgress,
        );
        return;
      }
    }

    // Standard download with automatic retry on transient connection drop
    const maxAttempts = 3;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final resp = await dio.download(
          url,
          destPath,
          cancelToken: cancelToken,
          deleteOnError: true,
          options: Options(
            headers: headers,
            followRedirects: true,
            receiveTimeout: const Duration(minutes: 5),
            validateStatus: (status) =>
                status != null && status >= 200 && status < 400,
          ),
          onReceiveProgress: onProgress,
        );
        final code = resp.statusCode ?? 0;
        if (code >= 400) {
          throw Exception('Download server returned HTTP $code.');
        }
        return;
      } on DioException catch (e) {
        if (e.type == DioExceptionType.cancel || !_isRetryableDownloadError(e)) {
          rethrow;
        }
        if (attempt >= maxAttempts) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 600 * attempt));
      }
    }
  }

  Future<int?> _resolveContentLength({
    required Dio dio,
    required String url,
    required Map<String, String> headers,
    required CancelToken cancelToken,
  }) async {
    final clenParam = Uri.tryParse(url)?.queryParameters['clen'];
    final parsed = int.tryParse(clenParam ?? '');
    if (parsed != null && parsed > 0) return parsed;

    try {
      final resp = await dio.get<ResponseBody>(
        '$url&range=0-0',
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 10),
          headers: headers,
        ),
      );
      await resp.data?.stream.take(1).drain<void>();
      final cr = resp.headers.value('content-range');
      if (cr != null) {
        final m = RegExp(r'/(\d+)$').firstMatch(cr.trim());
        final total = int.tryParse(m?.group(1) ?? '');
        if (total != null && total > 0) return total;
      }
      final cl = int.tryParse(resp.headers.value('content-length') ?? '');
      if (cl != null && cl > 1) return cl;
    } catch (_) {}
    return null;
  }

  /// Downloads YouTube `googlevideo.com` streams in 2 MB chunks with per-chunk
  /// retry so long videos never fail with `Connection closed while receiving data`.
  Future<void> _downloadChunkedGoogleVideo({
    required Dio dio,
    required String url,
    required String destPath,
    required int totalLen,
    required Map<String, String> headers,
    required CancelToken cancelToken,
    required void Function(int received, int total) onProgress,
  }) async {
    const chunkSize = 2 * 1024 * 1024; // 2 MB
    const maxChunkAttempts = 4;
    final file = File(destPath);
    if (await file.exists()) await file.delete();
    final raf = await file.open(mode: FileMode.write);

    try {
      var offset = 0;
      while (offset < totalLen) {
        if (cancelToken.isCancelled) {
          throw DioException(
            requestOptions: RequestOptions(path: url),
            type: DioExceptionType.cancel,
          );
        }

        final end = math.min(offset + chunkSize - 1, totalLen - 1);
        final chunkUrl = '$url&range=$offset-$end';
        var chunkDone = false;

        for (var attempt = 1; attempt <= maxChunkAttempts; attempt++) {
          final chunkStart = offset;
          var writtenInChunk = 0;
          try {
            raf.setPositionSync(chunkStart);
            final resp = await dio.get<ResponseBody>(
              chunkUrl,
              cancelToken: cancelToken,
              options: Options(
                responseType: ResponseType.stream,
                followRedirects: true,
                receiveTimeout: const Duration(seconds: 45),
                headers: headers,
                validateStatus: (status) =>
                    status != null && status >= 200 && status < 400,
              ),
            );
            final body = resp.data;
            if (body == null) {
              throw Exception('Empty response stream for video chunk.');
            }
            final code = resp.statusCode ?? 0;
            if (code >= 400) {
              throw Exception('Download server returned HTTP $code.');
            }

            await for (final bytes in body.stream) {
              if (cancelToken.isCancelled) {
                throw DioException(
                  requestOptions: RequestOptions(path: chunkUrl),
                  type: DioExceptionType.cancel,
                );
              }
              raf.writeFromSync(bytes);
              writtenInChunk += bytes.length;
              onProgress(chunkStart + writtenInChunk, totalLen);
            }

            if (writtenInChunk == 0) {
              throw Exception('Server closed chunk stream before sending data.');
            }
            offset = chunkStart + writtenInChunk;
            chunkDone = true;
            break;
          } catch (e) {
            if (e is DioException && e.type == DioExceptionType.cancel) rethrow;
            final retryable = e is DioException
                ? _isRetryableDownloadError(e)
                : !e.toString().contains('HTTP 403') &&
                    !e.toString().contains('HTTP 404');
            if (!retryable || attempt >= maxChunkAttempts) rethrow;
            // Reset file cursor back to the start of this chunk before retrying
            raf.setPositionSync(chunkStart);
            await Future<void>.delayed(
              Duration(milliseconds: 500 * (1 << (attempt - 1))),
            );
          }
        }

        if (!chunkDone) {
          throw Exception('Failed to download video chunk after retries.');
        }
      }
      await raf.flush();
    } catch (_) {
      try {
        await raf.close();
      } catch (_) {}
      if (await file.exists()) {
        try {
          await file.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      try {
        await raf.close();
      } catch (_) {}
    }
  }

  bool _isRetryableDownloadError(DioException e) {
    final code = e.response?.statusCode;
    if (code == 403 || code == 404 || code == 401 || code == 410) {
      return false;
    }
    return e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.unknown;
  }

  String _buildSafeStem(String caption, String jobId) {
    final rawStem = caption
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
    final baseStem = (rawStem.isEmpty || rawStem.startsWith('http'))
        ? 'mediavault'
        : rawStem.substring(0, rawStem.length.clamp(0, 42));
    final shortId =
        jobId.length > 8 ? jobId.substring(jobId.length - 8) : jobId;
    return '${baseStem}_$shortId';
  }

  String _guessImageExt(String url, String fallback) {
    final lower = url.toLowerCase();
    if (lower.contains('.png')) return 'png';
    if (lower.contains('.webp')) return 'webp';
    if (lower.contains('.jpeg') || lower.contains('.jpg')) return 'jpg';
    return fallback.isNotEmpty ? fallback : 'jpg';
  }

  Future<void> retry(String jobId) async {
    final idx = state.jobs.indexWhere((j) => j.jobId == jobId);
    if (idx < 0) return;
    final original = state.jobs[idx];
    if (original.status.isActive) return;

    final reset = original.copyWith(
      status: QueueStatus.queued,
      percent: 0.0,
      clearSpeed: true,
      clearEta: true,
      clearError: true,
    );
    _updateJob(jobId, (_) => reset);
    // Re-inspect fresh stream URLs on retry so expired links never fail again.
    unawaited(_runJob(job: reset, tags: const [], notes: ''));
  }

  Future<void> cancel(String jobId) async {
    final token = _cancelTokens.remove(jobId);
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled');
    }
    _updateJob(
      jobId,
      (j) => j.copyWith(
        status: QueueStatus.failed,
        error: 'Cancelled',
        clearSpeed: true,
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
