import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';

/// Pure-Dart Facebook extractor supporting `/share/v/...`, `/share/r/...`,
/// `/share/p/...`, `fb.watch/...`, `/reel/...`, `/watch/?v=...`, `/videos/...`,
/// and photo posts. Parses embedded DASH manifests for multi-resolution video
/// + separate AAC audio streams whenever Facebook exposes them.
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

    // Extract progressive video URLs (HD & SD)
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

    // Extract DASH multi-resolution representations + separate audio URL
    final dash = _parseDashManifest(html);

    final ogImage = extractMetaContent(html, 'og:image');
    final ogTitle = extractMetaContent(html, 'og:title') ??
        _extractTitleTag(html) ??
        'Facebook Media';
    final ogDesc = extractMetaContent(html, 'og:description');
    final ownerMatch = RegExp(r'"ownerName":"([^"]+)"').firstMatch(html);
    final creator = ownerMatch != null
        ? decodeJsonUnicodeEscapes(ownerMatch.group(1)!)
        : _guessCreatorFromTitle(ogTitle);
    final caption = (ogDesc != null && ogDesc.trim().isNotEmpty)
        ? ogDesc.trim()
        : ogTitle.trim();

    final formats = <FormatOption>[];
    final hasVideo = hdUrl != null || sdUrl != null || dash.videos.isNotEmpty;

    if (hasVideo) {
      final bestProgressive = hdUrl ?? sdUrl;
      if (bestProgressive != null) {
        formats.add(
          FormatOption(
            id: 'best_mp4',
            kind: 'video',
            label: hdUrl != null ? 'Best MP4 (HD)' : 'Best MP4 (SD)',
            description: 'Direct Facebook video stream',
            resolutionTag: hdUrl != null ? '720p HD' : '360p SD',
            badgeTag: 'BEST',
            videoUrl: bestProgressive,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
        );
      }

      // Add multi-resolution DASH streams (merged with DASH audio via MediaMuxer)
      final addedHeights = <int>{};
      if (dash.audioUrl != null && dash.videos.isNotEmpty) {
        for (final v in dash.videos) {
          final h = v.height ?? 0;
          if (h > 0 && !addedHeights.add(h)) continue;
          final badge = h >= 1080
              ? 'FHD'
              : h >= 720
                  ? 'HD'
                  : (h > 0 ? '${h}p' : 'MP4');
          final resTag = v.label?.isNotEmpty == true
              ? v.label!
              : (h > 0 ? '${h}p' : 'HD');
          if (formats.isEmpty) {
            formats.add(
              FormatOption(
                id: 'best_mp4',
                kind: 'video',
                label: 'Best MP4 ($resTag)',
                description: 'Facebook HD video + AAC audio',
                resolutionTag: resTag,
                badgeTag: 'BEST',
                width: v.width,
                height: v.height,
                bitrateKbps: v.bitrateKbps,
                videoUrl: v.url,
                audioUrl: dash.audioUrl,
                fileExt: 'mp4',
                headers: downloadHeaders,
              ),
            );
          }
          formats.add(
            FormatOption(
              id: h > 0 ? 'mp4_${h}p' : 'mp4_dash_${addedHeights.length}',
              kind: 'video',
              label: resTag.endsWith('p') ? '$resTag MP4' : '$resTag Video',
              description: 'Facebook video + AAC audio (merged natively)',
              resolutionTag: resTag,
              badgeTag: badge,
              width: v.width,
              height: v.height,
              bitrateKbps: v.bitrateKbps,
              videoUrl: v.url,
              audioUrl: dash.audioUrl,
              fileExt: 'mp4',
              headers: downloadHeaders,
            ),
          );
        }
      }

      if (hdUrl != null && !addedHeights.contains(720)) {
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
      }
      if (sdUrl != null && sdUrl != hdUrl) {
        formats.add(
          FormatOption(
            id: 'mp4_sd',
            kind: 'video',
            label: 'SD MP4',
            description: 'Standard compact Facebook MP4',
            resolutionTag: 'SD',
            badgeTag: 'SD',
            videoUrl: sdUrl,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
        );
      }

      // Audio Only section: prefer direct DASH AAC, otherwise extract from best video
      if (dash.audioUrl != null) {
        formats.add(
          FormatOption(
            id: 'audio_m4a_hq',
            kind: 'audio',
            label: 'Audio Only (M4A)',
            description: 'Direct AAC audio stream from Facebook',
            resolutionTag: dash.audioBitrateKbps != null
                ? '${dash.audioBitrateKbps} kbps'
                : 'M4A',
            badgeTag: 'M4A',
            bitrateKbps: dash.audioBitrateKbps,
            audioUrl: dash.audioUrl,
            fileExt: 'm4a',
            headers: downloadHeaders,
          ),
        );
      } else if (bestProgressive != null) {
        formats.add(
          FormatOption(
            id: 'audio_m4a_hq',
            kind: 'audio',
            label: 'Audio Only (M4A)',
            description: 'Extract AAC audio track from Facebook video',
            resolutionTag: 'M4A',
            badgeTag: 'M4A',
            videoUrl: bestProgressive,
            fileExt: 'm4a',
            extractAudioOnly: true,
            headers: downloadHeaders,
          ),
        );
      }

      // Image section: Cover thumbnail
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
            customImageUrls: coverUrls,
            headers: downloadHeaders,
          ),
        );
      }

      final topRes = formats
          .where((f) => f.kind == 'video')
          .firstOrNull
          ?.resolutionTag ??
          (hdUrl != null ? 'HD' : 'SD');

      return InspectResult(
        url: url,
        platform: 'facebook',
        sourceDomain: 'facebook.com',
        siteName: 'Facebook',
        creator: normalizeCreator(creator),
        caption: caption.length > 500 ? caption.substring(0, 500) : caption,
        thumbnailUrl: ogImage,
        mediaType: 'video',
        resolution: topRes,
        itemCount: 1,
        existingMediaId: existingMediaId,
        imageUrls: coverUrls,
        downloadHeaders: downloadHeaders,
        formats: formats,
      );
    }

    // Fallback: Photo post extraction (no artificial cap)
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
            customImageUrls: photos,
            headers: downloadHeaders,
          ),
        ],
      );
    }

    throw Exception(
      'Could not extract media from this Facebook link. If it is private or from a closed group, add cookies in Settings → Platform Cookies and retry.',
    );
  }

  ({
    List<({String url, int? width, int? height, int? bitrateKbps, String? label})>
        videos,
    String? audioUrl,
    int? audioBitrateKbps,
  }) _parseDashManifest(String html) {
    final videos = <({
      String url,
      int? width,
      int? height,
      int? bitrateKbps,
      String? label,
    })>[];
    String? audioUrl;
    int? audioBitrateKbps;

    try {
      final manifestMatch = RegExp(
        r'"dash_manifest"\s*:\s*"((?:\\.|[^"])+)"',
      ).firstMatch(html);
      if (manifestMatch == null) {
        return (videos: videos, audioUrl: null, audioBitrateKbps: null);
      }
      final xml = unescapeHtmlEntities(
        decodeJsonUnicodeEscapes(manifestMatch.group(1)!),
      );
      final repRegex = RegExp(
        r'<Representation\b([^>]*)>(.*?)</Representation>',
        dotAll: true,
        caseSensitive: false,
      );
      for (final m in repRegex.allMatches(xml)) {
        final attrs = m.group(1) ?? '';
        final body = m.group(2) ?? '';
        final baseMatch = RegExp(
          r'<BaseURL>(.*?)</BaseURL>',
          dotAll: true,
          caseSensitive: false,
        ).firstMatch(body);
        if (baseMatch == null) continue;
        final streamUrl = unescapeHtmlEntities(baseMatch.group(1)!.trim());
        if (!streamUrl.startsWith('http')) continue;

        final mime = RegExp(r'mimeType="([^"]+)"').firstMatch(attrs)?.group(1) ?? '';
        final bw = int.tryParse(
          RegExp(r'bandwidth="(\d+)"').firstMatch(attrs)?.group(1) ?? '',
        );
        final kbps = bw != null ? (bw / 1000).round() : null;

        if (mime.startsWith('audio/')) {
          if (audioUrl == null || (kbps ?? 0) > (audioBitrateKbps ?? 0)) {
            audioUrl = streamUrl;
            audioBitrateKbps = kbps;
          }
        } else if (mime.startsWith('video/')) {
          final w = int.tryParse(
            RegExp(r'width="(\d+)"').firstMatch(attrs)?.group(1) ?? '',
          );
          final h = int.tryParse(
            RegExp(r'height="(\d+)"').firstMatch(attrs)?.group(1) ?? '',
          );
          final label = RegExp(r'FBQualityLabel="([^"]+)"')
              .firstMatch(attrs)
              ?.group(1);
          videos.add((
            url: streamUrl,
            width: w,
            height: h,
            bitrateKbps: kbps,
            label: label,
          ));
        }
      }
      videos.sort((a, b) => (b.height ?? 0).compareTo(a.height ?? 0));
    } catch (_) {}

    return (
      videos: videos,
      audioUrl: audioUrl,
      audioBitrateKbps: audioBitrateKbps,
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
