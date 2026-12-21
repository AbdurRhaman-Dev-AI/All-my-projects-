import 'package:flutter/material.dart';

abstract final class ApiConstants {
  /// Default backend URL when connected via USB with `adb reverse tcp:8000 tcp:8000`.
  /// Switch to your PC's Wi-Fi IP (e.g. http://192.168.10.193:8000) or the
  /// Android Emulator alias (http://10.0.2.2:8000) anytime in Settings.
  static const String defaultBaseUrl = 'http://127.0.0.1:8000';

  static const Duration connectTimeout = Duration(seconds: 12);
  static const Duration receiveTimeout = Duration(seconds: 60);
  static const Duration queuePollInterval = Duration(milliseconds: 1500);
}

abstract final class PrefKeys {
  static const String serverUrl = 'mv_server_url';
  static const String themeMode = 'mv_theme_mode';
  static const String defaultFormat = 'mv_default_format';
}

class PlatformMeta {
  const PlatformMeta({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;
}

PlatformMeta resolvePlatformMeta(String platform, {String? siteName}) {
  switch (platform.toLowerCase()) {
    case 'youtube':
      return const PlatformMeta(
        label: 'YouTube',
        color: Color(0xFFFF0033),
        icon: Icons.play_circle_filled_rounded,
      );
    case 'youtube_shorts':
      return const PlatformMeta(
        label: 'Shorts',
        color: Color(0xFFFF0033),
        icon: Icons.bolt_rounded,
      );
    case 'instagram':
      return const PlatformMeta(
        label: 'Instagram',
        color: Color(0xFFE1306C),
        icon: Icons.camera_alt_rounded,
      );
    case 'tiktok':
      return const PlatformMeta(
        label: 'TikTok',
        color: Color(0xFF00F2EA),
        icon: Icons.music_note_rounded,
      );
    case 'facebook':
      return const PlatformMeta(
        label: 'Facebook',
        color: Color(0xFF1877F2),
        icon: Icons.public_rounded,
      );
    case 'twitter':
      return const PlatformMeta(
        label: 'X',
        color: Color(0xFF8B91A0),
        icon: Icons.alternate_email_rounded,
      );
    case 'reddit':
      return const PlatformMeta(
        label: 'Reddit',
        color: Color(0xFFFF4500),
        icon: Icons.forum_rounded,
      );
    case 'vimeo':
      return const PlatformMeta(
        label: 'Vimeo',
        color: Color(0xFF00ADEF),
        icon: Icons.videocam_rounded,
      );
    default:
      final fallback = (siteName != null && siteName.trim().isNotEmpty)
          ? siteName.trim()
          : (platform.isNotEmpty ? platform : 'Web');
      return PlatformMeta(
        label: fallback,
        color: const Color(0xFFAC58E9),
        icon: Icons.language_rounded,
      );
  }
}
