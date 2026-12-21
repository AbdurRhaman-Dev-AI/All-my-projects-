import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import '../utils/formatters.dart';
import 'cookie_helper.dart';

/// Pure-Dart TikTok extractor (live-verified `tikwm.com` API):
/// Supports no-watermark HD/SD MP4 videos, MP3 audio, and photo slideshows.
class TikTokExtractor {
  TikTokExtractor(this._dio);

  final Dio _dio;

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final encoded = Uri.encodeQueryComponent(url);
    final resp = await _dio.get<String>(
      'https://www.tikwm.com/api/?url=$encoded&hd=1',
      options: Options(
        responseType: ResponseType.plain,
        headers: const {
          'User-Agent': kDesktopUserAgent,
          'Accept': 'application/json',
        },
      ),
    );

    final body = resp.data ?? '';
    if (resp.statusCode != 200 || body.isEmpty) {
      throw Exception('TikTok service returned HTTP ${resp.statusCode}.');
    }

    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final code = (decoded['code'] as num?)?.toInt() ?? -1;
    final data = decoded['data'] as Map<String, dynamic>?;
    if (code != 0 || data == null) {
      final msg = decoded['msg']?.toString() ?? 'Could not parse TikTok link.';
      throw Exception(msg);
    }

    final author = data['author'] as Map<String, dynamic>? ?? const {};
    final handle = author['unique_id']?.toString() ??
        author['nickname']?.toString() ??
        'tiktok';
    final title = (data['title']?.toString() ?? 'TikTok Post').trim();
    final cover = _absUrl(data['cover']?.toString() ?? data['origin_cover']?.toString());
    final duration = (data['duration'] as num?)?.toInt();
    final hdPlay = _absUrl(data['hdplay']?.toString());
    final play = _absUrl(data['play']?.toString());
    final music = _absUrl(data['music']?.toString());
    final hdSize = (data['hd_size'] as num?)?.toInt();
    final sdSize = (data['size'] as num?)?.toInt();
    final width = (data['width'] as num?)?.toInt();
    final height = (data['height'] as num?)?.toInt();
    final resDim = (width != null && height != null && width > 0 && height > 0)
        ? '${width}x$height'
        : null;
    final downloadHeaders = const {'User-Agent': kDesktopUserAgent};

    // Photo slideshow post
    final rawImages = (data['images'] as List?)
            ?.map((e) => _absUrl(e?.toString()))
            .whereType<String>()
            .toList() ??
        const [];
    if (rawImages.isNotEmpty) {
      final formats = <FormatOption>[
        FormatOption(
          id: 'original_images',
          kind: 'image',
          label: rawImages.length > 1
              ? 'All ${rawImages.length} Photos (Original)'
              : 'Original Photo',
          description: 'No-watermark TikTok slideshow images',
          resolutionTag: 'ORIG',
          badgeTag: 'JPG',
          fileExt: 'jpg',
          headers: downloadHeaders,
        ),
      ];
      if (music != null) {
        formats.add(
          FormatOption(
            id: 'audio_mp3_320',
            kind: 'audio',
            label: 'Audio (MP3)',
            description: 'Original TikTok sound track',
            resolutionTag: 'MP3',
            badgeTag: 'MP3',
            audioUrl: music,
            fileExt: 'mp3',
            headers: downloadHeaders,
          ),
        );
      }
      return InspectResult(
        url: url,
        platform: 'tiktok',
        sourceDomain: 'tiktok.com',
        siteName: 'TikTok',
        creator: normalizeCreator(handle),
        caption: title.isEmpty ? 'TikTok Slideshow' : title,
        thumbnailUrl: cover ?? rawImages.first,
        mediaType: rawImages.length > 1 ? 'carousel' : 'image',
        duration: duration,
        itemCount: rawImages.length,
        existingMediaId: existingMediaId,
        imageUrls: rawImages,
        downloadHeaders: downloadHeaders,
        formats: formats,
      );
    }

    // Standard TikTok Video
    final bestVideo = hdPlay ?? play;
    if (bestVideo == null) {
      throw Exception('No downloadable video stream found for this TikTok link.');
    }

      final formats = <FormatOption>[
        FormatOption(
          id: 'best_mp4',
          kind: 'video',
          label: hdPlay != null
              ? 'Best MP4 (HD No Watermark)'
              : 'Best MP4 (No Watermark)',
          description: 'Clean TikTok MP4 without watermark',
          resolutionTag: resDim ?? (hdPlay != null ? 'HD' : 'SD'),
          badgeTag: 'BEST',
          width: width,
          height: height,
          estimatedSizeBytes: hdSize ?? sdSize,
          estimatedSizeLabel: (hdSize ?? sdSize) != null
              ? '~${formatBytes(hdSize ?? sdSize)}'
              : null,
          videoUrl: bestVideo,
          fileExt: 'mp4',
          headers: downloadHeaders,
        ),
      ];

      if (hdPlay != null && play != null && hdPlay != play) {
        formats.add(
          FormatOption(
            id: 'mp4_sd',
            kind: 'video',
            label: 'Standard MP4',
            description: 'Smaller TikTok MP4 without watermark',
            resolutionTag: 'SD',
            badgeTag: 'SD',
            estimatedSizeBytes: sdSize,
            estimatedSizeLabel: sdSize != null ? '~${formatBytes(sdSize)}' : null,
            videoUrl: play,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
        );
      }

      if (music != null) {
        formats.add(
          FormatOption(
            id: 'audio_mp3_320',
            kind: 'audio',
            label: 'Audio (MP3)',
            description: 'Original TikTok audio track',
            resolutionTag: 'MP3',
            badgeTag: 'MP3',
            audioUrl: music,
            fileExt: 'mp3',
            headers: downloadHeaders,
          ),
        );
      }

      final coverUrls = cover != null ? [cover] : const <String>[];
      if (coverUrls.isNotEmpty) {
        formats.add(
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: 'Cover Image',
            description: 'Save TikTok video cover photo',
            resolutionTag: 'ORIG',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            customImageUrls: coverUrls,
            headers: downloadHeaders,
          ),
        );
      }

      return InspectResult(
        url: url,
        platform: 'tiktok',
        sourceDomain: 'tiktok.com',
        siteName: 'TikTok',
        creator: normalizeCreator(handle),
        caption: title.isEmpty ? 'TikTok Video' : title,
        thumbnailUrl: cover,
        mediaType: 'video',
        duration: duration,
        resolution: hdPlay != null ? 'HD' : 'SD',
        itemCount: 1,
        existingMediaId: existingMediaId,
        imageUrls: coverUrls,
        downloadHeaders: downloadHeaders,
        formats: formats,
      );
  }

  String? _absUrl(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();
    if (s.startsWith('http://') || s.startsWith('https://')) return s;
    if (s.startsWith('/')) return 'https://www.tikwm.com$s';
    return null;
  }
}
