import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/network/api_client.dart';
import '../../core/platform/android_bridge.dart';
import '../../core/utils/formatters.dart';
import '../models/inspect_result.dart';
import '../models/media_item.dart';
import '../models/queue_job.dart';
import '../models/settings_status.dart';

class MediaVaultRepository {
  MediaVaultRepository(this._client);

  final ApiClient _client;

  String get baseUrl => _client.baseUrl;

  String? storageUrl(String? relativePath) {
    if (relativePath == null || relativePath.trim().isEmpty) return null;
    final cleaned = relativePath.replaceFirst(RegExp(r'^/+'), '');
    return _client.resolveUrl('/api/storage/$cleaned');
  }

  String mediaDownloadUrl(String mediaId, {int? index}) {
    final suffix = index != null ? '?index=$index' : '';
    return _client.resolveUrl('/api/media/$mediaId/download$suffix');
  }

  Future<bool> checkHealth() async {
    final data = await _client.get<Map<String, dynamic>>(
      '/api/health',
      timeout: const Duration(seconds: 6),
    );
    return data['status'] == 'ok';
  }

  Future<SettingsStatus> getSettingsStatus() async {
    final data =
        await _client.get<Map<String, dynamic>>('/api/settings/status');
    return SettingsStatus.fromJson(data);
  }

  Future<bool> saveCookies(String content) async {
    final data = await _client.post<Map<String, dynamic>>(
      '/api/settings/cookies',
      data: {'content': content},
    );
    return data['cookies_configured'] as bool? ?? false;
  }

  Future<InspectResult> inspectUrl(
    String url, {
    bool forceMode = false,
    String? referer,
  }) async {
    final data = await _client.post<Map<String, dynamic>>(
      '/api/inspect',
      data: {
        'url': url,
        'force_mode': forceMode,
        if (referer != null && referer.trim().isNotEmpty)
          'referer': referer.trim(),
      },
      timeout: const Duration(seconds: 60),
    );
    return InspectResult.fromJson(data);
  }

  Future<QueueJob> startDownload({
    required InspectResult inspected,
    required String formatId,
    List<String> tags = const [],
    String notes = '',
    bool downloadSubtitles = false,
    bool forceMode = false,
  }) async {
    final data = await _client.post<Map<String, dynamic>>(
      '/api/download',
      data: {
        'url': inspected.resolvedStreamUrl ?? inspected.url,
        'format_id': formatId,
        'tags': tags,
        'notes': notes,
        'creator': inspected.creator,
        'caption': inspected.caption,
        'thumbnail_url': inspected.thumbnailUrl,
        'platform': inspected.platform,
        'source_domain': inspected.sourceDomain,
        'site_name': inspected.siteName,
        'media_type': inspected.mediaType,
        'download_subtitles': downloadSubtitles,
        'force_mode': forceMode,
        if (inspected.referer != null) 'referer': inspected.referer,
      },
    );
    return QueueJob.fromJson(data);
  }

  Future<List<QueueJob>> startBatchDownload({
    required List<String> urls,
    required String formatId,
    List<String> tags = const [],
    bool downloadSubtitles = false,
  }) async {
    final data = await _client.post<List<dynamic>>(
      '/api/download/batch',
      data: {
        'urls': urls,
        'format_id': formatId,
        'tags': tags,
        'download_subtitles': downloadSubtitles,
      },
    );
    return data
        .whereType<Map<String, dynamic>>()
        .map(QueueJob.fromJson)
        .toList();
  }

  Future<List<QueueJob>> getQueue() async {
    final data = await _client.get<List<dynamic>>('/api/queue');
    return data
        .whereType<Map<String, dynamic>>()
        .map(QueueJob.fromJson)
        .toList();
  }

  Future<int> clearCompletedQueue() async {
    final data =
        await _client.delete<Map<String, dynamic>>('/api/queue/completed');
    return (data['removed'] as num?)?.toInt() ?? 0;
  }

  Future<LibraryStats> getStats() async {
    final data = await _client.get<Map<String, dynamic>>('/api/media/stats');
    return LibraryStats.fromJson(data);
  }

  Future<List<MediaItem>> getMedia({
    String? query,
    String? platform,
    String? mediaType,
  }) async {
    final qp = <String, dynamic>{};
    if (query != null && query.trim().isNotEmpty) qp['q'] = query.trim();
    if (platform != null && platform != 'all') qp['platform'] = platform;
    if (mediaType != null && mediaType != 'all') qp['media_type'] = mediaType;

    final data = await _client.get<List<dynamic>>(
      '/api/media',
      queryParameters: qp.isEmpty ? null : qp,
    );
    return data
        .whereType<Map<String, dynamic>>()
        .map(MediaItem.fromJson)
        .toList();
  }

  Future<MediaItem> updateMedia(
    String mediaId, {
    List<String>? tags,
    String? notes,
  }) async {
    final data = await _client.patch<Map<String, dynamic>>(
      '/api/media/$mediaId',
      data: {
        if (tags != null) 'tags': tags,
        if (notes != null) 'notes': notes,
      },
    );
    return MediaItem.fromJson(data);
  }

  Future<void> deleteMedia(String mediaId) async {
    await _client.delete<dynamic>('/api/media/$mediaId');
  }

  /// Downloads a saved item (or single carousel file) from the backend into
  /// the phone's `Downloads/MediaVault/` folder via Android MediaStore.
  Future<String> downloadToPhone(
    String mediaId, {
    int? index,
    required String suggestedFileName,
    void Function(double progress)? onProgress,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final safeName =
        suggestedFileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final tempPath = '${tempDir.path}/$safeName';

    await _client.downloadFile(
      '/api/media/$mediaId/download',
      tempPath,
      queryParameters: index != null ? {'index': index} : null,
      onReceiveProgress: (received, total) {
        if (total > 0 && onProgress != null) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      },
    );

    final mime = mimeTypeFromPath(safeName);
    final savedLocation = await AndroidBridge.instance.saveToDownloads(
      sourcePath: tempPath,
      fileName: safeName,
      mimeType: mime,
    );

    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }
    return savedLocation;
  }
}
