import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';

/// Pure-Dart Instagram extractor (zero login required for public posts/reels/carousels):
/// 1. Primary: `embed/captioned/` with crawler UA -> parses `contextJSON.gql_data.shortcode_media`
/// 2. Fallback: `kkinstagram.com` direct MP4 stream or `og:video`/`og:image`
/// 3. Optional authenticated fallback if user configured `cookies.txt`
class InstagramExtractor {
  InstagramExtractor(this._dio);

  final Dio _dio;

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    var targetUrl = url;
    var shortcode = _extractShortcode(targetUrl);

    // Follow redirects for instagr.am or /share/ links
    if (shortcode == null) {
      final resp = await _dio.get<String>(
        targetUrl,
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: true,
          headers: const {'User-Agent': kDesktopUserAgent},
        ),
      );
      targetUrl = resp.realUri.toString();
      shortcode = _extractShortcode(targetUrl);
    }

    if (shortcode == null) {
      throw Exception(
        'Could not find an Instagram post or reel shortcode in this URL.',
      );
    }

    // Stage 1: Embed captioned JSON (live-verified HTTP 200 + HTTP 206 MP4/JPG!)
    final embedResult = await _tryEmbedCaptioned(
      url,
      shortcode,
      existingMediaId: existingMediaId,
    );
    if (embedResult != null) return embedResult;

    // Stage 2: kkinstagram fallback (direct video/mp4 or meta tags)
    final kkResult = await _tryKkInstagram(
      url,
      shortcode,
      existingMediaId: existingMediaId,
    );
    if (kkResult != null) return kkResult;

    // Stage 3: Authenticated HTML fallback when user saved cookies.txt
    final cookie = await cookieHeaderForHost(cookiesPath, 'instagram.com');
    if (cookie != null) {
      final authResult = await _tryAuthenticatedPage(
        url,
        shortcode,
        cookie: cookie,
        existingMediaId: existingMediaId,
      );
      if (authResult != null) return authResult;
    }

    throw Exception(
      'Could not extract this Instagram post. It may be private or require login — add cookies in Settings → Platform Cookies and retry.',
    );
  }

  String? _extractShortcode(String url) {
    final m = RegExp(
      r'/(?:p|reel|reels|tv)/([A-Za-z0-9_-]+)',
    ).firstMatch(url);
    return m?.group(1);
  }

  Future<InspectResult?> _tryEmbedCaptioned(
    String originalUrl,
    String shortcode, {
    String? existingMediaId,
  }) async {
    try {
      final resp = await _dio.get<String>(
        'https://www.instagram.com/p/$shortcode/embed/captioned/',
        options: Options(
          responseType: ResponseType.plain,
          headers: const {'User-Agent': kDiscordBotUserAgent},
        ),
      );
      final html = resp.data ?? '';
      if (resp.statusCode != 200 || html.isEmpty) return null;

      final match =
          RegExp(r'"contextJSON":"((?:\\.|[^"])+)"').firstMatch(html);
      if (match == null) return null;

      final unescaped = jsonDecode('"${match.group(1)!}"') as String;
      final ctxObj = jsonDecode(unescaped) as Map<String, dynamic>;
      final gqlData = ctxObj['gql_data'] as Map<String, dynamic>? ?? const {};
      final media = gqlData['shortcode_media'] as Map<String, dynamic>? ??
          ((ctxObj['context'] as Map<String, dynamic>?)?['media']
              as Map<String, dynamic>?);
      if (media == null) return null;

      final owner = media['owner'] as Map<String, dynamic>? ?? const {};
      final username = owner['username']?.toString() ?? 'instagram';
      final captionEdges =
          ((media['edge_media_to_caption'] as Map?)?['edges'] as List?) ??
              const [];
      String caption = 'Instagram Post';
      if (captionEdges.isNotEmpty && captionEdges.first is Map) {
        final text = ((captionEdges.first as Map)['node'] as Map?)?['text'];
        if (text is String && text.trim().isNotEmpty) {
          caption = text.trim();
        }
      }
      final dims = media['dimensions'] as Map<String, dynamic>?;
      final w = (dims?['width'] as num?)?.toInt();
      final h = (dims?['height'] as num?)?.toInt();
      final resLabel = (w != null && h != null && w > 0 && h > 0)
          ? '${w}x$h'
          : null;
      final duration = (media['video_duration'] as num?)?.round();
      final displayUrl = media['display_url']?.toString();
      final downloadHeaders = const {'User-Agent': kDesktopUserAgent};

      // Check carousel / sidecar
      final sidecarEdges =
          ((media['edge_sidecar_to_children'] as Map?)?['edges'] as List?) ??
              const [];
      if (sidecarEdges.isNotEmpty) {
        final imgUrls = <String>[];
        final videoUrls = <String>[];
        for (final edge in sidecarEdges) {
          if (edge is! Map || edge['node'] is! Map) continue;
          final node = edge['node'] as Map<String, dynamic>;
          final vUrl = node['video_url']?.toString();
          final dUrl = node['display_url']?.toString();
          if (node['is_video'] == true && vUrl != null && vUrl.isNotEmpty) {
            videoUrls.add(vUrl);
          } else if (dUrl != null && dUrl.isNotEmpty) {
            imgUrls.add(dUrl);
          }
        }

        final formats = <FormatOption>[];
        for (var i = 0; i < videoUrls.length; i++) {
          formats.add(
            FormatOption(
              id: i == 0 ? 'best_mp4' : 'mp4_slide_${i + 1}',
              kind: 'video',
              label: videoUrls.length == 1
                  ? 'Video MP4'
                  : 'Video Slide ${i + 1} (MP4)',
              description: 'Direct Instagram carousel video',
              resolutionTag: resLabel ?? 'HD',
              badgeTag: 'MP4',
              width: w,
              height: h,
              videoUrl: videoUrls[i],
              fileExt: 'mp4',
              headers: downloadHeaders,
            ),
          );
        }
        if (videoUrls.isNotEmpty) {
          formats.add(
            FormatOption(
              id: 'audio_m4a_hq',
              kind: 'audio',
              label: 'Audio Only (M4A)',
              description: 'Extract audio track from Instagram video',
              resolutionTag: 'M4A',
              badgeTag: 'M4A',
              videoUrl: videoUrls.first,
              fileExt: 'm4a',
              extractAudioOnly: true,
              headers: downloadHeaders,
            ),
          );
        }
        if (imgUrls.isNotEmpty) {
          formats.add(
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: imgUrls.length > 1
                  ? 'All ${imgUrls.length} Photos (Original)'
                  : 'Original Photo',
              description: 'Full-resolution Instagram image(s)',
              resolutionTag: resLabel ?? 'ORIG',
              badgeTag: 'JPG',
              width: w,
              height: h,
              fileExt: 'jpg',
              customImageUrls: imgUrls,
              headers: downloadHeaders,
            ),
          );
        }

        if (formats.isNotEmpty) {
          return InspectResult(
            url: originalUrl,
            platform: 'instagram',
            sourceDomain: 'instagram.com',
            siteName: 'Instagram',
            creator: normalizeCreator(username),
            caption: caption.length > 500 ? caption.substring(0, 500) : caption,
            thumbnailUrl: displayUrl ?? (imgUrls.isNotEmpty ? imgUrls.first : null),
            mediaType: videoUrls.isNotEmpty && imgUrls.isEmpty
                ? 'video'
                : (imgUrls.length + videoUrls.length > 1 ? 'carousel' : 'image'),
            duration: duration,
            resolution: resLabel,
            itemCount: imgUrls.length + videoUrls.length,
            existingMediaId: existingMediaId,
            imageUrls: imgUrls,
            downloadHeaders: downloadHeaders,
            formats: formats,
          );
        }
      }

      // Single video / reel
      final videoUrl = media['video_url']?.toString();
      if (media['is_video'] == true && videoUrl != null && videoUrl.isNotEmpty) {
        final formats = <FormatOption>[
          FormatOption(
            id: 'best_mp4',
            kind: 'video',
            label: resLabel != null ? 'Best MP4 ($resLabel)' : 'Best MP4',
            description: 'Original Instagram reel / video',
            resolutionTag: resLabel ?? 'HD',
            badgeTag: 'BEST',
            width: w,
            height: h,
            videoUrl: videoUrl,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
          FormatOption(
            id: 'audio_m4a_hq',
            kind: 'audio',
            label: 'Audio Only (M4A)',
            description: 'Extract audio track from Instagram reel / video',
            resolutionTag: 'M4A',
            badgeTag: 'M4A',
            videoUrl: videoUrl,
            fileExt: 'm4a',
            extractAudioOnly: true,
            headers: downloadHeaders,
          ),
        ];
        final coverUrls = <String>[];
        if (displayUrl != null && displayUrl.isNotEmpty) {
          coverUrls.add(displayUrl);
          formats.add(
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: 'Cover Image',
              description: 'Save video thumbnail / cover photo',
              resolutionTag: resLabel ?? 'ORIG',
              badgeTag: 'JPG',
              width: w,
              height: h,
              fileExt: 'jpg',
              customImageUrls: coverUrls,
              headers: downloadHeaders,
            ),
          );
        }
        return InspectResult(
          url: originalUrl,
          platform: 'instagram',
          sourceDomain: 'instagram.com',
          siteName: 'Instagram',
          creator: normalizeCreator(username),
          caption: caption.length > 500 ? caption.substring(0, 500) : caption,
          thumbnailUrl: displayUrl,
          mediaType: 'video',
          duration: duration,
          resolution: resLabel,
          itemCount: 1,
          existingMediaId: existingMediaId,
          imageUrls: coverUrls,
          downloadHeaders: downloadHeaders,
          formats: formats,
        );
      }

      // Single photo
      if (displayUrl != null && displayUrl.isNotEmpty) {
        return InspectResult(
          url: originalUrl,
          platform: 'instagram',
          sourceDomain: 'instagram.com',
          siteName: 'Instagram',
          creator: normalizeCreator(username),
          caption: caption.length > 500 ? caption.substring(0, 500) : caption,
          thumbnailUrl: displayUrl,
          mediaType: 'image',
          resolution: resLabel,
          itemCount: 1,
          existingMediaId: existingMediaId,
          imageUrls: [displayUrl],
          downloadHeaders: downloadHeaders,
          formats: [
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: 'Original Photo',
              description: 'Full-resolution Instagram photo',
              resolutionTag: resLabel ?? 'ORIG',
              badgeTag: 'JPG',
              width: w,
              height: h,
              fileExt: 'jpg',
              customImageUrls: [displayUrl],
              headers: downloadHeaders,
            ),
          ],
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<InspectResult?> _tryKkInstagram(
    String originalUrl,
    String shortcode, {
    String? existingMediaId,
  }) async {
    try {
      final pathKind = originalUrl.contains('/reel') ? 'reel' : 'p';
      final kkUrl = 'https://www.kkinstagram.com/$pathKind/$shortcode/';
      final headResp = await _dio.head<void>(
        kkUrl,
        options: Options(
          followRedirects: true,
          headers: const {'User-Agent': kDiscordBotUserAgent},
        ),
      );
      final ctype =
          (headResp.headers.value('content-type') ?? '').toLowerCase();
      final finalUrl = headResp.realUri.toString();
      if (ctype.startsWith('video/')) {
        final len = int.tryParse(headResp.headers.value('content-length') ?? '');
        return InspectResult(
          url: originalUrl,
          platform: 'instagram',
          sourceDomain: 'instagram.com',
          siteName: 'Instagram',
          creator: '@instagram',
          caption: 'Instagram Video ($shortcode)',
          mediaType: 'video',
          itemCount: 1,
          existingMediaId: existingMediaId,
          downloadHeaders: const {'User-Agent': kDiscordBotUserAgent},
          formats: [
            FormatOption(
              id: 'best_mp4',
              kind: 'video',
              label: 'Best MP4',
              description: 'Direct Instagram video stream',
              resolutionTag: 'HD',
              badgeTag: 'BEST',
              estimatedSizeBytes: len,
              videoUrl: finalUrl,
              fileExt: 'mp4',
              headers: const {'User-Agent': kDiscordBotUserAgent},
            ),
            FormatOption(
              id: 'audio_m4a_hq',
              kind: 'audio',
              label: 'Audio Only (M4A)',
              description: 'Extract audio track from Instagram video',
              resolutionTag: 'M4A',
              badgeTag: 'M4A',
              videoUrl: finalUrl,
              fileExt: 'm4a',
              extractAudioOnly: true,
              headers: const {'User-Agent': kDiscordBotUserAgent},
            ),
          ],
        );
      }
      if (ctype.startsWith('image/')) {
        return InspectResult(
          url: originalUrl,
          platform: 'instagram',
          sourceDomain: 'instagram.com',
          siteName: 'Instagram',
          creator: '@instagram',
          caption: 'Instagram Photo ($shortcode)',
          thumbnailUrl: finalUrl,
          mediaType: 'image',
          itemCount: 1,
          existingMediaId: existingMediaId,
          imageUrls: [finalUrl],
          downloadHeaders: const {'User-Agent': kDiscordBotUserAgent},
          formats: const [
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: 'Original Photo',
              description: 'Full-resolution Instagram photo',
              resolutionTag: 'ORIG',
              badgeTag: 'JPG',
              fileExt: 'jpg',
              headers: {'User-Agent': kDiscordBotUserAgent},
            ),
          ],
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<InspectResult?> _tryAuthenticatedPage(
    String originalUrl,
    String shortcode, {
    required String cookie,
    String? existingMediaId,
  }) async {
    try {
      final resp = await _dio.get<String>(
        'https://www.instagram.com/p/$shortcode/',
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'User-Agent': kDesktopUserAgent,
            'Cookie': cookie,
            'Accept-Language': 'en-US,en;q=0.9',
            'Sec-Fetch-Dest': 'document',
            'Sec-Fetch-Mode': 'navigate',
          },
        ),
      );
      final html = resp.data ?? '';
      if (resp.statusCode != 200 || html.isEmpty) return null;

      final ogVideo = extractMetaContent(html, 'og:video') ??
          extractMetaContent(html, 'og:video:secure_url');
      final ogImage = extractMetaContent(html, 'og:image');
      final ogTitle = extractMetaContent(html, 'og:title') ?? 'Instagram Post';
      final headers = {'User-Agent': kDesktopUserAgent, 'Cookie': cookie};

      final videoMatches = RegExp(
        r'"url":"(https?:\\?/\\?/[^"]+\.mp4[^"]*)"',
      ).allMatches(html);
      final foundVideo = ogVideo ??
          (videoMatches.isNotEmpty
              ? decodeJsonUnicodeEscapes(videoMatches.first.group(1)!)
              : null);

      if (foundVideo != null && foundVideo.startsWith('http')) {
        final coverUrls = ogImage != null ? [ogImage] : const <String>[];
        final formats = <FormatOption>[
          FormatOption(
            id: 'best_mp4',
            kind: 'video',
            label: 'Best MP4',
            description: 'Instagram video',
            resolutionTag: 'HD',
            badgeTag: 'BEST',
            videoUrl: foundVideo,
            fileExt: 'mp4',
            headers: headers,
          ),
          FormatOption(
            id: 'audio_m4a_hq',
            kind: 'audio',
            label: 'Audio Only (M4A)',
            description: 'Extract audio track from Instagram video',
            resolutionTag: 'M4A',
            badgeTag: 'M4A',
            videoUrl: foundVideo,
            fileExt: 'm4a',
            extractAudioOnly: true,
            headers: headers,
          ),
          if (coverUrls.isNotEmpty)
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: 'Cover Image',
              description: 'Save video thumbnail / cover photo',
              resolutionTag: 'ORIG',
              badgeTag: 'JPG',
              fileExt: 'jpg',
              customImageUrls: coverUrls,
              headers: headers,
            ),
        ];
        return InspectResult(
          url: originalUrl,
          platform: 'instagram',
          sourceDomain: 'instagram.com',
          siteName: 'Instagram',
          creator: '@instagram',
          caption: ogTitle,
          thumbnailUrl: ogImage,
          mediaType: 'video',
          existingMediaId: existingMediaId,
          imageUrls: coverUrls,
          downloadHeaders: headers,
          formats: formats,
        );
      }

      if (ogImage != null && ogImage.startsWith('http')) {
        return InspectResult(
          url: originalUrl,
          platform: 'instagram',
          sourceDomain: 'instagram.com',
          siteName: 'Instagram',
          creator: '@instagram',
          caption: ogTitle,
          thumbnailUrl: ogImage,
          mediaType: 'image',
          existingMediaId: existingMediaId,
          imageUrls: [ogImage],
          downloadHeaders: headers,
          formats: [
            FormatOption(
              id: 'original_images',
              kind: 'image',
              label: 'Original Photo',
              description: 'Instagram photo',
              resolutionTag: 'ORIG',
              badgeTag: 'JPG',
              fileExt: 'jpg',
              headers: headers,
            ),
          ],
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}
