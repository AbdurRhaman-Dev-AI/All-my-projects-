import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Bridge to Android native capabilities: Share Sheet intents & MediaStore Downloads.
class AndroidBridge {
  AndroidBridge._();

  static final AndroidBridge instance = AndroidBridge._();

  static const MethodChannel _shareChannel =
      MethodChannel('com.mediavault.app/share');
  static const MethodChannel _storageChannel =
      MethodChannel('com.mediavault.app/storage');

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

  Future<String> saveToDownloads({
    required String sourcePath,
    required String fileName,
    required String mimeType,
  }) async {
    if (!Platform.isAndroid) return sourcePath;
    final saved = await _storageChannel.invokeMethod<String>(
      'saveToDownloads',
      {
        'sourcePath': sourcePath,
        'fileName': fileName,
        'mimeType': mimeType,
      },
    );
    return saved ?? 'Downloads/MediaVault/$fileName';
  }
}
