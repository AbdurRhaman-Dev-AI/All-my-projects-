import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/platform/android_bridge.dart';
import '../../core/utils/formatters.dart';
import '../models/media_item.dart';
import '../models/queue_job.dart';

/// On-device JSON + file-system Vault repository with atomic writes, platform
/// normalization (so Instagram/Pinterest filters always match), and an
/// in-memory cache for instant tab switching.
class LocalVaultRepository {
  Directory? _rootDir;
  List<MediaItem>? _cache;
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  Future<Directory> _ensureRoot() async {
    if (_rootDir != null) return _rootDir!;
    final docs = await getApplicationDocumentsDirectory();
    final root = Directory('${docs.path}/mediavault');
    if (!await root.exists()) await root.create(recursive: true);
    await Directory('${root.path}/media').create(recursive: true);
    await Directory('${root.path}/thumbnails').create(recursive: true);
    _rootDir = root;
    return root;
  }

  Future<String> getRootPath() async {
    final root = await _ensureRoot();
    return root.path;
  }

  Future<File> _indexFile() async {
    final root = await _ensureRoot();
    return File('${root.path}/library.json');
  }

  Future<File> _queueHistoryFile() async {
    final root = await _ensureRoot();
    return File('${root.path}/queue_history.json');
  }

  Future<void> _writeAtomic(File target, String content) async {
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    try {
      await tmp.rename(target.path);
    } catch (_) {
      await tmp.copy(target.path);
      try {
        await tmp.delete();
      } catch (_) {}
    }
  }

  Future<String> createMediaDir(String mediaId) async {
    final root = await _ensureRoot();
    final dir = Directory('${root.path}/media/$mediaId');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  Future<String> getCookiesPath() async {
    final root = await _ensureRoot();
    return '${root.path}/cookies.txt';
  }

  Future<bool> hasCookies() async {
    final path = await getCookiesPath();
    final f = File(path);
    return await f.exists() && (await f.length()) > 0;
  }

  Future<bool> saveCookies(String content) async {
    final path = await getCookiesPath();
    final f = File(path);
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      if (await f.exists()) await f.delete();
      return false;
    }
    await f.writeAsString('$trimmed\n', flush: true);
    return true;
  }

  Future<List<MediaItem>> loadAll({bool forceReload = false}) async {
    if (!forceReload && _cache != null) {
      return List<MediaItem>.unmodifiable(_cache!);
    }
    final file = await _indexFile();
    if (!await file.exists()) {
      _cache = [];
      return const [];
    }
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        _cache = [];
        return const [];
      }
      final decoded = jsonDecode(raw) as List<dynamic>;
      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map(MediaItem.fromJson)
          .map(_normalizeMediaItem)
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _cache = items;
      return List<MediaItem>.unmodifiable(items);
    } catch (_) {
      _cache = [];
      return const [];
    }
  }

  MediaItem _normalizeMediaItem(MediaItem item) {
    final norm = normalizePlatform(
      item.platform,
      sourceDomain: item.sourceDomain,
    );
    if (norm == item.platform) return item;
    final meta = resolvePlatformMeta(norm, siteName: item.siteName);
    return MediaItem(
      id: item.id,
      platform: norm,
      sourceDomain: item.sourceDomain,
      siteName: meta.label,
      originalUrl: item.originalUrl,
      creator: item.creator,
      caption: item.caption,
      mediaType: item.mediaType,
      filePaths: item.filePaths,
      thumbnailPath: item.thumbnailPath,
      fileSize: item.fileSize,
      resolution: item.resolution,
      duration: item.duration,
      tags: item.tags,
      notes: item.notes,
      createdAt: item.createdAt,
    );
  }

  Future<void> _saveAll(List<MediaItem> items) async {
    _cache = List<MediaItem>.from(items);
    final file = await _indexFile();
    final payload = jsonEncode(items.map((e) => e.toJson()).toList());
    await _writeAtomic(file, payload);
  }

  Future<List<QueueJob>> loadQueueHistory() async {
    final file = await _queueHistoryFile();
    if (!await file.exists()) return const [];
    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(QueueJob.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveQueueHistory(List<QueueJob> jobs) async {
    final file = await _queueHistoryFile();
    final payload = jsonEncode(jobs.map((j) => j.toJson()).toList());
    await _writeAtomic(file, payload);
  }

  Future<MediaItem?> findByUrl(String url) async {
    final needle = url.trim();
    final items = await loadAll();
    for (final item in items) {
      if (item.originalUrl.trim() == needle) return item;
    }
    return null;
  }

  List<MediaItem> filterItems(
    List<MediaItem> source, {
    String? platform,
    String? mediaType,
  }) {
    var items = source;
    if (platform != null && platform != 'all') {
      final target = normalizePlatform(platform);
      items = items
          .where(
            (i) =>
                normalizePlatform(i.platform, sourceDomain: i.sourceDomain) ==
                target,
          )
          .toList();
    }
    if (mediaType != null && mediaType != 'all') {
      final mt = mediaType.trim().toLowerCase();
      if (mt == 'image') {
        items = items
            .where((i) => i.mediaType == 'image' || i.mediaType == 'carousel')
            .toList();
      } else {
        items = items.where((i) => i.mediaType.toLowerCase() == mt).toList();
      }
    }
    return items;
  }

  LibraryStats computeStats(List<MediaItem> items) {
    int totalSize = 0;
    final counts = <String, PlatformFilterInfo>{};

    for (final item in items) {
      totalSize += item.fileSize;
      final norm = normalizePlatform(
        item.platform,
        sourceDomain: item.sourceDomain,
      );
      final meta = resolvePlatformMeta(norm, siteName: item.siteName);
      final existing = counts[norm];
      if (existing == null) {
        counts[norm] = PlatformFilterInfo(
          platform: norm,
          sourceDomain: item.sourceDomain,
          siteName: meta.label,
          count: 1,
        );
      } else {
        counts[norm] = PlatformFilterInfo(
          platform: existing.platform,
          sourceDomain: existing.sourceDomain,
          siteName: existing.siteName,
          count: existing.count + 1,
        );
      }
    }

    final ordered = counts.values.toList()
      ..sort((a, b) => b.count.compareTo(a.count));

    return LibraryStats(
      totalItems: items.length,
      totalSizeBytes: totalSize,
      platforms: ordered,
    );
  }

  Future<void> saveItem(MediaItem item) async {
    final normalized = _normalizeMediaItem(item);
    final items = List<MediaItem>.from(await loadAll());
    items.removeWhere((x) => x.id == normalized.id);
    items.insert(0, normalized);
    await _saveAll(items);
  }

  Future<MediaItem> updateItem(
    String mediaId, {
    required List<String> tags,
    required String notes,
  }) async {
    final items = List<MediaItem>.from(await loadAll());
    final idx = items.indexWhere((x) => x.id == mediaId);
    if (idx < 0) throw StateError('Item not found.');
    final updated = items[idx].copyWith(
      tags: tags.map((t) => t.trim()).where((t) => t.isNotEmpty).toList(),
      notes: notes.trim(),
    );
    items[idx] = updated;
    await _saveAll(items);
    return updated;
  }

  Future<void> deleteItem(String mediaId) async {
    final items = List<MediaItem>.from(await loadAll());
    final targetIdx = items.indexWhere((x) => x.id == mediaId);
    if (targetIdx < 0) return;
    final item = items.removeAt(targetIdx);
    await _saveAll(items);

    final root = await _ensureRoot();
    final mediaDir = Directory('${root.path}/media/$mediaId');
    if (await mediaDir.exists()) {
      await mediaDir.delete(recursive: true);
    }
    if (item.thumbnailPath != null && item.thumbnailPath!.isNotEmpty) {
      final thumbFile = File(item.thumbnailPath!);
      if (await thumbFile.exists()) {
        await thumbFile.delete();
      }
    }
  }

  Future<String?> cacheThumbnail(
    String mediaId, {
    String? thumbnailUrl,
    List<String> localFiles = const [],
    String mediaType = 'video',
  }) async {
    final root = await _ensureRoot();
    if ((mediaType == 'image' || mediaType == 'carousel') &&
        localFiles.isNotEmpty) {
      final first = File(localFiles.first);
      if (await first.exists()) return first.path;
    }

    if (thumbnailUrl != null && thumbnailUrl.startsWith('http')) {
      final dest = '${root.path}/thumbnails/$mediaId.jpg';
      try {
        await _dio.download(
          thumbnailUrl,
          dest,
          options: Options(headers: const {'Referrer-Policy': 'no-referrer'}),
        );
        if (await File(dest).exists()) return dest;
      } catch (_) {
        // Ignore thumbnail cache failure; placeholder icon is shown.
      }
    }
    return null;
  }

  Future<List<String>> exportFilesToDownloads(
    List<String> filePaths, {
    required String mediaType,
    String? customTreeUri,
    String? indexOnlyPath,
  }) async {
    final targets = indexOnlyPath != null ? [indexOnlyPath] : filePaths;
    final saved = <String>[];
    for (final path in targets) {
      final file = File(path);
      if (!await file.exists()) continue;
      final fileName = file.uri.pathSegments.isNotEmpty
          ? file.uri.pathSegments.last
          : 'mediavault_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final mime = mimeTypeFromPath(fileName);
      final location = await AndroidBridge.instance.saveToDownloads(
        sourcePath: file.path,
        fileName: fileName,
        mimeType: mime,
        mediaType: mediaType,
        customTreeUri: customTreeUri,
      );
      saved.add(location);
    }
    return saved;
  }
}
