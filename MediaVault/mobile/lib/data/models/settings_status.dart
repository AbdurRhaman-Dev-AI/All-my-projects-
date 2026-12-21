class SettingsStatus {
  const SettingsStatus({
    required this.cookiesConfigured,
    required this.ffmpegConfigured,
    required this.downloadDir,
    required this.autoExport,
    this.cookiesPath,
    this.ffmpegPath,
  });

  final bool cookiesConfigured;
  final bool ffmpegConfigured;
  final String downloadDir;
  final bool autoExport;
  final String? cookiesPath;
  final String? ffmpegPath;

  factory SettingsStatus.fromJson(Map<String, dynamic> json) {
    return SettingsStatus(
      cookiesConfigured: json['cookies_configured'] as bool? ?? false,
      ffmpegConfigured: json['ffmpeg_configured'] as bool? ?? false,
      downloadDir: json['download_dir'] as String? ?? '',
      autoExport: json['auto_export'] as bool? ?? true,
      cookiesPath: json['cookies_path'] as String?,
      ffmpegPath: json['ffmpeg_path'] as String?,
    );
  }
}
