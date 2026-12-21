import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class EngineProgress {
  const EngineProgress({
    required this.jobId,
    required this.percent,
    required this.etaSeconds,
    required this.line,
  });

  final String jobId;
  final double percent;
  final int etaSeconds;
  final String line;
}

class PickedFolder {
  const PickedFolder({required this.uri, required this.label});

  final String uri;
  final String label;
}

/// Bridge to Android native capabilities:
/// - Share Sheet intents (`ACTION_SEND`)
/// - MediaStore + Storage Access Framework (custom folder picker)
/// - Standalone on-device `yt-dlp` + `FFmpeg` + `QuickJS` engine
class AndroidBridge {
  AndroidBridge._();

  static final AndroidBridge instance = AndroidBridge._();

  static const MethodChannel _shareChannel =
      MethodChannel('com.mediavault.app/share');
  static const MethodChannel _storageChannel =
      MethodChannel('com.mediavault.app/storage');
  static const MethodChannel _engineChannel =
      MethodChannel('com.mediavault.app/engine');

  final StreamController<String> _sharedTextController =
      StreamController<String>.broadcast();
  final StreamController<EngineProgress> _progressController =
      StreamController<EngineProgress>.broadcast();
  bool _initialized = false;

  Stream<String> get sharedTextStream => _sharedTextController.stream;
  Stream<EngineProgress> get engineProgressStream => _progressController.stream;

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

    _engineChannel.setMethodCallHandler((call) async {
      if (call.method == 'onProgress' && call.arguments is Map) {
        final map = Map<dynamic, dynamic>.from(call.arguments as Map);
        final jobId = map['jobId']?.toString() ?? '';
        final percent = (map['percent'] as num?)?.toDouble() ?? 0.0;
        final eta = (map['eta'] as num?)?.toInt() ?? 0;
        final line = map['line']?.toString() ?? '';
        if (jobId.isNotEmpty) {
          _progressController.add(
            EngineProgress(
              jobId: jobId,
              percent: percent < 0 ? 0.0 : percent.clamp(0.0, 100.0),
              etaSeconds: eta < 0 ? 0 : eta,
              line: line,
            ),
          );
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

  Future<Map<String, dynamic>> initEngine() async {
    init();
    if (!Platform.isAndroid) {
      return {'ready': false, 'version': 'unsupported', 'ffmpeg': false};
    }
    final res = await _engineChannel.invokeMethod<Map<dynamic, dynamic>>(
      'initEngine',
    );
    return Map<String, dynamic>.from(res ?? const {});
  }

  Future<Map<String, dynamic>> updateEngine() async {
    init();
    final res = await _engineChannel.invokeMethod<Map<dynamic, dynamic>>(
      'updateEngine',
    );
    return Map<String, dynamic>.from(res ?? const {});
  }

  Future<String> inspectUrlJson(String url, {String? cookiesPath}) async {
    init();
    final out = await _engineChannel.invokeMethod<String>(
      'inspectUrl',
      {
        'url': url,
        if (cookiesPath != null && cookiesPath.isNotEmpty)
          'cookiesPath': cookiesPath,
      },
    );
    return out ?? '';
  }

  Future<List<String>> downloadMedia({
    required String jobId,
    required String url,
    required String outputDir,
    required String safeStem,
    required String formatSelector,
    String? audioBitrate,
    bool downloadSubtitles = false,
    String? cookiesPath,
  }) async {
    init();
    final res = await _engineChannel.invokeMethod<List<dynamic>>(
      'downloadMedia',
      {
        'jobId': jobId,
        'url': url,
        'outputDir': outputDir,
        'safeStem': safeStem,
        'formatSelector': formatSelector,
        if (audioBitrate != null && audioBitrate.isNotEmpty)
          'audioBitrate': audioBitrate,
        'downloadSubtitles': downloadSubtitles,
        if (cookiesPath != null && cookiesPath.isNotEmpty)
          'cookiesPath': cookiesPath,
      },
    );
    return (res ?? const []).map((e) => e.toString()).toList();
  }

  Future<bool> cancelDownload(String jobId) async {
    if (!Platform.isAndroid) return false;
    final ok = await _engineChannel.invokeMethod<bool>(
      'cancelDownload',
      {'jobId': jobId},
    );
    return ok ?? false;
  }
}
