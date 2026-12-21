import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';

/// Pure-Dart Pinterest extractor supporting `pinterest.com`, regional domains
/// (`*.pinterest.*`), and `pin.it` short links.
/// Extracts Video Pins (MP4 + HLS fallback), Audio-only extraction from video
/// pins, Story/Idea Pin multi-page carousels, and full-res + scaled Images.
class PinterestExtractor {
  PinterestExtractor(this._dio);

  final Dio _dio;

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final cookie = await cookieHeaderForHost(cookiesPath, 'pinterest.com');
    final pageHeaders = {
      'User-Agent': kDesktopUserAgent,
      'Accept':
          'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'Accept-Language': 'en-US,en;q=0.9',
      if (cookie != null) 'Cookie': cookie,
    };

    final resp = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: true,
        headers: pageHeaders,
      ),
    );
    final html = resp.data ?? '';
    final finalUrl = resp.realUri.toString();
    if (resp.statusCode != 200 || html.isEmpty) {
      throw Exception(
        'Could not load Pinterest link (HTTP ${resp.statusCode}).',
      );
    }

    final downloadHeaders = {
      'User-Agent': kDesktopUserAgent,
      'Referer': 'https://www.pinterest.com/',
    };

    // Collect metadata from JSON blobs + OpenGraph tags
    String? title = extractMetaContent(html, 'og:title');
    String? description = extractMetaContent(html, 'og:description');
    final ogImage = extractMetaContent(html, 'og:image');
    final ogVideo = extractMetaContent(html, 'og:video:secure_url') ??
        extractMetaContent(html, 'og:video');
    String? creator;
    int? durationSec;

    final videoEntries = <({
      String url,
      int? width,
      int? height,
      String? label,
      bool isHls,
    })>[];
    final imageEntries = <({String url, int? width, int? height, String key})>[];
    final carouselImages = <String>[];

    void addVideo(String? rawUrl, int? w, int? h, String? key) {
      if (rawUrl == null || !rawUrl.startsWith('http')) return;
      final isHls = rawUrl.toLowerCase().contains('.m3u8');
      if (videoEntries.any((e) => e.url == rawUrl)) return;
      videoEntries.add((
        url: rawUrl,
        width: (w != null && w > 0) ? w : null,
        height: (h != null && h > 0) ? h : null,
        label: key,
        isHls: isHls,
      ));
    }

    void addImage(String? rawUrl, int? w, int? h, String key) {
      if (rawUrl == null || !rawUrl.startsWith('http')) return;
      if (imageEntries.any((e) => e.url == rawUrl)) return;
      imageEntries.add((
        url: rawUrl,
        width: (w != null && w > 0) ? w : null,
        height: (h != null && h > 0) ? h : null,
        key: key,
      ));
    }

    void parseVideoList(dynamic vList) {
      if (vList is! Map) return;
      for (final entry in vList.entries) {
        final v = entry.value;
        if (v is! Map) continue;
        final vUrl = v['url']?.toString();
        final w = (v['width'] as num?)?.toInt();
        final h = (v['height'] as num?)?.toInt();
        final durMs = (v['duration'] as num?)?.toInt();
        if (durMs != null && durMs > 0 && durationSec == null) {
          durationSec = (durMs / 1000).round();
        }
        addVideo(vUrl, w, h, entry.key.toString());
      }
    }

    void parseImagesMap(dynamic imgs) {
      if (imgs is! Map) return;
      for (final key in const ['orig', '736x', '564x', '474x', '236x']) {
        final obj = imgs[key];
        if (obj is Map) {
          addImage(
            obj['url']?.toString(),
            (obj['width'] as num?)?.toInt(),
            (obj['height'] as num?)?.toInt(),
            key,
          );
        }
      }
    }

    void walk(dynamic node, int depth) {
      if (depth > 18) return;
      if (node is Map) {
        if (creator == null) {
          final pinner = node['pinner'] ?? node['closeup_attribution'];
          if (pinner is Map) {
            final u = pinner['username'] ?? pinner['full_name'];
            if (u is String && u.trim().isNotEmpty) creator = u.trim();
          }
        }
        if ((title == null || title == 'Pinterest') && node['title'] is String) {
          final t = (node['title'] as String).trim();
          if (t.isNotEmpty) title = t;
        }
        if (description == null && node['description'] is String) {
          final d = (node['description'] as String).trim();
          if (d.isNotEmpty) description = d;
        }
        if (node['video_list'] is Map) {
          parseVideoList(node['video_list']);
        }
        if (node['story_pin_data'] is Map) {
          final pages = (node['story_pin_data'] as Map)['pages'];
          if (pages is List) {
            for (final page in pages) {
              if (page is! Map) continue;
              final pageImg = page['image'];
              if (pageImg is Map && pageImg['images'] is Map) {
                final orig = (pageImg['images'] as Map)['orig'];
                if (orig is Map && orig['url'] is String) {
                  final u = orig['url'].toString();
                  if (!carouselImages.contains(u)) carouselImages.add(u);
                }
              }
              final blocks = page['blocks'];
              if (blocks is List) {
                for (final b in blocks) {
                  if (b is! Map) continue;
                  final vid = b['video'];
                  if (vid is Map && vid['video_list'] is Map) {
                    parseVideoList(vid['video_list']);
                  }
                }
              }
            }
          }
        }
        if (node['images'] is Map && imageEntries.isEmpty) {
          final imgs = node['images'] as Map;
          if (imgs.containsKey('orig') || imgs.containsKey('736x')) {
            parseImagesMap(imgs);
          }
        }
        for (final val in node.values) {
          if (val is Map || val is List) {
            walk(val, depth + 1);
          }
        }
      } else if (node is List) {
        for (final item in node) {
          if (item is Map || item is List) {
            walk(item, depth + 1);
          }
        }
      }
    }

    // 1. Parse __PWS_INITIAL_PROPS__
    final pwsMatch = RegExp(
      r'<script[^>]*id="__PWS_INITIAL_PROPS__"[^>]*>(.*?)</script>',
      dotAll: true,
    ).firstMatch(html);
    if (pwsMatch != null) {
      try {
        final decoded = jsonDecode(pwsMatch.group(1)!.trim());
        walk(decoded, 0);
      } catch (_) {}
    }

    // 2. Parse relay response scripts
    for (final m in RegExp(
      r'<script[^>]*data-relay-response="true"[^>]*>(.*?)</script>',
      dotAll: true,
    ).allMatches(html)) {
      try {
        final decoded = jsonDecode(m.group(1)!.trim());
        walk(decoded, 0);
      } catch (_) {}
    }

    // 3. Fallback regex scan for pinimg MP4 / M3U8 URLs inside raw HTML
    if (videoEntries.isEmpty) {
      if (ogVideo != null && ogVideo.startsWith('http')) {
        addVideo(ogVideo, null, null, 'OG');
      }
      for (final m in RegExp(
        r'https?:\\?/\\?/v1?\.pinimg\.com\\?/videos\\?/[^"\s\\<>]+\.(?:mp4|m3u8)[^"\s\\<>]*',
        caseSensitive: false,
      ).allMatches(html)) {
        final cleaned = decodeJsonUnicodeEscapes(m.group(0)!);
        addVideo(cleaned, null, null, null);
      }
    }

    // 4. Fallback regex scan for high-res pinimg images
    if (imageEntries.isEmpty) {
      if (ogImage != null && ogImage.startsWith('http')) {
        final upgraded = ogImage.replaceFirst(
          RegExp(r'/(?:236x|474x|564x|736x)/'),
          '/originals/',
        );
        addImage(upgraded, null, null, 'orig');
        if (upgraded != ogImage) {
          addImage(ogImage, null, null, '736x');
        }
      }
      for (final m in RegExp(
        r'https?://i\.pinimg\.com/(?:originals|736x)/[A-Za-z0-9/_-]+\.(?:jpg|jpeg|png|webp)',
        caseSensitive: false,
      ).allMatches(html)) {
        final imgUrl = m.group(0)!;
        final key = imgUrl.contains('/originals/') ? 'orig' : '736x';
        addImage(imgUrl, null, null, key);
        if (imageEntries.length >= 6) break;
      }
    }

    // Sort video streams: MP4 before HLS, highest resolution first
    final sortedVideos = [...videoEntries]..sort((a, b) {
        if (a.isHls != b.isHls) return a.isHls ? 1 : -1;
        final aArea = (a.width ?? 0) * (a.height ?? 0);
        final bArea = (b.width ?? 0) * (b.height ?? 0);
        if (aArea != bArea) return bArea.compareTo(aArea);
        return (b.height ?? 0).compareTo(a.height ?? 0);
      });

    final cleanCaption = ((title != null && title!.trim().isNotEmpty && title!.trim() != 'Pinterest')
            ? title!.trim()
            : (description?.trim().isNotEmpty == true
                ? description!.trim()
                : 'Pinterest Pin'))
        .replaceFirst(RegExp(r'\s*\|\s*Pinterest$'), '');
    final finalCaption = cleanCaption.length > 500
        ? cleanCaption.substring(0, 500)
        : cleanCaption;

    final thumb = imageEntries.isNotEmpty
        ? imageEntries.first.url
        : (carouselImages.isNotEmpty ? carouselImages.first : ogImage);

    final formats = <FormatOption>[];
    String? topRes;
    final seenVideoRes = <String>{};

    if (sortedVideos.isNotEmpty) {
      final best = sortedVideos.first;
      topRes = best.height != null
          ? '${best.height}p'
          : (best.width != null && best.height != null
              ? '${best.width}x${best.height}'
              : 'HD');
      formats.add(
        FormatOption(
          id: 'best_mp4',
          kind: 'video',
          label: best.height != null
              ? 'Best Video (${best.height}p)'
              : 'Best Video (MP4)',
          description: best.isHls
              ? 'Pinterest HLS stream saved as MP4'
              : 'Highest quality Pinterest video',
          resolutionTag: topRes,
          badgeTag: 'BEST',
          width: best.width,
          height: best.height,
          videoUrl: best.url,
          fileExt: 'mp4',
          headers: downloadHeaders,
        ),
      );

      for (var i = 0; i < sortedVideos.length; i++) {
        final v = sortedVideos[i];
        final resKey = (v.width != null && v.height != null)
            ? '${v.width}x${v.height}_${v.isHls}'
            : v.url;
        if (!seenVideoRes.add(resKey)) continue;
        final resTag = v.height != null
            ? '${v.height}p'
            : (v.isHls ? 'HLS' : 'MP4');
        final badge = (v.height ?? 0) >= 1080
            ? 'FHD'
            : (v.height ?? 0) >= 720
                ? 'HD'
                : (v.isHls ? 'HLS' : 'SD');
        formats.add(
          FormatOption(
            id: v.height != null ? 'mp4_${v.height}p' : 'mp4_v${i + 1}',
            kind: 'video',
            label: v.height != null ? '${v.height}p Video' : (v.isHls ? 'HLS Stream' : 'Video MP4'),
            description: v.isHls
                ? 'Adaptive HLS video stream'
                : 'Direct Pinterest MP4 video',
            resolutionTag: resTag,
            badgeTag: badge,
            width: v.width,
            height: v.height,
            videoUrl: v.url,
            fileExt: 'mp4',
            headers: downloadHeaders,
          ),
        );
      }

      // Audio-only extraction from best video pin
      formats.add(
        FormatOption(
          id: 'audio_m4a_hq',
          kind: 'audio',
          label: 'Audio Only (M4A)',
          description: 'Extract audio track from Pinterest video',
          resolutionTag: 'M4A',
          badgeTag: 'M4A',
          videoUrl: best.url,
          fileExt: 'm4a',
          extractAudioOnly: true,
          headers: downloadHeaders,
        ),
      );
    }

    // Images section: multi-page carousel first, or individual resolution variants
    final primaryImages = carouselImages.isNotEmpty
        ? carouselImages
        : (imageEntries.isNotEmpty
            ? [imageEntries.first.url]
            : (ogImage != null ? [ogImage] : const <String>[]));

    if (carouselImages.length > 1) {
      formats.add(
        FormatOption(
          id: 'original_images',
          kind: 'image',
          label: 'All ${carouselImages.length} Images (Original)',
          description: 'Full-resolution Pinterest carousel images',
          resolutionTag: 'ORIG',
          badgeTag: 'JPG',
          fileExt: 'jpg',
          customImageUrls: carouselImages,
          headers: downloadHeaders,
        ),
      );
    } else if (imageEntries.isNotEmpty) {
      final seenImgKeys = <String>{};
      for (final img in imageEntries) {
        if (!seenImgKeys.add(img.key)) continue;
        final isOrig = img.key == 'orig';
        final label = sortedVideos.isNotEmpty && isOrig
            ? 'Cover Image (Original)'
            : switch (img.key) {
                'orig' => 'Original Image',
                '736x' => 'Large Image (736px)',
                '564x' => 'Medium Image (564px)',
                '474x' => 'Compact Image (474px)',
                _ => 'Image (${img.key})',
              };
        formats.add(
          FormatOption(
            id: isOrig ? 'original_images' : 'img_${img.key}',
            kind: 'image',
            label: label,
            description: isOrig
                ? 'Full-resolution Pinterest image'
                : 'Resized Pinterest image',
            resolutionTag: (img.width != null && img.height != null)
                ? '${img.width}x${img.height}'
                : img.key.toUpperCase(),
            badgeTag: isOrig ? 'ORIG' : 'JPG',
            width: img.width,
            height: img.height,
            fileExt: _extFromUrl(img.url),
            customImageUrls: [img.url],
            headers: downloadHeaders,
          ),
        );
      }
    } else if (primaryImages.isNotEmpty) {
      formats.add(
        FormatOption(
          id: 'original_images',
          kind: 'image',
          label: sortedVideos.isNotEmpty ? 'Cover Image' : 'Original Image',
          description: 'Pinterest image',
          resolutionTag: 'ORIG',
          badgeTag: 'JPG',
          fileExt: _extFromUrl(primaryImages.first),
          customImageUrls: primaryImages,
          headers: downloadHeaders,
        ),
      );
    }

    if (formats.isEmpty) {
      throw Exception(
        'Could not extract media from this Pinterest link ($finalUrl). The pin may be private or removed.',
      );
    }

    final mediaType = sortedVideos.isNotEmpty
        ? 'video'
        : (carouselImages.length > 1 ? 'carousel' : 'image');

    return InspectResult(
      url: url,
      platform: 'pinterest',
      sourceDomain: 'pinterest.com',
      siteName: 'Pinterest',
      creator: normalizeCreator(creator ?? 'pinterest'),
      caption: finalCaption,
      thumbnailUrl: thumb,
      mediaType: mediaType,
      duration: durationSec,
      resolution: topRes,
      itemCount: sortedVideos.isNotEmpty ? 1 : primaryImages.length,
      existingMediaId: existingMediaId,
      imageUrls: primaryImages,
      downloadHeaders: downloadHeaders,
      formats: formats,
    );
  }

  String _extFromUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('.png')) return 'png';
    if (lower.contains('.webp')) return 'webp';
    if (lower.contains('.gif')) return 'gif';
    return 'jpg';
  }
}
