import 'dart:convert';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'formatters.dart';

const Map<String, String> formatSelectors = {
  'best_mp4': 'bv*+ba/b',
  'mp4_2160p': 'bv*[height<=2160]+ba/b[height<=2160]/b',
  'mp4_1440p': 'bv*[height<=1440]+ba/b[height<=1440]/b',
  'mp4_1080p': 'bv*[height<=1080]+ba/b[height<=1080]/b',
  'mp4_720p': 'bv*[height<=720]+ba/b[height<=720]/b',
  'mp4_480p': 'bv*[height<=480]+ba/b[height<=480]/b',
  'mp4_360p': 'bv*[height<=360]+ba/b[height<=360]/b',
  'mp4_240p': 'bv*[height<=240]+ba/b[height<=240]/b',
  'mp4_144p': 'bv*[height<=144]+ba/b[height<=144]/b',
  'audio_mp3': 'ba/b',
  'audio_mp3_320': 'ba/b',
  'audio_mp3_256': 'ba/b',
  'audio_mp3_128': 'ba/b',
  'original_images': 'best',
};

const Map<String, String> audioBitrates = {
  'audio_mp3': '192',
  'audio_mp3_320': '320',
  'audio_mp3_256': '256',
  'audio_mp3_128': '128',
};

const Map<String, int> _defaultTierKbps = {
  'mp4_2160p': 14000,
  'mp4_1440p': 7500,
  'mp4_1080p': 3200,
  'mp4_720p': 1600,
  'mp4_480p': 850,
  'mp4_360p': 550,
  'mp4_240p': 350,
  'mp4_144p': 200,
};

({String platform, String domain, String siteName}) detectSiteInfo(String url) {
  final uri = Uri.tryParse(url);
  final host = (uri?.host ?? '').toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final path = (uri?.path ?? '').toLowerCase();

  if (host == 'youtube.com' ||
      host == 'm.youtube.com' ||
      host == 'music.youtube.com' ||
      host == 'youtu.be') {
    if (path.contains('/shorts/')) {
      return (
        platform: 'youtube_shorts',
        domain: 'youtube.com',
        siteName: 'YouTube Shorts',
      );
    }
    return (platform: 'youtube', domain: 'youtube.com', siteName: 'YouTube');
  }
  if (host.contains('tiktok.com')) {
    return (platform: 'tiktok', domain: 'tiktok.com', siteName: 'TikTok');
  }
  if (host.contains('twitter.com') ||
      host.contains('x.com') ||
      host == 't.co' ||
      host.contains('fxtwitter.com') ||
      host.contains('vxtwitter.com')) {
    return (platform: 'twitter', domain: 'x.com', siteName: 'X / Twitter');
  }
  if (host.contains('instagram.com') || host.contains('instagr.am')) {
    return (platform: 'instagram', domain: 'instagram.com', siteName: 'Instagram');
  }
  if (host.contains('facebook.com') ||
      host.contains('fb.watch') ||
      host.contains('fb.com')) {
    return (platform: 'facebook', domain: 'facebook.com', siteName: 'Facebook');
  }
  if (host.contains('reddit.com') || host == 'redd.it') {
    return (platform: 'reddit', domain: 'reddit.com', siteName: 'Reddit');
  }
  if (host.contains('vimeo.com')) {
    return (platform: 'vimeo', domain: 'vimeo.com', siteName: 'Vimeo');
  }

  if (host.isNotEmpty) {
    final first = host.split('.').first;
    final cleanName =
        first.isNotEmpty ? '${first[0].toUpperCase()}${first.substring(1)}' : host;
    return (platform: host, domain: host, siteName: cleanName);
  }
  return (platform: 'other', domain: 'web', siteName: 'Web');
}

String classifyYtdlpError(String raw) {
  var msg = raw.trim();
  // Strip Flutter PlatformException(...) wrapper for clean user-readable errors
  final platformMatch = RegExp(
    r'^PlatformException\([^,]+,\s*(.*?)(?:,\s*null,\s*null\))?$',
    dotAll: true,
  ).firstMatch(msg);
  if (platformMatch != null && platformMatch.group(1) != null) {
    msg = platformMatch.group(1)!.trim();
    if (msg.endsWith(')')) msg = msg.substring(0, msg.length - 1).trim();
  }
  final lower = msg.toLowerCase();

  if (lower.contains('login') ||
      lower.contains('logged in') ||
      lower.contains('cookies') ||
      lower.contains('private') ||
      lower.contains('sign in') ||
      lower.contains('age-restricted') ||
      lower.contains('empty media response') ||
      lower.contains('401 unauthorized')) {
    return 'This post requires login/cookies. Open Settings → Platform Cookies to paste your cookies.txt, then try again.';
  }
  if (lower.contains('404') ||
      lower.contains('not found') ||
      lower.contains('does not exist') ||
      lower.contains('deleted') ||
      lower.contains('unavailable')) {
    return 'This post could not be found. It may have been deleted or the URL is invalid.';
  }
  if (lower.contains('429') || lower.contains('rate limit')) {
    return 'Rate-limited by the platform. Wait a moment and try again.';
  }
  if (lower.contains('unsupported url')) {
    return 'This website link is not supported by yt-dlp yet. Try updating yt-dlp in Settings.';
  }
  if (lower.contains('failed to resolve') ||
      lower.contains('network is unreachable') ||
      lower.contains('connection error') ||
      lower.contains('unable to download webpage')) {
    return 'Network error while reaching the site. Check your phone internet connection and try again.';
  }

  final lines = msg.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
  final errLine = lines.firstWhere(
    (l) => l.toLowerCase().contains('error:'),
    orElse: () => lines.isNotEmpty ? lines.last : 'Failed to extract media info.',
  );
  return errLine.replaceFirst(RegExp(r'^ERROR:\s*', caseSensitive: false), '').trim();
}

int? _estimateStreamBytes(Map<String, dynamic> fmt, double? duration) {
  final fs = (fmt['filesize'] as num?) ?? (fmt['filesize_approx'] as num?);
  if (fs != null && fs > 0) return fs.toInt();

  final tbr = fmt['tbr'] as num?;
  if (tbr != null && tbr > 0 && duration != null && duration > 0) {
    return ((tbr * 1000 / 8) * duration).toInt();
  }
  final vbr = (fmt['vbr'] as num?) ?? 0;
  final abr = (fmt['abr'] as num?) ?? 0;
  final combined = vbr + abr;
  if (combined > 0 && duration != null && duration > 0) {
    return ((combined * 1000 / 8) * duration).toInt();
  }
  return null;
}

String _extractCreator(Map<String, dynamic> info) {
  for (final key in ['uploader_id', 'channel', 'uploader', 'creator', 'author']) {
    final val = info[key];
    if (val is String && val.trim().isNotEmpty) {
      final cleaned = val.trim();
      return cleaned.startsWith('@') ? cleaned : '@$cleaned';
    }
  }
  return '@unknown';
}

String _extractCaption(Map<String, dynamic> info) {
  for (final key in ['description', 'title', 'fulltitle']) {
    final val = info[key];
    if (val is String && val.trim().isNotEmpty) {
      final s = val.trim();
      return s.length > 500 ? s.substring(0, 500) : s;
    }
  }
  return 'Untitled Media';
}

String? _extractResolution(Map<String, dynamic> info) {
  final w = info['width'];
  final h = info['height'];
  if (w is num && h is num && w > 0 && h > 0) {
    return '${w.toInt()}x${h.toInt()}';
  }
  final res = info['resolution'];
  if (res is String && res.trim().isNotEmpty) return res.trim();
  return null;
}

List<FormatOption> _buildFormats(String mediaType, Map<String, dynamic> info) {
  if (mediaType == 'image' || mediaType == 'carousel') {
    return const [
      FormatOption(
        id: 'original_images',
        kind: 'image',
        label: 'Original Images',
        description: 'Full-resolution image(s) saved to your Vault',
        resolutionTag: 'ORIG',
        badgeTag: 'IMG',
      ),
    ];
  }

  final rawList = (info['formats'] as List<dynamic>? ?? const [])
      .whereType<Map<String, dynamic>>()
      .toList();
  final duration = (info['duration'] as num?)?.toDouble();

  int? bestAudioBytes;
  for (final f in rawList) {
    final acodec = f['acodec']?.toString();
    final vcodec = f['vcodec']?.toString();
    if (acodec != null &&
        acodec != 'none' &&
        (vcodec == null || vcodec == 'none')) {
      final sz = _estimateStreamBytes(f, duration);
      if (sz != null && (bestAudioBytes == null || sz > bestAudioBytes)) {
        bestAudioBytes = sz;
      }
    }
  }

  int maxHeight = 0;
  for (final f in rawList) {
    final h = (f['height'] as num?)?.toInt();
    if (h != null && h > maxHeight) maxHeight = h;
  }

  const tiers = [
    ('mp4_2160p', '2160p', 'Ultra HD 4K MP4', '2160p', '4K', 2160, 99999),
    ('mp4_1440p', '1440p', '2K QHD MP4', '1440p', '2K', 1440, 2159),
    ('mp4_1080p', '1080p', 'Full HD MP4', '1080p', 'FHD', 1080, 1439),
    ('mp4_720p', '720p', 'HD MP4', '720p', 'HD', 720, 1079),
    ('mp4_480p', '480p', 'Standard 480p MP4', '480p', null, 480, 719),
    ('mp4_360p', '360p', 'Compact 360p MP4', '360p', null, 360, 479),
    ('mp4_240p', '240p', 'Low-data 240p MP4', '240p', null, 240, 359),
    ('mp4_144p', '144p', 'Minimum 144p MP4', '144p', null, 1, 239),
  ];

  final videoOpts = <FormatOption>[];
  int? bestTotalBytes;

  for (final tier in tiers) {
    final (id, label, desc, resTag, badge, minH, maxH) = tier;
    final matching = rawList.where((f) {
      final h = (f['height'] as num?)?.toInt();
      final vcodec = f['vcodec']?.toString();
      return h != null && h >= minH && h <= maxH && vcodec != 'none';
    }).toList();
    if (matching.isEmpty) continue;

    int? estBytes;
    for (final m in matching) {
      final vSz = _estimateStreamBytes(m, duration);
      if (vSz != null) {
        final acodec = m['acodec']?.toString();
        final hasAudio = acodec != null && acodec != 'none';
        final total = hasAudio ? vSz : vSz + (bestAudioBytes ?? 0);
        if (estBytes == null || total > estBytes) estBytes = total;
      }
    }
    if (estBytes == null && duration != null && duration > 0) {
      final kbps = (_defaultTierKbps[id] ?? 1200) + 128;
      estBytes = ((kbps * 1000 / 8) * duration).toInt();
    }
    if (estBytes != null &&
        (bestTotalBytes == null || estBytes > bestTotalBytes)) {
      bestTotalBytes = estBytes;
    }

    videoOpts.add(
      FormatOption(
        id: id,
        kind: 'video',
        label: label,
        description: desc,
        resolutionTag: resTag,
        badgeTag: badge,
        estimatedSizeBytes: estBytes,
        estimatedSizeLabel: estBytes != null ? '~${formatBytes(estBytes)}' : null,
      ),
    );
  }

  if (videoOpts.isEmpty) {
    for (final fallback in const [
      ('mp4_1080p', '1080p', 'Full HD MP4', '1080p', 'FHD'),
      ('mp4_720p', '720p', 'HD MP4', '720p', 'HD'),
      ('mp4_480p', '480p', 'Standard 480p MP4', '480p', null),
    ]) {
      final est = (duration != null && duration > 0)
          ? ((((_defaultTierKbps[fallback.$1] ?? 1200) + 128) * 1000 / 8) *
                  duration)
              .toInt()
          : null;
      videoOpts.add(
        FormatOption(
          id: fallback.$1,
          kind: 'video',
          label: fallback.$2,
          description: fallback.$3,
          resolutionTag: fallback.$4,
          badgeTag: fallback.$5,
          estimatedSizeBytes: est,
          estimatedSizeLabel: est != null ? '~${formatBytes(est)}' : null,
        ),
      );
    }
  }

  final topBytes = bestTotalBytes ??
      _estimateStreamBytes(info, duration) ??
      videoOpts.first.estimatedSizeBytes;

  final bestOption = FormatOption(
    id: 'best_mp4',
    kind: 'video',
    label: maxHeight > 0 ? 'Best MP4 (${maxHeight}p)' : 'Best MP4',
    description: 'Highest quality video + audio merged to MP4',
    resolutionTag: maxHeight > 0 ? '${maxHeight}p' : 'BEST',
    badgeTag: 'BEST',
    estimatedSizeBytes: topBytes,
    estimatedSizeLabel: topBytes != null ? '~${formatBytes(topBytes)}' : null,
  );

  final audio320 = (duration != null && duration > 0)
      ? (320000 / 8 * duration).toInt()
      : bestAudioBytes;
  final audio256 = (duration != null && duration > 0)
      ? (256000 / 8 * duration).toInt()
      : (bestAudioBytes != null ? (bestAudioBytes * 0.8).toInt() : null);
  final audio128 = (duration != null && duration > 0)
      ? (128000 / 8 * duration).toInt()
      : (bestAudioBytes != null ? (bestAudioBytes * 0.45).toInt() : null);

  return [
    bestOption,
    ...videoOpts,
    FormatOption(
      id: 'audio_mp3_320',
      kind: 'audio',
      label: '320 kbps',
      description: 'High-bitrate MP3 audio',
      resolutionTag: '320k',
      badgeTag: 'MP3',
      estimatedSizeBytes: audio320,
      estimatedSizeLabel: audio320 != null ? '~${formatBytes(audio320)}' : null,
    ),
    FormatOption(
      id: 'audio_mp3_256',
      kind: 'audio',
      label: '256 kbps',
      description: 'Balanced high-quality MP3 audio',
      resolutionTag: '256k',
      badgeTag: 'MP3',
      estimatedSizeBytes: audio256,
      estimatedSizeLabel: audio256 != null ? '~${formatBytes(audio256)}' : null,
    ),
    FormatOption(
      id: 'audio_mp3_128',
      kind: 'audio',
      label: '128 kbps',
      description: 'Compact MP3 audio',
      resolutionTag: '128k',
      badgeTag: 'MP3',
      estimatedSizeBytes: audio128,
      estimatedSizeLabel: audio128 != null ? '~${formatBytes(audio128)}' : null,
    ),
  ];
}

InspectResult parseYtdlpInspectJson(
  String rawJson,
  String originalUrl, {
  String? existingMediaId,
}) {
  // Some extractors emit extra lines before/after the JSON payload; grab the first JSON object.
  final trimmed = rawJson.trim();
  final start = trimmed.indexOf('{');
  final end = trimmed.lastIndexOf('}');
  final cleanJson =
      (start >= 0 && end > start) ? trimmed.substring(start, end + 1) : trimmed;

  final data = jsonDecode(cleanJson) as Map<String, dynamic>;
  final site = detectSiteInfo(originalUrl);

  final entries = data['entries'];
  Map<String, dynamic> target = data;
  int itemCount = 1;
  String mediaType = 'video';

  if (entries is List && entries.isNotEmpty) {
    final validEntries = entries.whereType<Map<String, dynamic>>().toList();
    if (validEntries.isNotEmpty) {
      target = validEntries.first;
      itemCount = validEntries.length;
      final hasVideo = validEntries.any((e) {
        final vcodec = e['vcodec']?.toString();
        final ext = (e['ext']?.toString() ?? '').toLowerCase();
        return (vcodec != null && vcodec != 'none') ||
            ext == 'mp4' ||
            ext == 'webm' ||
            ext == 'mov';
      });
      mediaType = hasVideo ? 'video' : (itemCount > 1 ? 'carousel' : 'image');
    }
  } else {
    final ext = (data['ext']?.toString() ?? '').toLowerCase();
    final isImg = ext == 'jpg' ||
        ext == 'jpeg' ||
        ext == 'png' ||
        ext == 'webp' ||
        (data['vcodec'] == 'none' && data['acodec'] == 'none');
    mediaType = isImg ? 'image' : 'video';
  }

  final creator = _extractCreator(target) != '@unknown'
      ? _extractCreator(target)
      : _extractCreator(data);
  final subs = data['subtitles'] ?? target['subtitles'];
  final autoSubs = data['automatic_captions'] ?? target['automatic_captions'];
  final hasSubs = (subs is Map && subs.isNotEmpty) ||
      (autoSubs is Map && autoSubs.isNotEmpty);

  return InspectResult(
    url: originalUrl,
    platform: site.platform,
    sourceDomain: site.domain,
    siteName: site.siteName,
    creator: creator,
    caption: _extractCaption(data),
    thumbnailUrl:
        (target['thumbnail'] as String?) ?? (data['thumbnail'] as String?),
    mediaType: mediaType,
    duration: (target['duration'] as num?)?.toInt() ??
        (data['duration'] as num?)?.toInt(),
    resolution: _extractResolution(target),
    itemCount: itemCount,
    subtitlesAvailable: hasSubs,
    existingMediaId: existingMediaId,
    formats: _buildFormats(mediaType, target),
  );
}
