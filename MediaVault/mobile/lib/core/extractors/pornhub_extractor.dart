import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';

/// Pure-Dart Pornhub extractor supporting `pornhub.com`, `pornhub.org`,
/// regional/mobile subdomains (`rt.pornhub.com`, `m.pornhub.com`, etc.),
/// `/view_video.php?viewkey=<id>`, and `/embed/<id>`.
///
/// Parses embedded `flashvars_<id>` JSON (`mediaDefinitions`) and resolves
/// `/video/get_media` JSON endpoints into direct MP4 streams (with HLS `.m3u8`
/// fallback), plus audio-only extraction and cover image download.
class PornhubExtractor {
  PornhubExtractor(this._dio);

  final Dio _dio;

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final uri = Uri.tryParse(url.trim());
    final viewkey = _extractViewKey(url, uri);
    final pageUrl = viewkey != null
        ? 'https://www.pornhub.com/view_video.php?viewkey=$viewkey'
        : url.trim();

    final host = (uri?.host ?? 'www.pornhub.com').toLowerCase();
    final userCookie = await cookieHeaderForHost(cookiesPath, host) ??
        await cookieHeaderForHost(cookiesPath, 'pornhub.com');

    final cookieMap = <String, String>{
      'accessAgeDisclaimerPH': '1',
      'platform': 'pc',
    };
    _mergeCookieHeader(cookieMap, userCookie);

    final requestCookie = _formatCookieHeader(cookieMap);
    final pageHeaders = <String, String>{
      'User-Agent': kDesktopUserAgent,
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'en-US,en;q=0.9',
      'Referer': 'https://www.pornhub.com/',
      if (requestCookie != null) 'Cookie': requestCookie,
    };

    final resp = await _dio.get<String>(
      pageUrl,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: true,
        headers: pageHeaders,
      ),
    );
    final html = resp.data ?? '';
    final status = resp.statusCode ?? 0;
    if (status == 404) {
      throw Exception(
        'This Pornhub video could not be found (HTTP 404). It may have been removed.',
      );
    }
    if (status != 200 || html.isEmpty) {
      throw Exception('Could not load Pornhub page (HTTP $status).');
    }

    // Capture Set-Cookie values for follow-up /video/get_media JSON calls.
    final setCookies = resp.headers['set-cookie'];
    if (setCookies != null) {
      for (final sc in setCookies) {
        final pair = sc.split(';').first.trim();
        final eq = pair.indexOf('=');
        if (eq > 0) {
          final k = pair.substring(0, eq).trim();
          final v = pair.substring(eq + 1).trim();
          if (k.isNotEmpty) cookieMap[k] = v;
        }
      }
    }
    final mergedCookie = _formatCookieHeader(cookieMap);
    final downloadHeaders = <String, String>{
      'User-Agent': kDesktopUserAgent,
      'Referer': 'https://www.pornhub.com/',
      if (mergedCookie != null) 'Cookie': mergedCookie,
    };

    // Parse flashvars_<digits> JSON object
    Map<String, dynamic>? flashvars;
    final fvMatch = RegExp(r'var\s+flashvars_\d+\s*=').firstMatch(html);
    if (fvMatch != null) {
      final rawJson = extractBalancedJsonAfter(html, fvMatch.group(0)!);
      if (rawJson != null) {
        try {
          final decoded = jsonDecode(rawJson);
          if (decoded is Map) {
            flashvars = Map<String, dynamic>.from(decoded);
          }
        } catch (_) {}
      }
    }

    // Metadata
    String? title = flashvars?['video_title']?.toString().trim();
    if (title == null || title.isEmpty) {
      title = extractMetaContent(html, 'og:title');
    }
    if (title == null || title.isEmpty) {
      final titleTag =
          RegExp(r'<title[^>]*>(.*?)</title>', dotAll: true, caseSensitive: false)
              .firstMatch(html)
              ?.group(1);
      if (titleTag != null) {
        title = unescapeHtmlEntities(titleTag)
            .replaceAll(RegExp(r'\s*[-|]\s*Pornhub(\.com|\.org)?\s*$', caseSensitive: false), '')
            .trim();
      }
    }
    title = (title != null && title.isNotEmpty) ? unescapeHtmlEntities(title) : 'Pornhub Video';

    String? thumbnailUrl = flashvars?['image_url']?.toString().trim();
    if (thumbnailUrl == null || !thumbnailUrl.startsWith('http')) {
      thumbnailUrl = extractMetaContent(html, 'og:image');
    }
    if (thumbnailUrl != null && thumbnailUrl.startsWith('//')) {
      thumbnailUrl = 'https:$thumbnailUrl';
    }

    int? durationSec;
    final rawDur = flashvars?['video_duration'];
    if (rawDur is num) {
      durationSec = rawDur.round();
    } else if (rawDur != null) {
      durationSec = int.tryParse(rawDur.toString());
    }

    String? creator = extractMetaContent(html, 'author');
    if (creator == null || creator.isEmpty) {
      final uploaderMatch = RegExp(
        r'class="usernameBadgesWrapper"[^>]*>.*?<a[^>]*>([^<]+)</a>',
        dotAll: true,
        caseSensitive: false,
      ).firstMatch(html);
      if (uploaderMatch != null) {
        creator = unescapeHtmlEntities(uploaderMatch.group(1) ?? '').trim();
      }
    }
    final normalizedCreator =
        (creator != null && creator.isNotEmpty) ? normalizeCreator(creator) : '@pornhub';

    // Collect streams from mediaDefinitions + qualityItems fallback
    final mp4ByQuality = <int, String>{};
    final hlsByQuality = <int, String>{};
    final pendingJsonEndpoints = <String>{};

    void recordStream(dynamic entry) {
      if (entry is! Map) return;
      final fmt = (entry['format']?.toString() ?? '').toLowerCase().trim();
      final rawUrl = decodeJsonUnicodeEscapes(
        (entry['videoUrl'] ?? entry['url'] ?? '').toString().trim(),
      );
      if (rawUrl.isEmpty) return;

      final fullUrl = rawUrl.startsWith('//')
          ? 'https:$rawUrl'
          : (rawUrl.startsWith('/') ? 'https://www.pornhub.com$rawUrl' : rawUrl);
      if (!fullUrl.startsWith('http')) return;

      final lowerUrl = fullUrl.toLowerCase();
      if (lowerUrl.contains('/video/get_media')) {
        pendingJsonEndpoints.add(fullUrl);
        return;
      }

      final q = _parseQuality(entry['quality']);
      final isHls = fmt == 'hls' || lowerUrl.contains('.m3u8');
      if (isHls) {
        if (q != null && q > 0) {
          hlsByQuality.putIfAbsent(q, () => fullUrl);
        } else {
          hlsByQuality.putIfAbsent(0, () => fullUrl);
        }
      } else if (fmt == 'mp4' || lowerUrl.contains('.mp4')) {
        if (q != null && q > 0) {
          mp4ByQuality.putIfAbsent(q, () => fullUrl);
        } else {
          mp4ByQuality.putIfAbsent(0, () => fullUrl);
        }
      }
    }

    final mediaDefs = flashvars?['mediaDefinitions'];
    if (mediaDefs is List) {
      for (final def in mediaDefs) {
        recordStream(def);
      }
    }

    // Fallback: var qualityItems_<digits> = [...]
    final qiMatch = RegExp(r'var\s+qualityItems_\d+\s*=\s*(\[.*?\]);', dotAll: true)
        .firstMatch(html);
    if (qiMatch != null) {
      try {
        final decoded = jsonDecode(qiMatch.group(1)!);
        if (decoded is List) {
          for (final item in decoded) {
            recordStream(item);
          }
        }
      } catch (_) {}
    }

    // Resolve /video/get_media JSON endpoints if present
    for (final endpoint in pendingJsonEndpoints) {
      try {
        final mediaResp = await _dio.get<dynamic>(
          endpoint,
          options: Options(
            responseType: ResponseType.json,
            headers: {
              ...downloadHeaders,
              'Accept': 'application/json, text/plain, */*',
            },
          ),
        );
        final data = mediaResp.data;
        dynamic parsed = data;
        if (data is String && data.trim().isNotEmpty) {
          parsed = jsonDecode(data);
        }
        if (parsed is List) {
          for (final item in parsed) {
            recordStream(item);
          }
        }
      } catch (_) {}
    }

    // Prefer direct MP4 streams; fall back to HLS .m3u8 if no MP4 exists
    final useMp4 = mp4ByQuality.isNotEmpty;
    final selectedMap = useMp4 ? mp4ByQuality : hlsByQuality;
    if (selectedMap.isEmpty) {
      throw Exception(
        'Could not extract video streams from this Pornhub link. The video may be removed, region-restricted, or require cookies.',
      );
    }

    final sortedQualities = selectedMap.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    final bestQ = sortedQualities.first;
    final bestUrl = selectedMap[bestQ]!;
    final bestWidth = bestQ > 0 ? (bestQ * 16 / 9).round() : null;
    final bestHeight = bestQ > 0 ? bestQ : null;
    final bestTag = bestQ > 0 ? '${bestQ}p' : 'HD';

    final formats = <FormatOption>[
      FormatOption(
        id: 'best_mp4',
        kind: 'video',
        label: 'Best MP4 ($bestTag)',
        description: useMp4
            ? 'Direct MP4 · highest available quality'
            : 'HLS stream · highest available quality',
        resolutionTag: bestTag,
        badgeTag: 'BEST',
        videoUrl: bestUrl,
        fileExt: 'mp4',
        width: bestWidth,
        height: bestHeight,
        headers: downloadHeaders,
      ),
    ];

    for (final q in sortedQualities) {
      final streamUrl = selectedMap[q]!;
      final qLabel = q > 0 ? '${q}p' : 'Auto';
      final w = q > 0 ? (q * 16 / 9).round() : null;
      final h = q > 0 ? q : null;
      formats.add(
        FormatOption(
          id: q > 0 ? 'mp4_${q}p' : 'mp4_hd',
          kind: 'video',
          label: useMp4 ? 'MP4 $qLabel' : 'Stream $qLabel',
          description: useMp4 ? 'Direct H.264 MP4' : 'Adaptive HLS stream',
          resolutionTag: qLabel,
          videoUrl: streamUrl,
          fileExt: 'mp4',
          width: w,
          height: h,
          headers: downloadHeaders,
        ),
      );
    }

    // Audio-only extraction when we have a direct non-HLS MP4 URL
    if (useMp4) {
      final audioSourceUrl = mp4ByQuality[480] ??
          mp4ByQuality[720] ??
          mp4ByQuality[240] ??
          bestUrl;
      formats.add(
        FormatOption(
          id: 'audio_m4a_hq',
          kind: 'audio',
          label: 'Audio HQ (M4A)',
          description: 'Extracted audio track (AAC M4A)',
          resolutionTag: 'M4A',
          videoUrl: audioSourceUrl,
          fileExt: 'm4a',
          extractAudioOnly: true,
          headers: downloadHeaders,
        ),
      );
    }

    final imageUrls = <String>[];
    if (thumbnailUrl != null && thumbnailUrl.startsWith('http')) {
      imageUrls.add(thumbnailUrl);
      formats.add(
        FormatOption(
          id: 'original_images',
          kind: 'image',
          label: 'Cover Image',
          description: 'Video thumbnail preview (JPG)',
          resolutionTag: 'JPG',
          fileExt: 'jpg',
          customImageUrls: [thumbnailUrl],
          headers: downloadHeaders,
        ),
      );
    }

    return InspectResult(
      url: pageUrl,
      platform: 'pornhub',
      sourceDomain: 'pornhub.com',
      siteName: 'Pornhub',
      creator: normalizedCreator,
      caption: title,
      thumbnailUrl: thumbnailUrl,
      mediaType: 'video',
      duration: durationSec,
      resolution: bestTag,
      existingMediaId: existingMediaId,
      formats: formats,
      imageUrls: imageUrls,
      downloadHeaders: downloadHeaders,
    );
  }

  String? _extractViewKey(String rawUrl, Uri? uri) {
    final qv = uri?.queryParameters['viewkey'];
    if (qv != null && qv.trim().isNotEmpty) return qv.trim();
    final embedMatch = RegExp(r'/embed/([A-Za-z0-9_-]+)').firstMatch(rawUrl);
    if (embedMatch != null) return embedMatch.group(1);
    return null;
  }

  int? _parseQuality(dynamic q) {
    if (q == null) return null;
    if (q is num) return q.toInt();
    if (q is List && q.isNotEmpty) {
      return _parseQuality(q.first);
    }
    final digits = RegExp(r'(\d{3,4})').firstMatch(q.toString())?.group(1);
    return digits != null ? int.tryParse(digits) : null;
  }

  void _mergeCookieHeader(Map<String, String> target, String? header) {
    if (header == null || header.trim().isEmpty) return;
    for (final raw in header.split(';')) {
      final pair = raw.trim();
      final eq = pair.indexOf('=');
      if (eq > 0) {
        final k = pair.substring(0, eq).trim();
        final v = pair.substring(eq + 1).trim();
        if (k.isNotEmpty) target[k] = v;
      }
    }
  }

  String? _formatCookieHeader(Map<String, String> cookies) {
    if (cookies.isEmpty) return null;
    return cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }
}
