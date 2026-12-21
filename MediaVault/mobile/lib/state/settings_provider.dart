import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../data/models/settings_status.dart';
import '../data/repositories/media_vault_repository.dart';

enum ConnectionStateStatus { unknown, checking, connected, error }

class SettingsState {
  const SettingsState({
    this.serverUrl = ApiConstants.defaultBaseUrl,
    this.themeMode = ThemeMode.dark,
    this.defaultFormat = 'best_mp4',
    this.connection = ConnectionStateStatus.unknown,
    this.connectionError,
    this.backendStatus,
  });

  final String serverUrl;
  final ThemeMode themeMode;
  final String defaultFormat;
  final ConnectionStateStatus connection;
  final String? connectionError;
  final SettingsStatus? backendStatus;

  SettingsState copyWith({
    String? serverUrl,
    ThemeMode? themeMode,
    String? defaultFormat,
    ConnectionStateStatus? connection,
    String? connectionError,
    bool clearConnectionError = false,
    SettingsStatus? backendStatus,
  }) {
    return SettingsState(
      serverUrl: serverUrl ?? this.serverUrl,
      themeMode: themeMode ?? this.themeMode,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      connection: connection ?? this.connection,
      connectionError: clearConnectionError
          ? null
          : (connectionError ?? this.connectionError),
      backendStatus: backendStatus ?? this.backendStatus,
    );
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden.');
});

class SettingsNotifier extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final url =
        prefs.getString(PrefKeys.serverUrl) ?? ApiConstants.defaultBaseUrl;
    final rawTheme = prefs.getString(PrefKeys.themeMode) ?? 'dark';
    final format = prefs.getString(PrefKeys.defaultFormat) ?? 'best_mp4';

    final themeMode = switch (rawTheme) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };

    Future.microtask(testConnection);
    return SettingsState(
      serverUrl: url,
      themeMode: themeMode,
      defaultFormat: format,
    );
  }

  Future<void> setServerUrl(String url) async {
    var normalized = url.trim();
    if (normalized.isEmpty) normalized = ApiConstants.defaultBaseUrl;
    if (!normalized.startsWith('http://') &&
        !normalized.startsWith('https://')) {
      normalized = 'http://$normalized';
    }
    normalized = normalized.replaceAll(RegExp(r'/+$'), '');

    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(PrefKeys.serverUrl, normalized);
    state = state.copyWith(
      serverUrl: normalized,
      connection: ConnectionStateStatus.unknown,
      clearConnectionError: true,
    );
    await testConnection();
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

  Future<bool> testConnection() async {
    state = state.copyWith(
      connection: ConnectionStateStatus.checking,
      clearConnectionError: true,
    );
    try {
      final repo = MediaVaultRepository(ApiClient(baseUrl: state.serverUrl));
      final healthy = await repo.checkHealth();
      if (!healthy) {
        state = state.copyWith(
          connection: ConnectionStateStatus.error,
          connectionError: 'Server responded unexpectedly.',
        );
        return false;
      }
      final status = await repo.getSettingsStatus();
      state = state.copyWith(
        connection: ConnectionStateStatus.connected,
        backendStatus: status,
        clearConnectionError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        connection: ConnectionStateStatus.error,
        connectionError: e.toString(),
      );
      return false;
    }
  }

  Future<void> saveCookies(String content) async {
    final repo = ref.read(repositoryProvider);
    await repo.saveCookies(content);
    await testConnection();
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, SettingsState>(SettingsNotifier.new);

final apiClientProvider = Provider<ApiClient>((ref) {
  final serverUrl = ref.watch(settingsProvider.select((s) => s.serverUrl));
  return ApiClient(baseUrl: serverUrl);
});

final repositoryProvider = Provider<MediaVaultRepository>((ref) {
  return MediaVaultRepository(ref.watch(apiClientProvider));
});
