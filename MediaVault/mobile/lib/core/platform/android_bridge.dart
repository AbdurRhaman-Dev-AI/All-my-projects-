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
class AndroidBridge {
  AndroidBridge._();

  static final AndroidBridge instance = AndroidBridge._();

  static const MethodChannel _shareChannel =
      MethodChannel('com.mediavault.app/share');
  static const MethodChannel _storageChannel =
      MethodChannel('com.mediavault.app/storage');
  static const MethodChannel _mediaChannel =
      MethodChannel('com.mediavault.app/media');

  final StreamController<String> _sharedTextController =
      StreamController<String>.broadcast();
  bool _initialized = false;

  Stream<String> get sharedTextStream => _sharedTextController.stream;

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

  /// Merges separate MP4 video and M4A/AAC audio tracks using Android's
  /// built-in hardware `MediaMuxer` (zero FFmpeg binary overhead).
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
}
