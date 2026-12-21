import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import '../utils/formatters.dart';
import 'cookie_helper.dart';
import 'facebook_extractor.dart';
import 'instagram_extractor.dart';
import 'pinterest_extractor.dart';
import 'pornhub_extractor.dart';
import 'tiktok_extractor.dart';
import 'twitter_extractor.dart';
import 'youtube_extractor.dart';

/// Unified, zero-Python, ultra-fast pure-Dart media extractor service.
/// Supports YouTube (videos, Shorts, playlists, audio, & Community Post images),
/// Instagram (reels, videos, audio, photos, carousels), Pinterest (`pinterest.com`
/// & `pin.it` videos, audio, images, carousels), X/Twitter (videos, audio, GIFs,
/// photos, carousels), Facebook (share links, reels, DASH multi-res videos, audio,
/// photos), TikTok (HD/SD no-watermark videos, audio, photo slideshows, covers),
/// and generic direct media / OpenGraph URLs.
class MediaExtractorService {
  MediaExtractorService._()
      : _dio = Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 25),
            followRedirects: true,
            maxRedirects: 8,
            validateStatus: (status) => status != null && status < 500,
          ),
        ) {
    _youtube = YoutubeExtractor(_dio);
    _instagram = InstagramExtractor(_dio);
    _pinterest = PinterestExtractor(_dio);
    _pornhub = PornhubExtractor(_dio);
    _twitter = TwitterExtractor(_dio);
    _facebook = FacebookExtractor(_dio);
    _tiktok = TikTokExtractor(_dio);
  }

  static final MediaExtractorService instance = MediaExtractorService._();

  final Dio _dio;
  late final YoutubeExtractor _youtube;
  late final InstagramExtractor _instagram;
  late final PinterestExtractor _pinterest;
  late final PornhubExtractor _pornhub;
  late final TwitterExtractor _twitter;
  late final FacebookExtractor _facebook;
  late final TikTokExtractor _tiktok;

  Dio get dio => _dio;

  bool isYoutubePlaylistUrl(String url) => _youtube.isPlaylistOrMixUrl(url);

  /// Expands any YouTube / YouTube Music playlist or Mix URLs in [inputUrls]
  /// into individual video URLs (deduplicated, preserving order).
  Future<({String title, List<String> urls})> expandBatchUrls(
    List<String> inputUrls, {
    int playlistLimit = 20,
    String? cookiesPath,
  }) async {
    final expanded = <String>[];
    String? firstTitle;
    final seen = <String>{};

    void addUrl(String u) {
      final trimmed = u.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        expanded.add(trimmed);
      }
    }

    for (final raw in inputUrls) {
      final u = raw.trim();
      if (u.isEmpty) continue;
      if (_youtube.isPlaylistOrMixUrl(u)) {
        final pl = await _youtube.extractPlaylistVideos(
          u,
          maxItems: playlistLimit,
          cookiesPath: cookiesPath,
        );
        if (pl != null && pl.videoUrls.isNotEmpty) {
          firstTitle ??= pl.title;
          for (final vidUrl in pl.videoUrls) {
            addUrl(vidUrl);
          }
        } else {
          // Fall back to the raw URL so single-video watch?v=...&list=... still works
          addUrl(u);
        }
      } else {
        addUrl(u);
      }
    }

    return (
      title: firstTitle ?? 'Batch Download',
      urls: expanded,
    );
  }

  Future<InspectResult> inspect(
    String rawUrl, {
    String? cookiesPath,
    String? existingMediaId,
    bool probeSizes = true,
  }) async {
    final url = rawUrl.trim();
    final uri = Uri.tryParse(url);
    final host = (uri?.host ?? '').toLowerCase();

    InspectResult result;
    if (host.contains('youtube.com') ||
        host.contains('youtu.be') ||
        host.contains('m.youtube.com') ||
        host.contains('music.youtube.com')) {
      result = await _youtube.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else if (host.contains('instagram.com') || host.contains('instagr.am')) {
      result = await _instagram.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else if (host.contains('pinterest.') ||
        host == 'pin.it' ||
        host.endsWith('.pin.it')) {
      result = await _pinterest.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else if (host.contains('twitter.com') ||
        host.contains('x.com') ||
        host == 't.co' ||
        host.contains('vxtwitter.com') ||
        host.contains('fxtwitter.com') ||
        host.contains('fixvx.com')) {
      result = await _twitter.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else if (host.contains('facebook.com') ||
        host.contains('fb.watch') ||
        host.contains('fb.com') ||
        host.contains('m.facebook.com')) {
      result = await _facebook.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else if (host.contains('tiktok.com')) {
      result = await _tiktok.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else if (host.contains('pornhub.')) {
      result = await _pornhub.inspect(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    } else {
      result = await _inspectGenericUrl(
        url,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    return probeSizes ? _enrichFormatMetadata(result) : result;
  }

  /// Resolves real file sizes via fast parallel HEAD (+ Range 0-0 fallback) so
  /// video, audio, and image formats show accurate sizes instead of "Auto size".
  Future<InspectResult> _enrichFormatMetadata(InspectResult result) async {
    final urlsToProbe = <String>{};
    for (final f in result.formats) {
      if (f.estimatedSizeBytes != null && f.estimatedSizeBytes! > 0) continue;
      if (f.kind == 'image') {
        final imgs = f.customImageUrls ?? result.imageUrls;
        for (final u in imgs) {
          if (u.startsWith('http')) urlsToProbe.add(u);
        }
      } else if (f.kind == 'audio') {
        if (!f.extractAudioOnly &&
            f.audioUrl != null &&
            f.audioUrl!.startsWith('http')) {
          urlsToProbe.add(f.audioUrl!);
        }
      } else {
        if (f.videoUrl != null &&
            f.videoUrl!.startsWith('http') &&
            !f.videoUrl!.toLowerCase().contains('.m3u8')) {
          urlsToProbe.add(f.videoUrl!);
        }
        if (f.audioUrl != null &&
            f.audioUrl!.startsWith('http') &&
            !f.audioUrl!.toLowerCase().contains('.m3u8')) {
          urlsToProbe.add(f.audioUrl!);
        }
      }
    }

    final sizeCache = <String, int>{};
    if (urlsToProbe.isNotEmpty) {
      await Future.wait(
        urlsToProbe.map((u) async {
          final bytes = await _probeContentLength(u, result.downloadHeaders);
          if (bytes != null && bytes > 0) {
            sizeCache[u] = bytes;
          }
        }),
      );
    }

    final enriched = <FormatOption>[];
    for (final f in result.formats) {
      if (f.estimatedSizeBytes != null && f.estimatedSizeBytes! > 0) {
        enriched.add(
          f.estimatedSizeLabel != null
              ? f
              : f.copyWith(
                  estimatedSizeLabel: formatBytes(f.estimatedSizeBytes),
                ),
        );
        continue;
      }

      int? computedBytes;
      bool isEstimate = false;

      if (f.kind == 'image') {
        final imgs = f.customImageUrls ?? result.imageUrls;
        var sum = 0;
        var found = 0;
        for (final u in imgs) {
          final b = sizeCache[u];
          if (b != null && b > 0) {
            sum += b;
            found++;
          }
        }
        if (found > 0) {
          computedBytes = sum;
          isEstimate = found < imgs.length;
        }
      } else if (f.kind == 'audio') {
        if (!f.extractAudioOnly && f.audioUrl != null) {
          computedBytes = sizeCache[f.audioUrl!];
        } else if (result.duration != null && result.duration! > 0) {
          // Estimate ~128 kbps AAC audio track size
          computedBytes = (result.duration! * 16 * 1024);
          isEstimate = true;
        }
      } else {
        final v = f.videoUrl != null ? sizeCache[f.videoUrl!] : null;
        final a = f.audioUrl != null ? sizeCache[f.audioUrl!] : null;
        if (v != null && a != null) {
          computedBytes = v + a;
        } else if (v != null) {
          computedBytes = v;
        }
      }

      if (computedBytes != null && computedBytes > 0) {
        enriched.add(
          f.copyWith(
            estimatedSizeBytes: computedBytes,
            estimatedSizeLabel:
                '${isEstimate ? '~' : ''}${formatBytes(computedBytes)}',
          ),
        );
      } else {
        enriched.add(f);
      }
    }

    return result.copyWith(formats: enriched);
  }

  Future<int?> _probeContentLength(
    String url,
    Map<String, String> defaultHeaders,
  ) async {
    final clenParam = Uri.tryParse(url)?.queryParameters['clen'];
    final fromParam = int.tryParse(clenParam ?? '');
    if (fromParam != null && fromParam > 0) return fromParam;

    final headers = {
      'User-Agent': kDesktopUserAgent,
      ...defaultHeaders,
    };

    try {
      final head = await _dio.head<void>(
        url,
        options: Options(
          headers: headers,
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          followRedirects: true,
        ),
      );
      final len = int.tryParse(head.headers.value('content-length') ?? '');
      if (len != null && len > 0) return len;
    } catch (_) {}

    try {
      final resp = await _dio.get<ResponseBody>(
        url,
        options: Options(
          responseType: ResponseType.stream,
          headers: {...headers, 'Range': 'bytes=0-0'},
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          followRedirects: true,
        ),
      );
      await resp.data?.stream.take(1).drain<void>();
      final cr = resp.headers.value('content-range');
      if (cr != null) {
        final m = RegExp(r'/(\d+)$').firstMatch(cr.trim());
        final total = int.tryParse(m?.group(1) ?? '');
        if (total != null && total > 0) return total;
      }
      final cl = int.tryParse(resp.headers.value('content-length') ?? '');
      if (cl != null && cl > 1) return cl;
    } catch (_) {}
    return null;
  }

  FormatOption selectFormat(InspectResult result, String requestedFormatId) {
    final formats = result.formats;
    if (formats.isEmpty) {
      throw Exception('No downloadable format available for this link.');
    }

    for (final f in formats) {
      if (f.id == requestedFormatId) return f;
    }

    if (requestedFormatId.startsWith('audio_')) {
      final audio = formats.where((f) => f.kind == 'audio').toList();
      if (audio.isNotEmpty) return audio.first;
    }

    if (requestedFormatId == 'original_images') {
      final imgs = formats.where((f) => f.kind == 'image').toList();
      if (imgs.isNotEmpty) return imgs.first;
    }

    final resMatch = RegExp(r'^mp4_(\d+)p$').firstMatch(requestedFormatId);
    if (resMatch != null) {
      final targetH = int.tryParse(resMatch.group(1)!) ?? 1080;
      final videos = formats.where((f) => f.kind == 'video').toList();
      FormatOption? bestUnder;
      int bestH = -1;
      for (final v in videos) {
        final vm = RegExp(r'^mp4_(\d+)p$').firstMatch(v.id);
        final vh = vm != null ? int.tryParse(vm.group(1)!) : v.height;
        if (vh != null && vh <= targetH && vh > bestH) {
          bestH = vh;
          bestUnder = v;
        }
      }
      if (bestUnder != null) return bestUnder;
      if (videos.isNotEmpty) return videos.first;
    }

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
              estimatedSizeLabel: len != null ? formatBytes(len) : null,
              videoUrl: finalUrl,
              fileExt: ext,
              headers: headers,
            ),
            FormatOption(
              id: 'audio_m4a_hq',
              kind: 'audio',
              label: 'Audio Only (M4A)',
              description: 'Extract audio track from video',
              badgeTag: 'M4A',
              videoUrl: finalUrl,
              fileExt: 'm4a',
              extractAudioOnly: true,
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
              estimatedSizeLabel: len != null ? formatBytes(len) : null,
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
              estimatedSizeLabel: len != null ? formatBytes(len) : null,
              fileExt: ext,
              customImageUrls: [finalUrl],
              headers: headers,
            ),
          ],
        );
      }
    } catch (_) {}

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
      final formats = <FormatOption>[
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
        FormatOption(
          id: 'audio_m4a_hq',
          kind: 'audio',
          label: 'Audio Only (M4A)',
          description: 'Extract audio track from video',
          badgeTag: 'M4A',
          videoUrl: foundVideo,
          fileExt: 'm4a',
          extractAudioOnly: true,
          headers: headers,
        ),
      ];
      final imgs = (ogImage != null && ogImage.startsWith('http'))
          ? [ogImage]
          : const <String>[];
      if (imgs.isNotEmpty) {
        formats.add(
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: 'Cover Image',
            description: 'Image extracted from page',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            customImageUrls: imgs,
            headers: headers,
          ),
        );
      }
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
        imageUrls: imgs,
        downloadHeaders: headers,
        formats: formats,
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
            customImageUrls: [ogImage],
            headers: headers,
          ),
        ],
      );
    }

    throw Exception(
      'No supported media found on this website. Try a direct YouTube, Instagram, Pinterest, X, Facebook, TikTok, or media file link.',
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
