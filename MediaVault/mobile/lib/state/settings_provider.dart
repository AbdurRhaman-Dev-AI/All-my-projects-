import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';
import '../core/platform/android_bridge.dart';
import '../data/repositories/local_vault_repository.dart';

enum EngineStatus { initializing, ready, updating, error }

class SettingsState {
  const SettingsState({
    this.themeMode = ThemeMode.dark,
    this.defaultFormat = 'best_mp4',
    this.autoExportToDownloads = true,
    this.engineStatus = EngineStatus.initializing,
    this.ytdlpVersion,
    this.ffmpegReady = false,
    this.cookiesConfigured = false,
    this.engineError,
  });

  final ThemeMode themeMode;
  final String defaultFormat;
  final bool autoExportToDownloads;
  final EngineStatus engineStatus;
  final String? ytdlpVersion;
  final bool ffmpegReady;
  final bool cookiesConfigured;
  final String? engineError;

  SettingsState copyWith({
    ThemeMode? themeMode,
    String? defaultFormat,
    bool? autoExportToDownloads,
    EngineStatus? engineStatus,
    String? ytdlpVersion,
    bool? ffmpegReady,
    bool? cookiesConfigured,
    String? engineError,
    bool clearEngineError = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      autoExportToDownloads:
          autoExportToDownloads ?? this.autoExportToDownloads,
      engineStatus: engineStatus ?? this.engineStatus,
      ytdlpVersion: ytdlpVersion ?? this.ytdlpVersion,
      ffmpegReady: ffmpegReady ?? this.ffmpegReady,
      cookiesConfigured: cookiesConfigured ?? this.cookiesConfigured,
      engineError:
          clearEngineError ? null : (engineError ?? this.engineError),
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

    Future.microtask(initEngine);
    return SettingsState(
      themeMode: themeMode,
      defaultFormat: format,
      autoExportToDownloads: autoExport,
    );
  }

  Future<void> initEngine() async {
    state = state.copyWith(
      engineStatus: EngineStatus.initializing,
      clearEngineError: true,
    );
    try {
      final hasCookies =
          await ref.read(localVaultRepositoryProvider).hasCookies();
      final info = await AndroidBridge.instance.initEngine();
      final ready = info['ready'] == true;
      state = state.copyWith(
        engineStatus: ready ? EngineStatus.ready : EngineStatus.error,
        ytdlpVersion: info['version']?.toString(),
        ffmpegReady: info['ffmpeg'] == true,
        cookiesConfigured: hasCookies,
        clearEngineError: ready,
        engineError: ready ? null : 'On-device engine unavailable on this device.',
      );
    } catch (e) {
      state = state.copyWith(
        engineStatus: EngineStatus.error,
        engineError: e.toString(),
      );
    }
  }

  Future<String> updateEngine() async {
    state = state.copyWith(
      engineStatus: EngineStatus.updating,
      clearEngineError: true,
    );
    try {
      final info = await AndroidBridge.instance.updateEngine();
      final status = info['status']?.toString() ?? 'UNKNOWN';
      final ver = info['version']?.toString();
      state = state.copyWith(
        engineStatus: EngineStatus.ready,
        ytdlpVersion: ver,
        clearEngineError: true,
      );
      if (status == 'DONE') return 'Updated yt-dlp to ${ver ?? "latest"}';
      return 'yt-dlp is already up to date (${ver ?? "latest"})';
    } catch (e) {
      state = state.copyWith(
        engineStatus: EngineStatus.ready,
        engineError: e.toString(),
      );
      rethrow;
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
