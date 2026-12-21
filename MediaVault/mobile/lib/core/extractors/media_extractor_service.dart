import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';
import 'facebook_extractor.dart';
import 'instagram_extractor.dart';
import 'tiktok_extractor.dart';
import 'twitter_extractor.dart';
import 'youtube_extractor.dart';

/// Unified, zero-Python, ultra-fast pure-Dart media extractor service.
/// Supports YouTube (videos, Shorts, audio, & Community Post images),
/// Instagram (reels, videos, photos, carousels), X/Twitter (videos, GIFs,
/// photos, carousels), Facebook (share links, reels, videos, photos),
/// TikTok (HD/SD no-watermark videos, audio, photo slideshows), and generic
/// direct media / OpenGraph URLs.
class MediaExtractorService {
  MediaExtractorService._()
      : _dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 20),
            followRedirects: true,
            maxRedirects: 8,
            validateStatus: (status) => status != null && status < 500,
          ),
        ) {
    _youtube = YoutubeExtractor(_dio);
    _instagram = InstagramExtractor(_dio);
    _twitter = TwitterExtractor(_dio);
    _facebook = FacebookExtractor(_dio);
    _tiktok = TikTokExtractor(_dio);
  }

  static final MediaExtractorService instance = MediaExtractorService._();

  final Dio _dio;
  late final YoutubeExtractor _youtube;
  late final InstagramExtractor _instagram;
  late final TwitterExtractor _twitter;
  late final FacebookExtractor _facebook;
  late final TikTokExtractor _tiktok;

  /// Shared persistent HTTP client for streaming downloads.
  Dio get dio => _dio;

  Future<InspectResult> inspect(
    String rawUrl, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    final host = (uri?.host ?? '').toLowerCase();

    if (host.contains('youtube.com') ||
        host.contains('youtu.be') ||
        host.contains('m.youtube.com') ||
        host.contains('music.youtube.com')) {
      return _youtube.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    if (host.contains('instagram.com') || host.contains('instagr.am')) {
      return _instagram.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    if (host.contains('twitter.com') ||
        host.contains('x.com') ||
        host == 't.co' ||
        host.contains('vxtwitter.com') ||
        host.contains('fxtwitter.com') ||
        host.contains('fixvx.com')) {
      return _twitter.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    if (host.contains('facebook.com') ||
        host.contains('fb.watch') ||
        host.contains('fb.com') ||
        host.contains('m.facebook.com')) {
      return _facebook.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    if (host.contains('tiktok.com')) {
      return _tiktok.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    return _inspectGenericUrl(
      url,
      cookiesPath: cookiesPath,
      existingMediaId: existingMediaId,
    );
  }

  /// Resolves a requested format ID against the available formats on [result],
  /// gracefully handling legacy preference aliases (e.g. `audio_mp3_320`,
  /// `mp4_1080p`, `best_mp4`, `original_images`).
  FormatOption selectFormat(InspectResult result, String requestedFormatId) {
    final formats = result.formats;
    if (formats.isEmpty) {
      throw Exception('No downloadable format available for this link.');
    }

    // 1. Exact match
    for (final f in formats) {
      if (f.id == requestedFormatId) return f;
    }

    // 2. Audio alias match
    if (requestedFormatId.startsWith('audio_')) {
      final audio = formats.where((f) => f.kind == 'audio').toList();
      if (audio.isNotEmpty) return audio.first;
    }

    // 3. Image alias match
    if (requestedFormatId == 'original_images') {
      final imgs = formats.where((f) => f.kind == 'image').toList();
      if (imgs.isNotEmpty) return imgs.first;
    }

    // 4. Resolution cap match (e.g. mp4_1080p -> closest <= 1080p)
    final resMatch = RegExp(r'^mp4_(\d+)p$').firstMatch(requestedFormatId);
    if (resMatch != null) {
      final targetH = int.tryParse(resMatch.group(1)!) ?? 1080;
      final videos = formats.where((f) => f.kind == 'video').toList();
      FormatOption? bestUnder;
      int bestH = -1;
      for (final v in videos) {
        final vm = RegExp(r'^mp4_(\d+)p$').firstMatch(v.id);
        final vh = vm != null ? int.tryParse(vm.group(1)!) : null;
        if (vh != null && vh <= targetH && vh > bestH) {
          bestH = vh;
          bestUnder = v;
        }
      }
      if (bestUnder != null) return bestUnder;
      if (videos.isNotEmpty) return videos.first;
    }

    // 5. Fallback to best video, then first available format
    return formats.where((f) => f.kind == 'video').firstOrNull ?? formats.first;
  }

  Future<InspectResult> _inspectGenericUrl(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final site = detectSiteInfo(url);
    final cookie = await cookieHeaderForHost(cookiesPath, site.domain);
    final headers = {
      'User-Agent': kDesktopUserAgent,
      if (cookie != null) 'Cookie': cookie,
    };

    // Quick HEAD check for direct media links (.mp4, .mp3, .jpg, etc.)
    try {
      final head = await _dio.head<void>(url, options: Options(headers: headers));
      final ctype = (head.headers.value('content-type') ?? '').toLowerCase();
      final len = int.tryParse(head.headers.value('content-length') ?? '');
      final finalUrl = head.realUri.toString();

      if (ctype.startsWith('video/')) {
        final ext = ctype.contains('webm') ? 'webm' : 'mp4';
        return InspectResult(
          url: url,
          platform: site.platform,
          sourceDomain: site.domain,
          siteName: site.siteName,
          creator: normalizeCreator(site.domain),
          caption: _fileNameFromUrl(finalUrl, 'Direct Video'),
          mediaType: 'video',
          existingMediaId: existingMediaId,
          downloadHeaders: headers,
          formats: [
            FormatOption(
              id: 'best_mp4',
              kind: 'video',
              label: 'Direct ${ext.toUpperCase()}',
              description: 'Direct video file',
              badgeTag: 'BEST',
              estimatedSizeBytes: len,
              videoUrl: finalUrl,
              fileExt: ext,
              headers: headers,
            ),
          ],
        );
      }
      if (ctype.startsWith('audio/')) {
        final ext = ctype.contains('mpeg')
            ? 'mp3'
            : ctype.contains('ogg')
                ? 'ogg'
                : 'm4a';
        return InspectResult(
          url: url,
          platform: site.platform,
          sourceDomain: site.domain,
          siteName: site.siteName,
          creator: normalizeCreator(site.domain),
          caption: _fileNameFromUrl(finalUrl, 'Direct Audio'),
          mediaType: 'audio',
          existingMediaId: existingMediaId,
          downloadHeaders: headers,
          formats: [
            FormatOption(
              id: 'audio_m4a_hq',
              kind: 'audio',
              label: 'Direct ${ext.toUpperCase()}',
              description: 'Direct audio file',
              badgeTag: ext.toUpperCase(),
              estimatedSizeBytes: len,
              audioUrl: finalUrl,
              fileExt: ext,
              headers: headers,
            ),
          ],
        );
      }
      if (ctype.startsWith('image/')) {
        final ext = ctype.contains('png')
            ? 'png'
            : ctype.contains('webp')
                ? 'webp'
                : 'jpg';
        return InspectResult(
          url: url,
          platform: site.platform,
          sourceDomain: site.domain,
          siteName: site.siteName,
          creator: normalizeCreator(site.domain),
          caption: _fileNameFromUrl(finalUrl, 'Direct Image'),
          thumbnailUrl: finalUrl,
          mediaType: 'image',
          existingMediaId: existingMediaId,
          imageUrls: [finalUrl],
          downloadHeaders: headers,
          formats: [
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: 'Original Image',
              description: 'Direct image file',
              badgeTag: ext.toUpperCase(),
              estimatedSizeBytes: len,
              fileExt: ext,
              headers: headers,
            ),
          ],
        );
      }
    } catch (_) {
      // Fall through to HTML OpenGraph extraction.
    }

    // HTML OpenGraph fallback
    final resp = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain, headers: headers),
    );
    final html = resp.data ?? '';
    if (resp.statusCode != 200 || html.isEmpty) {
      throw Exception('Could not load this link (HTTP ${resp.statusCode}).');
    }

    final title = extractMetaContent(html, 'og:title') ?? site.siteName;
    final ogVideo = extractMetaContent(html, 'og:video:secure_url') ??
        extractMetaContent(html, 'og:video');
    final videoSrcMatch =
        RegExp('<video[^>]+src=["\'](https?://[^"\']+)["\']', caseSensitive: false)
            .firstMatch(html);
    final foundVideo = ogVideo ?? videoSrcMatch?.group(1);
    final ogImage = extractMetaContent(html, 'og:image');

    if (foundVideo != null && foundVideo.startsWith('http')) {
      return InspectResult(
        url: url,
        platform: site.platform,
        sourceDomain: site.domain,
        siteName: site.siteName,
        creator: normalizeCreator(site.domain),
        caption: title,
        thumbnailUrl: ogImage,
        mediaType: 'video',
        existingMediaId: existingMediaId,
        imageUrls: ogImage != null ? [ogImage] : const [],
        downloadHeaders: headers,
        formats: [
          FormatOption(
            id: 'best_mp4',
            kind: 'video',
            label: 'Best MP4',
            description: 'Video extracted from page',
            badgeTag: 'BEST',
            videoUrl: foundVideo,
            fileExt: 'mp4',
            headers: headers,
          ),
        ],
      );
    }

    if (ogImage != null && ogImage.startsWith('http')) {
      return InspectResult(
        url: url,
        platform: site.platform,
        sourceDomain: site.domain,
        siteName: site.siteName,
        creator: normalizeCreator(site.domain),
        caption: title,
        thumbnailUrl: ogImage,
        mediaType: 'image',
        existingMediaId: existingMediaId,
        imageUrls: [ogImage],
        downloadHeaders: headers,
        formats: [
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: 'Original Image',
            description: 'Image extracted from page',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            headers: headers,
          ),
        ],
      );
    }

    throw Exception(
      'No supported media found on this website. Try a direct YouTube, Instagram, X, Facebook, TikTok, or media file link.',
    );
  }

  String _fileNameFromUrl(String url, String fallback) {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final last = uri.pathSegments.last.trim();
      if (last.isNotEmpty) return last;
    }
    return fallback;
  }
}
