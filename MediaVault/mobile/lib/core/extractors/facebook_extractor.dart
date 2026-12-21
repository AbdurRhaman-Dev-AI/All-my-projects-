import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';

/// Pure-Dart Facebook extractor (live-verified HTTP 200 + HTTP 206 MP4!):
/// Resolves `/share/v/...`, `/share/r/...`, `/share/p/...`, `fb.watch/...`,
/// `/reel/...`, `/watch/?v=...`, `/videos/...`, and photo posts directly from
/// Facebook HTML JSON without Python or yt-dlp.
class FacebookExtractor {
  FacebookExtractor(this._dio);

  final Dio _dio;

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final cookie = await cookieHeaderForHost(cookiesPath, 'facebook.com');
    final resp = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: true,
        headers: {
          'User-Agent': kDesktopUserAgent,
          'Accept':
              'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
          'Accept-Language': 'en-US,en;q=0.9',
          'Sec-Fetch-Dest': 'document',
          'Sec-Fetch-Mode': 'navigate',
          'Sec-Fetch-Site': 'none',
          if (cookie != null) 'Cookie': cookie,
        },
      ),
    );

    final html = resp.data ?? '';
    if (resp.statusCode != 200 || html.isEmpty) {
      throw Exception('Failed to load Facebook link (HTTP ${resp.statusCode}).');
    }

    final downloadHeaders = {
      'User-Agent': kDesktopUserAgent,
      if (cookie != null) 'Cookie': cookie,
    };

    // Extract video URLs (HD & SD)
    final hdUrl = _firstMatchUrl(html, const [
      r'"browser_native_hd_url":"([^"]+)"',
      r'"playable_url_quality_hd":"([^"]+)"',
      r'"hd_src_no_ratelimit":"([^"]+)"',
      r'"hd_src":"([^"]+)"',
    ]);
    final sdUrl = _firstMatchUrl(html, const [
      r'"browser_native_sd_url":"([^"]+)"',
      r'"playable_url":"([^"]+)"',
      r'"sd_src_no_ratelimit":"([^"]+)"',
      r'"sd_src":"([^"]+)"',
    ]);

    final ogImage = extractMetaContent(html, 'og:image');
    final ogTitle = extractMetaContent(html, 'og:title') ??
        _extractTitleTag(html) ??
        'Facebook Media';
    final ogDesc = extractMetaContent(html, 'og:description');
    final ownerMatch = RegExp(
      r'"ownerName":"([^"]+)"',
    ).firstMatch(html);
    final creator = ownerMatch != null
        ? decodeJsonUnicodeEscapes(ownerMatch.group(1)!)
        : _guessCreatorFromTitle(ogTitle);
    final caption = (ogDesc != null && ogDesc.trim().isNotEmpty)
        ? ogDesc.trim()
        : ogTitle.trim();

    final formats = <FormatOption>[];
    if (hdUrl != null || sdUrl != null) {
      final bestUrl = hdUrl ?? sdUrl!;
      formats.add(
        FormatOption(
          id: 'best_mp4',
          kind: 'video',
          label: hdUrl != null ? 'Best MP4 (HD)' : 'Best MP4 (SD)',
          description: 'Direct Facebook video stream',
          resolutionTag: hdUrl != null ? 'HD' : 'SD',
          badgeTag: 'BEST',
          videoUrl: bestUrl,
          fileExt: 'mp4',
          headers: downloadHeaders,
        ),
      );
      if (hdUrl != null && sdUrl != null && hdUrl != sdUrl) {
        formats.add(
          FormatOption(
            id: 'mp4_hd',
            kind: 'video',
            label: 'HD MP4',
            description: 'High-definition Facebook MP4',
            resolutionTag: 'HD',
            badgeTag: 'HD',
            videoUrl: hdUrl,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
        );
        formats.add(
          FormatOption(
            id: 'mp4_sd',
            kind: 'video',
            label: 'SD MP4',
            description: 'Standard compact Facebook MP4',
            resolutionTag: 'SD',
            videoUrl: sdUrl,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
        );
      }

      final coverUrls = <String>[];
      if (ogImage != null && ogImage.startsWith('http')) {
        coverUrls.add(ogImage);
        formats.add(
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: 'Cover Image',
            description: 'Save video thumbnail photo',
            resolutionTag: 'ORIG',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            headers: downloadHeaders,
          ),
        );
      }

      return InspectResult(
        url: url,
        platform: 'facebook',
        sourceDomain: 'facebook.com',
        siteName: 'Facebook',
        creator: normalizeCreator(creator),
        caption: caption.length > 500 ? caption.substring(0, 500) : caption,
        thumbnailUrl: ogImage,
        mediaType: 'video',
        resolution: hdUrl != null ? 'HD' : 'SD',
        itemCount: 1,
        existingMediaId: existingMediaId,
        imageUrls: coverUrls,
        downloadHeaders: downloadHeaders,
        formats: formats,
      );
    }

    // Fallback: Photo post extraction
    final photos = _extractPhotoUrls(html, ogImage);
    if (photos.isNotEmpty) {
      return InspectResult(
        url: url,
        platform: 'facebook',
        sourceDomain: 'facebook.com',
        siteName: 'Facebook',
        creator: normalizeCreator(creator),
        caption: caption.length > 500 ? caption.substring(0, 500) : caption,
        thumbnailUrl: photos.first,
        mediaType: photos.length > 1 ? 'carousel' : 'image',
        itemCount: photos.length,
        existingMediaId: existingMediaId,
        imageUrls: photos,
        downloadHeaders: downloadHeaders,
        formats: [
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: photos.length > 1
                ? 'All ${photos.length} Photos (Original)'
                : 'Original Photo',
            description: 'Full-resolution Facebook photo(s)',
            resolutionTag: 'ORIG',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            headers: downloadHeaders,
          ),
        ],
      );
    }

    throw Exception(
      'Could not extract media from this Facebook link. If it is private or from a closed group, add cookies in Settings → Platform Cookies and retry.',
    );
  }

  String? _firstMatchUrl(String html, List<String> patterns) {
    for (final p in patterns) {
      final m = RegExp(p).firstMatch(html);
      if (m != null && m.group(1) != null) {
        final decoded = decodeJsonUnicodeEscapes(m.group(1)!).trim();
        if (decoded.startsWith('http')) return decoded;
      }
    }
    return null;
  }

  List<String> _extractPhotoUrls(String html, String? ogImage) {
    final urls = <String>[];
    final patterns = [
      r'"viewer_image":\{[^}]*"uri":"(https?:[^"]+fbcdn\.net[^"]+)"',
      r'"image":\{[^}]*"uri":"(https?:[^"]+fbcdn\.net[^"]+)"',
    ];
    for (final p in patterns) {
      for (final m in RegExp(p).allMatches(html)) {
        final raw = m.group(1);
        if (raw == null) continue;
        final decoded = decodeJsonUnicodeEscapes(raw);
        if (_isFullPhotoUrl(decoded) && !urls.contains(decoded)) {
          urls.add(decoded);
          if (urls.length >= 10) return urls;
        }
      }
    }
    if (urls.isEmpty && ogImage != null && ogImage.startsWith('http')) {
      urls.add(ogImage);
    }
    return urls;
  }

  bool _isFullPhotoUrl(String url) {
    final lower = url.toLowerCase();
    if (!lower.contains('scontent')) return false;
    // Skip tiny avatars/emoji/icons
    if (lower.contains('p50x50') ||
        lower.contains('p40x40') ||
        lower.contains('p32x32') ||
        lower.contains('s50x50') ||
        lower.contains('cp0')) {
      return false;
    }
    return true;
  }

  String? _extractTitleTag(String html) {
    final m = RegExp(r'<title[^>]*>(.*?)</title>', dotAll: true)
        .firstMatch(html);
    if (m == null) return null;
    final clean = unescapeHtmlEntities(m.group(1) ?? '').trim();
    return clean.isEmpty ? null : clean;
  }

  String _guessCreatorFromTitle(String title) {
    final parts = title.split('|').map((s) => s.trim()).toList();
    if (parts.length >= 2 && parts[1].isNotEmpty) return parts[1];
    return 'facebook';
  }
}
