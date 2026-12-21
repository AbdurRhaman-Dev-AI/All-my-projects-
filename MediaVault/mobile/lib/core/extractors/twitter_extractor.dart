import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import 'cookie_helper.dart';

/// Pure-Dart X / Twitter extractor (zero login required):
/// 1. Primary: `api.vxtwitter.com` (live-verified JSON + HTTP 206 MP4/JPG)
/// 2. Fallback: `api.fixvx.com`
/// 3. Fallback: `api.fxtwitter.com`
/// Supports Videos, GIFs (MP4), Single Photos, and Multi-Photo Carousels.
class TwitterExtractor {
  TwitterExtractor(this._dio);

  final Dio _dio;

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    var targetUrl = url;
    var parsed = _parseTweetUrl(targetUrl);

    // Resolve t.co or shortened redirect links
    if (parsed == null) {
      final resp = await _dio.get<void>(
        targetUrl,
        options: Options(
          followRedirects: true,
          headers: const {'User-Agent': kDesktopUserAgent},
        ),
      );
      targetUrl = resp.realUri.toString();
      parsed = _parseTweetUrl(targetUrl);
    }

    if (parsed == null) {
      throw Exception('Could not find a valid X / Twitter post ID in this link.');
    }

    final user = parsed.user;
    final tweetId = parsed.tweetId;

    final endpoints = <({String url, bool isFx})>[
      (url: 'https://api.vxtwitter.com/$user/status/$tweetId', isFx: false),
      (url: 'https://api.fixvx.com/$user/status/$tweetId', isFx: false),
      (url: 'https://api.fxtwitter.com/$user/status/$tweetId', isFx: true),
    ];

    String? lastError;
    for (final ep in endpoints) {
      try {
        final resp = await _dio.get<String>(
          ep.url,
          options: Options(
            responseType: ResponseType.plain,
            receiveTimeout: const Duration(seconds: 8),
            headers: const {
              'User-Agent': 'curl/8.5.0',
              'Accept': 'application/json',
            },
          ),
        );
        final body = (resp.data ?? '').trim();
        if (resp.statusCode != 200 || !body.startsWith('{')) continue;

        final json = jsonDecode(body) as Map<String, dynamic>;
        final result = ep.isFx
            ? _parseFxTwitter(url, json, existingMediaId: existingMediaId)
            : _parseVxTwitter(url, json, existingMediaId: existingMediaId);
        if (result != null) return result;
      } catch (e) {
        lastError = e.toString();
      }
    }

    throw Exception(
      lastError != null
          ? 'Could not extract this X / Twitter post. It may be private or deleted.'
          : 'No downloadable video, GIF, or image found in this X / Twitter post.',
    );
  }

  ({String user, String tweetId})? _parseTweetUrl(String url) {
    final m = RegExp(
      r'(?:x\.com|twitter\.com|vxtwitter\.com|fixvx\.com|fxtwitter\.com)/([^/\s?]+)/status/(\d+)',
      caseSensitive: false,
    ).firstMatch(url);
    if (m != null) {
      final user = m.group(1)!.trim();
      final id = m.group(2)!.trim();
      return (user: user == 'web' ? 'i' : user, tweetId: id);
    }
    final webMatch = RegExp(r'/i/web/status/(\d+)').firstMatch(url);
    if (webMatch != null) {
      return (user: 'i', tweetId: webMatch.group(1)!);
    }
    return null;
  }

  String _upgradeTwitterPhoto(String url) {
    if (url.contains('pbs.twimg.com/media/') && !url.contains('name=orig')) {
      final uri = Uri.tryParse(url);
      if (uri != null) {
        final params = Map<String, String>.from(uri.queryParameters);
        params['name'] = 'orig';
        return uri.replace(queryParameters: params).toString();
      }
    }
    return url;
  }

  InspectResult? _parseVxTwitter(
    String originalUrl,
    Map<String, dynamic> data, {
    String? existingMediaId,
  }) {
    final mediaList = (data['media_extended'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    if (mediaList.isEmpty) return null;

    final user = data['user_screen_name']?.toString() ??
        data['user_name']?.toString() ??
        'x';
    final text = (data['text']?.toString() ?? 'X Post').trim();
    final downloadHeaders = const {'User-Agent': kDesktopUserAgent};

    final videoUrls = <({String url, String? thumb, int? durationSec, String? res, bool isGif})>[];
    final imageUrls = <String>[];

    for (final m in mediaList) {
      final type = (m['type']?.toString() ?? '').toLowerCase();
      final mediaUrl = m['url']?.toString() ?? '';
      if (mediaUrl.isEmpty) continue;
      final thumb = m['thumbnail_url']?.toString();
      final durMs = (m['duration_millis'] as num?)?.toInt();
      final size = m['size'] as Map<String, dynamic>?;
      final w = (size?['width'] as num?)?.toInt();
      final h = (size?['height'] as num?)?.toInt();
      final res = (w != null && h != null && w > 0 && h > 0) ? '${w}x$h' : null;

      if (type == 'video' || type == 'gif') {
        videoUrls.add((
          url: mediaUrl,
          thumb: thumb,
          durationSec: durMs != null && durMs > 0 ? (durMs / 1000).round() : null,
          res: res,
          isGif: type == 'gif',
        ));
      } else {
        imageUrls.add(_upgradeTwitterPhoto(mediaUrl));
      }
    }

    return _buildResult(
      originalUrl: originalUrl,
      creator: user,
      caption: text,
      videos: videoUrls,
      images: imageUrls,
      headers: downloadHeaders,
      existingMediaId: existingMediaId,
    );
  }

  InspectResult? _parseFxTwitter(
    String originalUrl,
    Map<String, dynamic> data, {
    String? existingMediaId,
  }) {
    final tweet = data['tweet'] as Map<String, dynamic>? ?? data;
    final mediaObj = tweet['media'] as Map<String, dynamic>? ?? const {};
    final allMedia = (mediaObj['all'] as List?)
            ?.whereType<Map<String, dynamic>>()
            .toList() ??
        const [];
    if (allMedia.isEmpty) return null;

    final author = tweet['author'] as Map<String, dynamic>? ?? const {};
    final user = author['screen_name']?.toString() ??
        author['name']?.toString() ??
        'x';
    final text = (tweet['text']?.toString() ?? 'X Post').trim();
    final downloadHeaders = const {'User-Agent': kDesktopUserAgent};

    final videoUrls = <({String url, String? thumb, int? durationSec, String? res, bool isGif})>[];
    final imageUrls = <String>[];

    for (final m in allMedia) {
      final type = (m['type']?.toString() ?? '').toLowerCase();
      final mediaUrl = m['url']?.toString() ?? '';
      if (mediaUrl.isEmpty) continue;
      final thumb = m['thumbnail_url']?.toString();
      final dur = (m['duration'] as num?)?.round();
      final w = (m['width'] as num?)?.toInt();
      final h = (m['height'] as num?)?.toInt();
      final res = (w != null && h != null && w > 0 && h > 0) ? '${w}x$h' : null;

      if (type == 'video' || type == 'gif') {
        final rawVariants = m['variants'];
        if (rawVariants is List && rawVariants.isNotEmpty) {
          final parsedVariants = <({String url, int w, int h})>[];
          for (final v in rawVariants) {
            if (v is! Map) continue;
            final ctype = (v['content_type']?.toString() ?? '').toLowerCase();
            final vUrl = v['url']?.toString() ?? '';
            if (vUrl.isEmpty || (ctype.isNotEmpty && ctype != 'video/mp4')) {
              continue;
            }
            final dim = RegExp(r'/(\d+)x(\d+)/').firstMatch(vUrl);
            final vw = dim != null ? (int.tryParse(dim.group(1)!) ?? 0) : 0;
            final vh = dim != null ? (int.tryParse(dim.group(2)!) ?? 0) : 0;
            if (!parsedVariants.any((e) => e.url == vUrl)) {
              parsedVariants.add((url: vUrl, w: vw, h: vh));
            }
          }
          parsedVariants.sort((a, b) => (b.w * b.h).compareTo(a.w * a.h));
          if (parsedVariants.isNotEmpty) {
            for (final pv in parsedVariants) {
              final pvRes = (pv.w > 0 && pv.h > 0) ? '${pv.w}x${pv.h}' : res;
              videoUrls.add((
                url: pv.url,
                thumb: thumb,
                durationSec: dur != null && dur > 0 ? dur : null,
                res: pvRes,
                isGif: type == 'gif',
              ));
            }
            continue;
          }
        }
        videoUrls.add((
          url: mediaUrl,
          thumb: thumb,
          durationSec: dur != null && dur > 0 ? dur : null,
          res: res,
          isGif: type == 'gif',
        ));
      } else {
        imageUrls.add(_upgradeTwitterPhoto(mediaUrl));
      }
    }

    return _buildResult(
      originalUrl: originalUrl,
      creator: user,
      caption: text,
      videos: videoUrls,
      images: imageUrls,
      headers: downloadHeaders,
      existingMediaId: existingMediaId,
    );
  }

  InspectResult? _buildResult({
    required String originalUrl,
    required String creator,
    required String caption,
    required List<({String url, String? thumb, int? durationSec, String? res, bool isGif})> videos,
    required List<String> images,
    required Map<String, String> headers,
    String? existingMediaId,
  }) {
    if (videos.isEmpty && images.isEmpty) return null;

    final formats = <FormatOption>[];
    for (var i = 0; i < videos.length; i++) {
      final v = videos[i];
      int? w;
      int? h;
      if (v.res != null) {
        final dimMatch = RegExp(r'^(\d+)x(\d+)$').firstMatch(v.res!);
        if (dimMatch != null) {
          w = int.tryParse(dimMatch.group(1)!);
          h = int.tryParse(dimMatch.group(2)!);
        }
      }
      formats.add(
        FormatOption(
          id: i == 0 ? 'best_mp4' : 'mp4_video_${i + 1}',
          kind: 'video',
          label: videos.length == 1
              ? (v.isGif ? 'GIF (MP4)' : 'Best MP4')
              : 'Video ${i + 1} (MP4)',
          description: v.isGif ? 'Animated GIF saved as MP4' : 'Original X video',
          resolutionTag: v.res ?? 'HD',
          badgeTag: i == 0 ? 'BEST' : 'MP4',
          width: w,
          height: h,
          videoUrl: v.url,
          fileExt: 'mp4',
          headers: headers,
        ),
      );
    }

    // Audio Only extraction for non-GIF videos
    final audioSource = videos.where((v) => !v.isGif).firstOrNull;
    if (audioSource != null) {
      formats.add(
        FormatOption(
          id: 'audio_m4a_hq',
          kind: 'audio',
          label: 'Audio Only (M4A)',
          description: 'Extract audio track from X video',
          resolutionTag: 'M4A',
          badgeTag: 'M4A',
          videoUrl: audioSource.url,
          fileExt: 'm4a',
          extractAudioOnly: true,
          headers: headers,
        ),
      );
    }

    final effectiveImages = <String>[...images];
    if (effectiveImages.isNotEmpty) {
      formats.add(
        FormatOption(
          id: 'original_images',
          kind: 'image',
          label: effectiveImages.length > 1
              ? 'All ${effectiveImages.length} Images (Original)'
              : 'Original Image',
          description: 'Full-resolution image(s) from X',
          resolutionTag: 'ORIG',
          badgeTag: 'JPG',
          fileExt: 'jpg',
          customImageUrls: effectiveImages,
          headers: headers,
        ),
      );
    } else if (videos.isNotEmpty &&
        videos.first.thumb != null &&
        videos.first.thumb!.startsWith('http')) {
      effectiveImages.add(videos.first.thumb!);
      formats.add(
        FormatOption(
          id: 'original_images',
          kind: 'image',
          label: 'Cover Image',
          description: 'Save video thumbnail / cover photo',
          resolutionTag: 'ORIG',
          badgeTag: 'JPG',
          fileExt: 'jpg',
          customImageUrls: [videos.first.thumb!],
          headers: headers,
        ),
      );
    }

    final firstThumb = videos.isNotEmpty
        ? (videos.first.thumb ?? (effectiveImages.isNotEmpty ? effectiveImages.first : null))
        : effectiveImages.first;
    final totalItems = videos.length + images.length;
    final mediaType = videos.isNotEmpty
        ? 'video'
        : (images.length > 1 ? 'carousel' : 'image');

    return InspectResult(
      url: originalUrl,
      platform: 'twitter',
      sourceDomain: 'x.com',
      siteName: 'X / Twitter',
      creator: normalizeCreator(creator),
      caption: caption.length > 500 ? caption.substring(0, 500) : caption,
      thumbnailUrl: firstThumb,
      mediaType: mediaType,
      duration: videos.isNotEmpty ? videos.first.durationSec : null,
      resolution: videos.isNotEmpty ? videos.first.res : null,
      itemCount: totalItems,
      existingMediaId: existingMediaId,
      imageUrls: effectiveImages,
      downloadHeaders: headers,
      formats: formats,
    );
  }
}
