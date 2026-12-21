import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class PickedFolder {
  const PickedFolder({required this.uri, required this.label});

  final String uri;
  final String label;
}

/// Bridge to Android native capabilities:
/// - Share Sheet intents (`ACTION_SEND`)
/// - MediaStore + Storage Access Framework (custom folder picker)
/// - Hardware `MediaExtractor` + `MediaMuxer` for merging MP4 video + AAC audio
///   and extracting standalone `.m4a` audio tracks
/// - Background `DownloadForegroundService` with pause/resume & atomic persistence
class AndroidBridge {
  AndroidBridge._();

  static final AndroidBridge instance = AndroidBridge._();

  static const MethodChannel _shareChannel =
      MethodChannel('com.mediavault.app/share');
  static const MethodChannel _storageChannel =
      MethodChannel('com.mediavault.app/storage');
  static const MethodChannel _mediaChannel =
      MethodChannel('com.mediavault.app/media');
  static const MethodChannel _downloadsChannel =
      MethodChannel('com.mediavault.app/downloads');
  static const EventChannel _downloadsEventsChannel =
      EventChannel('com.mediavault.app/downloads_events');

  final StreamController<String> _sharedTextController =
      StreamController<String>.broadcast();
  Stream<Map<String, dynamic>>? _downloadEventsStream;
  bool _initialized = false;

  Stream<String> get sharedTextStream => _sharedTextController.stream;

  Stream<Map<String, dynamic>> get downloadEventsStream {
    if (!Platform.isAndroid) return const Stream.empty();
    _downloadEventsStream ??= _downloadsEventsChannel
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .asBroadcastStream();
    return _downloadEventsStream!;
  }

  void init() {
    if (_initialized) return;
    _initialized = true;
    if (!Platform.isAndroid) return;

    _shareChannel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText') {
        final text = call.arguments as String?;
        if (text != null && text.trim().isNotEmpty) {
          _sharedTextController.add(text.trim());
        }
      }
    });
  }

  Future<String?> getInitialSharedText() async {
    if (!Platform.isAndroid) return null;
    try {
      final text =
          await _shareChannel.invokeMethod<String>('getInitialSharedText');
      return (text != null && text.trim().isNotEmpty) ? text.trim() : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<PickedFolder?> pickFolder() async {
    if (!Platform.isAndroid) return null;
    final res = await _storageChannel.invokeMethod<Map<dynamic, dynamic>>(
      'pickFolder',
    );
    if (res == null) return null;
    final uri = res['uri']?.toString() ?? '';
    final label = res['label']?.toString() ?? 'Custom Folder';
    if (uri.isEmpty) return null;
    return PickedFolder(uri: uri, label: label);
  }

  Future<String> saveToDownloads({
    required String sourcePath,
    required String fileName,
    required String mimeType,
    String mediaType = 'video',
    String? customTreeUri,
  }) async {
    if (!Platform.isAndroid) return sourcePath;
    final saved = await _storageChannel.invokeMethod<String>(
      'saveToDownloads',
      {
        'sourcePath': sourcePath,
        'fileName': fileName,
        'mimeType': mimeType,
        'mediaType': mediaType,
        if (customTreeUri != null && customTreeUri.isNotEmpty)
          'customTreeUri': customTreeUri,
      },
    );
    return saved ?? 'Downloads/MediaVault/$fileName';
  }

  Future<String> muxVideoAudio({
    required String videoPath,
    required String audioPath,
    required String outputPath,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Native MediaMuxer is only supported on Android.');
    }
    final merged = await _mediaChannel.invokeMethod<String>(
      'muxVideoAudio',
      {
        'videoPath': videoPath,
        'audioPath': audioPath,
        'outputPath': outputPath,
      },
    );
    if (merged == null || merged.isEmpty) {
      throw StateError('MediaMuxer returned an empty output path.');
    }
    return merged;
  }

  Future<String> extractAudioFromVideo({
    required String videoPath,
    required String outputPath,
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('Audio extraction is only supported on Android.');
    }
    final out = await _mediaChannel.invokeMethod<String>(
      'extractAudioFromVideo',
      {
        'videoPath': videoPath,
        'outputPath': outputPath,
      },
    );
    if (out == null || out.isEmpty) {
      throw StateError('Audio extraction returned an empty output path.');
    }
    return out;
  }

  Future<void> initVaultRoot(String rootPath) async {
    if (!Platform.isAndroid) return;
    try {
      await _downloadsChannel.invokeMethod<String>(
        'initVaultRoot',
        {'rootPath': rootPath},
      );
    } catch (_) {}
  }

  Future<void> requestNotificationPermission() async {
    if (!Platform.isAndroid) return;
    try {
      await _downloadsChannel.invokeMethod<bool>('requestNotificationPermission');
    } catch (_) {}
  }

  Future<void> enqueueDownload(Map<String, dynamic> payload) async {
    if (!Platform.isAndroid) return;
    await _downloadsChannel.invokeMethod<bool>('enqueueDownload', payload);
  }

  Future<void> pauseDownload(String jobId) async {
    if (!Platform.isAndroid) return;
    await _downloadsChannel.invokeMethod<bool>(
      'pauseDownload',
      {'jobId': jobId},
    );
  }

  Future<void> resumeDownload(
    String jobId, {
    Map<String, dynamic>? refreshedPayload,
  }) async {
    if (!Platform.isAndroid) return;
    await _downloadsChannel.invokeMethod<bool>(
      'resumeDownload',
      {
        'jobId': jobId,
        if (refreshedPayload != null) 'refreshedPayload': refreshedPayload,
      },
    );
  }

  Future<void> cancelDownload(String jobId) async {
    if (!Platform.isAndroid) return;
    await _downloadsChannel.invokeMethod<bool>(
      'cancelDownload',
      {'jobId': jobId},
    );
  }

  Future<void> removeJob(String jobId) async {
    if (!Platform.isAndroid) return;
    await _downloadsChannel.invokeMethod<bool>(
      'removeJob',
      {'jobId': jobId},
    );
  }

  Future<void> clearCompleted() async {
    if (!Platform.isAndroid) return;
    await _downloadsChannel.invokeMethod<bool>('clearCompleted');
  }

  Future<List<Map<String, dynamic>>> getQueueSnapshot() async {
    if (!Platform.isAndroid) return const [];
    final raw = await _downloadsChannel.invokeMethod<List<dynamic>>(
      'getQueueSnapshot',
    );
    if (raw == null) return const [];
    return raw
        .whereType<Map>()
        .map((m) => _deepConvertMap(m))
        .toList();
  }

  static Map<String, dynamic> _deepConvertMap(Map<dynamic, dynamic> input) {
    final out = <String, dynamic>{};
    input.forEach((k, v) {
      final key = k.toString();
      if (v is Map) {
        out[key] = _deepConvertMap(v);
      } else if (v is List) {
        out[key] = v.map((e) => e is Map ? _deepConvertMap(e) : e).toList();
      } else {
        out[key] = v;
      }
    });
    return out;
  }
}
