import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';
import '../core/platform/android_bridge.dart';
import '../data/repositories/local_vault_repository.dart';

enum EngineStatus { ready, error }

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.dark,
    this.defaultFormat = 'best_mp4',
    this.autoExportToDownloads = true,
    this.engineStatus = EngineStatus.ready,
    this.cookiesConfigured = false,
    this.videoFolderUri,
    this.videoFolderLabel,
    this.audioFolderUri,
    this.audioFolderLabel,
    this.imageFolderUri,
    this.imageFolderLabel,
  });

  final ThemeMode themeMode;
  final String defaultFormat;
  final bool autoExportToDownloads;
  final EngineStatus engineStatus;
  final bool cookiesConfigured;

  final String? videoFolderUri;
  final String? videoFolderLabel;
  final String? audioFolderUri;
  final String? audioFolderLabel;
  final String? imageFolderUri;
  final String? imageFolderLabel;

  String? folderUriFor(String mediaType) {
    switch (mediaType.toLowerCase()) {
      case 'audio':
        return audioFolderUri;
      case 'image':
      case 'carousel':
        return imageFolderUri;
      default:
        return videoFolderUri;
    }
  }

  String folderLabelFor(String mediaType) {
    switch (mediaType.toLowerCase()) {
      case 'audio':
        return audioFolderLabel ?? 'Downloads/MediaVault/Audio';
      case 'image':
      case 'carousel':
        return imageFolderLabel ?? 'Downloads/MediaVault/Images';
      default:
        return videoFolderLabel ?? 'Downloads/MediaVault/Videos';
    }
  }

  SettingsState copyWith({
    ThemeMode? themeMode,
    String? defaultFormat,
    bool? autoExportToDownloads,
    EngineStatus? engineStatus,
    bool? cookiesConfigured,
    String? videoFolderUri,
    String? videoFolderLabel,
    bool clearVideoFolder = false,
    String? audioFolderUri,
    String? audioFolderLabel,
    bool clearAudioFolder = false,
    String? imageFolderUri,
    String? imageFolderLabel,
    bool clearImageFolder = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      autoExportToDownloads:
          autoExportToDownloads ?? this.autoExportToDownloads,
      engineStatus: engineStatus ?? this.engineStatus,
      cookiesConfigured: cookiesConfigured ?? this.cookiesConfigured,
      videoFolderUri:
          clearVideoFolder ? null : (videoFolderUri ?? this.videoFolderUri),
      videoFolderLabel:
          clearVideoFolder ? null : (videoFolderLabel ?? this.videoFolderLabel),
      audioFolderUri:
          clearAudioFolder ? null : (audioFolderUri ?? this.audioFolderUri),
      audioFolderLabel:
          clearAudioFolder ? null : (audioFolderLabel ?? this.audioFolderLabel),
      imageFolderUri:
          clearImageFolder ? null : (imageFolderUri ?? this.imageFolderUri),
      imageFolderLabel:
          clearImageFolder ? null : (imageFolderLabel ?? this.imageFolderLabel),
    );
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden.');
});

final localVaultRepositoryProvider = Provider<LocalVaultRepository>((ref) {
  return LocalVaultRepository();
});

class SettingsNotifier extends Notifier<SettingsState> {
  static const _autoExportKey = 'mv_auto_export_downloads';
  static const _videoUriKey = 'mv_video_folder_uri';
  static const _videoLabelKey = 'mv_video_folder_label';
  static const _audioUriKey = 'mv_audio_folder_uri';
  static const _audioLabelKey = 'mv_audio_folder_label';
  static const _imageUriKey = 'mv_image_folder_uri';
  static const _imageLabelKey = 'mv_image_folder_label';

  @override
  SettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawTheme = prefs.getString(PrefKeys.themeMode) ?? 'dark';
    final format = prefs.getString(PrefKeys.defaultFormat) ?? 'best_mp4';
    final autoExport = prefs.getBool(_autoExportKey) ?? true;

    final themeMode = switch (rawTheme) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };

    Future.microtask(_loadCookiesStatus);
    return SettingsState(
      themeMode: themeMode,
      defaultFormat: format,
      autoExportToDownloads: autoExport,
      engineStatus: EngineStatus.ready,
      videoFolderUri: prefs.getString(_videoUriKey),
      videoFolderLabel: prefs.getString(_videoLabelKey),
      audioFolderUri: prefs.getString(_audioUriKey),
      audioFolderLabel: prefs.getString(_audioLabelKey),
      imageFolderUri: prefs.getString(_imageUriKey),
      imageFolderLabel: prefs.getString(_imageLabelKey),
    );
  }

  Future<void> _loadCookiesStatus() async {
    try {
      final hasCookies =
          await ref.read(localVaultRepositoryProvider).hasCookies();
      state = state.copyWith(cookiesConfigured: hasCookies);
    } catch (_) {}
  }

  Future<PickedFolder?> pickFolderFor(String mediaType) async {
    final picked = await AndroidBridge.instance.pickFolder();
    if (picked == null) return null;
    final prefs = ref.read(sharedPreferencesProvider);

    switch (mediaType.toLowerCase()) {
      case 'audio':
        await prefs.setString(_audioUriKey, picked.uri);
        await prefs.setString(_audioLabelKey, picked.label);
        state = state.copyWith(
          audioFolderUri: picked.uri,
          audioFolderLabel: picked.label,
        );
      case 'image':
      case 'carousel':
        await prefs.setString(_imageUriKey, picked.uri);
        await prefs.setString(_imageLabelKey, picked.label);
        state = state.copyWith(
          imageFolderUri: picked.uri,
          imageFolderLabel: picked.label,
        );
      default:
        await prefs.setString(_videoUriKey, picked.uri);
        await prefs.setString(_videoLabelKey, picked.label);
        state = state.copyWith(
          videoFolderUri: picked.uri,
          videoFolderLabel: picked.label,
        );
    }
    return picked;
  }

  Future<void> resetFolderFor(String mediaType) async {
    final prefs = ref.read(sharedPreferencesProvider);
    switch (mediaType.toLowerCase()) {
      case 'audio':
        await prefs.remove(_audioUriKey);
        await prefs.remove(_audioLabelKey);
        state = state.copyWith(clearAudioFolder: true);
      case 'image':
      case 'carousel':
        await prefs.remove(_imageUriKey);
        await prefs.remove(_imageLabelKey);
        state = state.copyWith(clearImageFolder: true);
      default:
        await prefs.remove(_videoUriKey);
        await prefs.remove(_videoLabelKey);
        state = state.copyWith(clearVideoFolder: true);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    await prefs.setString(PrefKeys.themeMode, value);
    state = state.copyWith(themeMode: mode);
  }

  Future<void> setDefaultFormat(String formatId) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(PrefKeys.defaultFormat, formatId);
    state = state.copyWith(defaultFormat: formatId);
  }

  Future<void> setAutoExport(bool enabled) async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setBool(_autoExportKey, enabled);
    state = state.copyWith(autoExportToDownloads: enabled);
  }

  Future<void> saveCookies(String content) async {
    final configured =
        await ref.read(localVaultRepositoryProvider).saveCookies(content);
    state = state.copyWith(cookiesConfigured: configured);
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);
