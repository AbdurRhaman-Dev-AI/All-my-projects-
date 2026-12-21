String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  if (idx == 0) return '${value.toInt()} B';
  return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} ${units[idx]}';
}

String formatDuration(int? seconds) {
  if (seconds == null || seconds <= 0) return '';
  final hrs = seconds ~/ 3600;
  final mins = (seconds % 3600) ~/ 60;
  final secs = seconds % 60;
  if (hrs > 0) {
    return '$hrs:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
  return '$mins:${secs.toString().padLeft(2, '0')}';
}

String formatRelativeDate(DateTime date) {
  final diff = DateTime.now().difference(date.toLocal());
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  final local = date.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

/// Extracts the first http/https URL from raw shared text (e.g. "Title https://youtu.be/...").
String? extractFirstUrl(String input) {
  final match = RegExp(r'https?://[^\s<>"]+').firstMatch(input.trim());
  return match?.group(0);
}

String mimeTypeFromPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.mp4')) return 'video/mp4';
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  if (lower.endsWith('.mp3')) return 'audio/mpeg';
  if (lower.endsWith('.m4a')) return 'audio/mp4';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.zip')) return 'application/zip';
  return 'application/octet-stream';
}

String humanizeFormatId(String formatId) {
  switch (formatId) {
    case 'best_mp4':
      return 'Best MP4';
    case 'mp4_hd':
      return 'HD MP4';
    case 'mp4_sd':
      return 'SD MP4';
    case 'original_images':
      return 'Original Images';
    case 'audio_m4a_hq':
      return 'Audio HQ (M4A)';
    case 'audio_m4a_std':
      return 'Audio Compact';
    case 'audio_mp3':
      return 'Audio (MP3)';
    case 'audio_mp3_320':
      return 'Audio HQ';
    case 'audio_mp3_256':
      return 'Audio 256k';
    case 'audio_mp3_128':
      return 'Audio 128k';
    default:
      return formatId.replaceFirst('mp4_', '').toUpperCase();
  }
}
