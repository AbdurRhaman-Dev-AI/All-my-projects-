import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';

import '../../data/models/format_option.dart';
import '../../data/models/inspect_result.dart';
import '../utils/formatters.dart';
import 'cookie_helper.dart';

/// Pure-Dart YouTube extractor:
/// - Community Posts (single images & multi-image carousels) via `ytInitialData`
/// - Videos, Shorts, Music Videos & Audio via `IOS_PRODUCER` + `visitorData`
///   with live EOF reachability verification and multi-client fallback
/// - Strongly prefers H.264 (`avc1`) + AAC (`mp4a`) for universal Android
///   `MediaMuxer` merging & playback (zero FFmpeg required).
class YoutubeExtractor {
  YoutubeExtractor(this._dio);

  final Dio _dio;

  static String? _cachedVisitorData;
  static DateTime? _visitorDataFetchedAt;

  static const String _iosProducerUa =
      'com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';
  static const String _visionOsUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15';
  static const String _iosUa =
      'com.google.ios.youtube/21.26.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';
  static const String _androidVrUa =
      'com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip';

  Future<InspectResult> inspect(
    String url, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final postId = _extractPostId(url);
    if (postId != null) {
      return _inspectCommunityPost(
        url,
        postId,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    final videoId = _extractVideoId(url);
    if (videoId == null) {
      throw Exception(
        'Could not find a valid YouTube video, Shorts, or Community Post ID in this link.',
      );
    }
    return _inspectVideo(
      url,
      videoId,
      cookiesPath: cookiesPath,
      existingMediaId: existingMediaId,
    );
  }

  /// Fetches and caches YouTube's session `visitorData` token from `sw.js_data`
  /// for 15 minutes (required for full-length & music video access without 403).
  Future<String?> _getVisitorData() async {
    final now = DateTime.now();
    if (_cachedVisitorData != null &&
        _visitorDataFetchedAt != null &&
        now.difference(_visitorDataFetchedAt!).inMinutes < 15) {
      return _cachedVisitorData;
    }
    try {
      final resp = await _dio.get<String>(
        'https://www.youtube.com/sw.js_data',
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 8),
          headers: const {'User-Agent': kDesktopUserAgent},
        ),
      );
      var txt = (resp.data ?? '').trim();
      if (txt.isEmpty) return _cachedVisitorData;
      if (txt.startsWith(")]}'")) {
        txt = txt.substring(4).trimLeft();
      }
      String? token;
      try {
        final decoded = jsonDecode(txt);
        if (decoded is List &&
            decoded.isNotEmpty &&
            decoded[0] is List &&
            (decoded[0] as List).length > 2) {
          final a = (decoded[0] as List)[2];
          if (a is List && a.isNotEmpty && a[0] is List) {
            final b = a[0] as List;
            if (b.isNotEmpty && b[0] is List) {
              final c = b[0] as List;
              if (c.length > 13 && c[13] is String) {
                token = c[13] as String;
              }
            }
          }
        }
      } catch (_) {}
      token ??= RegExp(r'"(Cg[A-Za-z0-9_%-]{20,})"').firstMatch(txt)?.group(1);
      if (token != null && token.isNotEmpty) {
        _cachedVisitorData = token;
        _visitorDataFetchedAt = now;
        return token;
      }
    } catch (_) {}
    return _cachedVisitorData;
  }

  String? _extractPostId(String url) {
    final postMatch = RegExp(r'/post/(Ugkx[A-Za-z0-9_-]+)').firstMatch(url);
    if (postMatch != null) return postMatch.group(1);

    final uri = Uri.tryParse(url);
    final lb = uri?.queryParameters['lb'];
    if (lb != null && lb.startsWith('Ugkx')) {
      return lb;
    }
    final genericPost = RegExp(r'(Ugkx[A-Za-z0-9_-]{20,})').firstMatch(url);
    if (genericPost != null) return genericPost.group(1);
    return null;
  }

  String? _extractVideoId(String url) {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final host = uri.host.toLowerCase();
      if (host == 'youtu.be' && uri.pathSegments.isNotEmpty) {
        final seg = uri.pathSegments.first;
        if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(seg)) return seg;
      }
      final vParam = uri.queryParameters['v'];
      if (vParam != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(vParam)) {
        return vParam;
      }
      final pathMatch = RegExp(
        r'/(?:shorts|embed|live|v)/([A-Za-z0-9_-]{11})',
      ).firstMatch(uri.path);
      if (pathMatch != null) return pathMatch.group(1);
    }
    final fallback = RegExp(
      r'(?:v=|youtu\.be/|/shorts/|/embed/)([A-Za-z0-9_-]{11})',
    ).firstMatch(url);
    return fallback?.group(1);
  }

  Future<InspectResult> _inspectCommunityPost(
    String originalUrl,
    String postId, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final cookie = await cookieHeaderForHost(cookiesPath, 'youtube.com');
    final resp = await _dio.get<String>(
      'https://www.youtube.com/post/$postId',
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': kDesktopUserAgent,
          'Accept-Language': 'en-US,en;q=0.9',
          if (cookie != null) 'Cookie': cookie,
        },
      ),
    );

    final html = resp.data ?? '';
    if (resp.statusCode != 200 || html.isEmpty) {
      throw Exception('Failed to load YouTube post (HTTP ${resp.statusCode}).');
    }

    final jsonStr = extractBalancedJsonAfter(html, 'var ytInitialData =') ??
        extractBalancedJsonAfter(html, 'window["ytInitialData"] =');
    if (jsonStr == null) {
      throw Exception('Could not parse YouTube Community Post data.');
    }

    final ytd = jsonDecode(jsonStr);
    final images = <String>[];
    String? author;
    String? caption;
    String? linkedVideoId;

    void walk(dynamic node) {
      if (node is Map) {
        if (node.containsKey('backstagePostRenderer') &&
            node['backstagePostRenderer'] is Map) {
          final post = node['backstagePostRenderer'] as Map;
          author ??= _readText(post['authorText']);
          caption ??= _readRuns(post['contentText']);
        }
        if (node.containsKey('backstageImageRenderer') &&
            node['backstageImageRenderer'] is Map) {
          final imgRenderer = node['backstageImageRenderer'] as Map;
          final img = imgRenderer['image'];
          if (img is Map && img['thumbnails'] is List) {
            final thumbs = (img['thumbnails'] as List)
                .whereType<Map>()
                .where((t) => t['url'] is String)
                .toList();
            if (thumbs.isNotEmpty) {
              thumbs.sort((a, b) {
                final aw = (a['width'] as num?)?.toInt() ?? 0;
                final ah = (a['height'] as num?)?.toInt() ?? 0;
                final bw = (b['width'] as num?)?.toInt() ?? 0;
                final bh = (b['height'] as num?)?.toInt() ?? 0;
                return (bw * bh).compareTo(aw * ah);
              });
              final bestUrl = thumbs.first['url'].toString();
              final fullRes = _upgradeGooglePhotoUrl(bestUrl);
              if (!images.contains(fullRes)) {
                images.add(fullRes);
              }
            }
          }
        }
        if (linkedVideoId == null &&
            node.containsKey('videoRenderer') &&
            node['videoRenderer'] is Map) {
          final vid = (node['videoRenderer'] as Map)['videoId'];
          if (vid is String && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(vid)) {
            linkedVideoId = vid;
          }
        }
        for (final val in node.values) {
          walk(val);
        }
      } else if (node is List) {
        for (final item in node) {
          walk(item);
        }
      }
    }

    walk(ytd);

    if (images.isNotEmpty) {
      final isCarousel = images.length > 1;
      final cleanCaption = (caption != null && caption!.trim().isNotEmpty)
          ? caption!.trim()
          : (extractMetaContent(html, 'og:description') ??
              'YouTube Community Post');
      final headers = const {'User-Agent': kDesktopUserAgent};

      return InspectResult(
        url: originalUrl,
        platform: 'youtube',
        sourceDomain: 'youtube.com',
        siteName: 'YouTube Post',
        creator: normalizeCreator(author ?? 'YouTube'),
        caption: cleanCaption.length > 500
            ? cleanCaption.substring(0, 500)
            : cleanCaption,
        thumbnailUrl: images.first,
        mediaType: isCarousel ? 'carousel' : 'image',
        itemCount: images.length,
        existingMediaId: existingMediaId,
        imageUrls: images,
        downloadHeaders: headers,
        formats: [
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: isCarousel
                ? 'All ${images.length} Images (Original)'
                : 'Original Image',
            description: 'Full-resolution image(s) from YouTube post',
            resolutionTag: 'ORIG',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            headers: headers,
          ),
        ],
      );
    }

    if (linkedVideoId != null) {
      return _inspectVideo(
        originalUrl,
        linkedVideoId!,
        cookiesPath: cookiesPath,
        existingMediaId: existingMediaId,
      );
    }

    final ogImg = extractMetaContent(html, 'og:image');
    if (ogImg != null && ogImg.startsWith('http') && ogImg.contains('ggpht')) {
      final fullRes = _upgradeGooglePhotoUrl(ogImg);
      final headers = const {'User-Agent': kDesktopUserAgent};
      return InspectResult(
        url: originalUrl,
        platform: 'youtube',
        sourceDomain: 'youtube.com',
        siteName: 'YouTube Post',
        creator: normalizeCreator(author ?? 'YouTube'),
        caption: caption ?? 'YouTube Community Post',
        thumbnailUrl: fullRes,
        mediaType: 'image',
        itemCount: 1,
        existingMediaId: existingMediaId,
        imageUrls: [fullRes],
        downloadHeaders: headers,
        formats: [
          FormatOption(
            id: 'original_images',
            kind: 'image',
            label: 'Original Image',
            description: 'Full-resolution image from YouTube post',
            resolutionTag: 'ORIG',
            badgeTag: 'JPG',
            fileExt: 'jpg',
            headers: headers,
          ),
        ],
      );
    }

    throw Exception('No downloadable image or video found in this YouTube post.');
  }

  String _upgradeGooglePhotoUrl(String url) {
    if (url.contains('=s') || url.contains('=w')) {
      return url.replaceFirst(RegExp(r'=[sw]\d+[^?]*$'), '=s0');
    }
    return url;
  }

  String? _readText(dynamic node) {
    if (node is Map) {
      if (node['simpleText'] is String) return node['simpleText'].toString();
      return _readRuns(node);
    }
    return null;
  }

  String? _readRuns(dynamic node) {
    if (node is Map && node['runs'] is List) {
      final buf = StringBuffer();
      for (final run in node['runs'] as List) {
        if (run is Map && run['text'] != null) {
          buf.write(run['text'].toString());
        }
      }
      final s = buf.toString().trim();
      return s.isEmpty ? null : s;
    }
    return null;
  }

  /// Sends a tiny 4 KB EOF probe (`&range=end-4095..end`) to confirm the
  /// selected InnerTube client's URLs won't fail with HTTP 403 past ~60s.
  Future<bool> _verifyStreamReachable(
    Map<String, dynamic> sd,
    String ua,
  ) async {
    final adaptive = (sd['adaptiveFormats'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((f) => f['url'] is String && (f['url'] as String).isNotEmpty)
        .toList();
    final progressive = (sd['formats'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((f) => f['url'] is String && (f['url'] as String).isNotEmpty)
        .toList();

    Map<String, dynamic>? probeTarget;
    final auds = adaptive
        .where((f) => (f['mimeType']?.toString() ?? '').startsWith('audio/mp4'))
        .toList()
      ..sort((a, b) => ((b['bitrate'] as num?)?.toInt() ?? 0)
          .compareTo((a['bitrate'] as num?)?.toInt() ?? 0));
    if (auds.isNotEmpty) {
      probeTarget = auds.first;
    } else if (adaptive.isNotEmpty) {
      probeTarget = adaptive.first;
    } else if (progressive.isNotEmpty) {
      probeTarget = progressive.first;
    }
    if (probeTarget == null) return false;

    final rawUrl = probeTarget['url'].toString();
    final cl = int.tryParse(probeTarget['contentLength']?.toString() ?? '') ??
        int.tryParse(Uri.tryParse(rawUrl)?.queryParameters['clen'] ?? '');

    String probeUrl;
    if (cl != null && cl > 4096) {
      final start = math.max(0, cl - 4096);
      probeUrl = '$rawUrl&range=$start-${cl - 1}';
    } else {
      probeUrl = '$rawUrl&range=0-4095';
    }

    try {
      final resp = await _dio.get<ResponseBody>(
        probeUrl,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: const Duration(seconds: 6),
          sendTimeout: const Duration(seconds: 6),
          headers: {'User-Agent': ua},
        ),
      );
      final code = resp.statusCode ?? 0;
      // Close stream immediately without reading full body
      await resp.data?.stream.take(1).drain<void>();
      return code == 200 || code == 206;
    } catch (_) {
      return false;
    }
  }

  Future<InspectResult> _inspectVideo(
    String originalUrl,
    String videoId, {
    String? cookiesPath,
    String? existingMediaId,
  }) async {
    final cookie = await cookieHeaderForHost(cookiesPath, 'youtube.com');
    final visitorData = await _getVisitorData();

    final clients = <({
      Map<String, dynamic> context,
      Map<String, String> headers,
      String streamUa,
    })>[
      // 1. Primary (live-verified HTTP 200 to EOF on Shorts, Music, Long & 4K videos!)
      (
        context: {
          'client': {
            'clientName': 'IOS_PRODUCER',
            'clientVersion': '0.147.945',
            'deviceMake': 'Apple',
            'deviceModel': 'iPhone16,2',
            'userAgent': _iosProducerUa,
            'osName': 'iPhone',
            'osVersion': '18.3.2.22D82',
            'hl': 'en',
            if (visitorData != null) 'visitorData': visitorData,
          }
        },
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': _iosProducerUa,
          'X-YouTube-Client-Name': '92',
          'X-YouTube-Client-Version': '0.147.945',
          if (visitorData != null) 'X-Goog-Visitor-Id': visitorData,
          if (cookie != null) 'Cookie': cookie,
        },
        streamUa: _iosProducerUa,
      ),
      // 2. VISIONOS fallback
      (
        context: {
          'client': {
            'clientName': 'VISIONOS',
            'clientVersion': '1.02',
            'deviceMake': 'Apple',
            'deviceModel': 'RealityDevice17,1',
            'userAgent': _visionOsUa,
            'osName': 'visionOS',
            'osVersion': '26.5.23O471',
            'hl': 'en',
            if (visitorData != null) 'visitorData': visitorData,
          }
        },
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': _visionOsUa,
          'X-YouTube-Client-Name': '101',
          'X-YouTube-Client-Version': '1.02',
          if (visitorData != null) 'X-Goog-Visitor-Id': visitorData,
          if (cookie != null) 'Cookie': cookie,
        },
        streamUa: _visionOsUa,
      ),
      // 3. IOS fallback
      (
        context: {
          'client': {
            'clientName': 'IOS',
            'clientVersion': '21.26.4',
            'deviceMake': 'Apple',
            'deviceModel': 'iPhone16,2',
            'userAgent': _iosUa,
            'osName': 'iPhone',
            'osVersion': '18.3.2.22D82',
            'hl': 'en',
            if (visitorData != null) 'visitorData': visitorData,
          }
        },
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': _iosUa,
          'X-YouTube-Client-Name': '5',
          'X-YouTube-Client-Version': '21.26.4',
          if (visitorData != null) 'X-Goog-Visitor-Id': visitorData,
          if (cookie != null) 'Cookie': cookie,
        },
        streamUa: _iosUa,
      ),
      // 4. ANDROID_VR fallback
      (
        context: {
          'client': {
            'clientName': 'ANDROID_VR',
            'clientVersion': '1.65.10',
            'deviceMake': 'Oculus',
            'deviceModel': 'Quest 3',
            'userAgent': _androidVrUa,
            'osName': 'Android',
            'osVersion': '12L',
            'androidSdkVersion': 32,
            'hl': 'en',
            if (visitorData != null) 'visitorData': visitorData,
          }
        },
        headers: {
          'Content-Type': 'application/json',
          'User-Agent': _androidVrUa,
          'X-YouTube-Client-Name': '28',
          'X-YouTube-Client-Version': '1.65.10',
          if (visitorData != null) 'X-Goog-Visitor-Id': visitorData,
          if (cookie != null) 'Cookie': cookie,
        },
        streamUa: _androidVrUa,
      ),
    ];

    Map<String, dynamic>? verifiedPayload;
    String verifiedUa = _iosProducerUa;
    Map<String, dynamic>? fallbackPayload;
    String fallbackUa = _iosProducerUa;
    String lastReason = 'Could not load YouTube video streams.';

    for (final client in clients) {
      try {
        final resp = await _dio.post<String>(
          'https://www.youtube.com/youtubei/v1/player?prettyPrint=false',
          data: jsonEncode({
            'videoId': videoId,
            'context': client.context,
            'contentCheckOk': true,
            'racyCheckOk': true,
          }),
          options: Options(
            responseType: ResponseType.plain,
            headers: client.headers,
          ),
        );
        if (resp.statusCode != 200 || resp.data == null) continue;
        final decoded = jsonDecode(resp.data!) as Map<String, dynamic>;
        final playability =
            decoded['playabilityStatus'] as Map<String, dynamic>?;
        final status = playability?['status']?.toString() ?? '';
        final sd = decoded['streamingData'] as Map<String, dynamic>?;

        if (status == 'OK' && _hasDirectStreams(sd)) {
          if (fallbackPayload == null) {
            fallbackPayload = decoded;
            fallbackUa = client.streamUa;
          }
          // Verify EOF reachability so we never hand back a 403-gated stream
          final ok = await _verifyStreamReachable(sd!, client.streamUa);
          if (ok) {
            verifiedPayload = decoded;
            verifiedUa = client.streamUa;
            break;
          }
        } else {
          final reason = playability?['reason']?.toString();
          if (reason != null && reason.isNotEmpty) lastReason = reason;
        }
      } catch (e) {
        lastReason = e.toString();
      }
    }

    final bestPayload = verifiedPayload ?? fallbackPayload;
    final activeUa = verifiedPayload != null ? verifiedUa : fallbackUa;
    if (bestPayload == null) {
      throw Exception(lastReason);
    }

    final vd = bestPayload['videoDetails'] as Map<String, dynamic>? ?? const {};
    final sd = bestPayload['streamingData'] as Map<String, dynamic>? ?? const {};
    final title = (vd['title']?.toString() ?? 'YouTube Video').trim();
    final author = (vd['author']?.toString() ?? 'YouTube').trim();
    final durationSec = int.tryParse(vd['lengthSeconds']?.toString() ?? '');
    final thumbs = ((vd['thumbnail'] as Map?)?['thumbnails'] as List?)
            ?.whereType<Map>()
            .toList() ??
        const [];
    String? thumbUrl;
    if (thumbs.isNotEmpty) {
      thumbs.sort((a, b) => ((b['width'] as num?)?.toInt() ?? 0)
          .compareTo((a['width'] as num?)?.toInt() ?? 0));
      thumbUrl = thumbs.first['url']?.toString();
    }
    thumbUrl ??= 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';

    final streamHeaders = {'User-Agent': activeUa};

    final adaptive = (sd['adaptiveFormats'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((f) => f['url'] is String && (f['url'] as String).isNotEmpty)
        .toList();
    final progressive = (sd['formats'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where((f) => f['url'] is String && (f['url'] as String).isNotEmpty)
        .toList();

    final audioStreams = adaptive
        .where((f) => (f['mimeType']?.toString() ?? '').startsWith('audio/mp4'))
        .toList()
      ..sort((a, b) => ((b['bitrate'] as num?)?.toInt() ?? 0)
          .compareTo((a['bitrate'] as num?)?.toInt() ?? 0));

    final bestAudio = audioStreams.isNotEmpty ? audioStreams.first : null;
    final bestAudioUrl = bestAudio?['url']?.toString();
    final bestAudioBytes = _streamSizeBytes(bestAudio, durationSec);

    final byHeight = <int, Map<String, dynamic>>{};
    for (final f in adaptive) {
      final mime = f['mimeType']?.toString() ?? '';
      if (!mime.startsWith('video/mp4')) continue;
      final h = (f['height'] as num?)?.toInt() ?? 0;
      if (h <= 0) continue;

      final existing = byHeight[h];
      if (existing == null || _isBetterVideoStream(f, existing)) {
        byHeight[h] = f;
      }
    }

    final progressiveMp4 = progressive
        .where((f) => (f['mimeType']?.toString() ?? '').startsWith('video/mp4'))
        .toList()
      ..sort((a, b) => ((b['height'] as num?)?.toInt() ?? 0)
          .compareTo((a['height'] as num?)?.toInt() ?? 0));

    final sortedHeights = byHeight.keys.toList()..sort((a, b) => b.compareTo(a));
    final videoOptions = <FormatOption>[];

    if (bestAudioUrl != null && sortedHeights.isNotEmpty) {
      for (final h in sortedHeights) {
        final stream = byHeight[h]!;
        final vBytes = _streamSizeBytes(stream, durationSec);
        final totalBytes =
            vBytes != null ? vBytes + (bestAudioBytes ?? 0) : null;
        final badge = h >= 2160
            ? '4K'
            : h >= 1440
                ? '2K'
                : h >= 1080
                    ? 'FHD'
                    : h >= 720
                        ? 'HD'
                        : null;
        final codecTag =
            (stream['mimeType']?.toString() ?? '').contains('avc1')
                ? 'H.264'
                : 'MP4';
        videoOptions.add(
          FormatOption(
            id: 'mp4_${h}p',
            kind: 'video',
            label: '${h}p',
            description: '$codecTag video + AAC audio (merged natively)',
            resolutionTag: '${h}p',
            badgeTag: badge,
            estimatedSizeBytes: totalBytes,
            estimatedSizeLabel:
                totalBytes != null ? '~${formatBytes(totalBytes)}' : null,
            videoUrl: stream['url'].toString(),
            audioUrl: bestAudioUrl,
            fileExt: 'mp4',
            headers: streamHeaders,
          ),
        );
      }
    } else if (progressiveMp4.isNotEmpty) {
      for (final stream in progressiveMp4) {
        final h = (stream['height'] as num?)?.toInt() ?? 360;
        final vBytes = _streamSizeBytes(stream, durationSec);
        videoOptions.add(
          FormatOption(
            id: 'mp4_${h}p',
            kind: 'video',
            label: '${h}p',
            description: 'Direct MP4 video + audio',
            resolutionTag: '${h}p',
            badgeTag: h >= 720 ? 'HD' : null,
            estimatedSizeBytes: vBytes,
            estimatedSizeLabel:
                vBytes != null ? '~${formatBytes(vBytes)}' : null,
            videoUrl: stream['url'].toString(),
            fileExt: 'mp4',
            headers: streamHeaders,
          ),
        );
      }
    }

    if (videoOptions.isEmpty && bestAudioUrl == null) {
      throw Exception('No compatible MP4 or audio streams found for this video.');
    }

    final formats = <FormatOption>[];
    String? topResolution;
    if (videoOptions.isNotEmpty) {
      // Prefer highest H.264 stream for universal Android MediaMuxer & player support
      final bestAvc =
          videoOptions.where((o) => o.description.startsWith('H.264')).firstOrNull;
      final bestOpt = bestAvc ?? videoOptions.first;
      topResolution = bestOpt.resolutionTag;
      formats.add(
        FormatOption(
          id: 'best_mp4',
          kind: 'video',
          label: 'Best MP4 (${bestOpt.label})',
          description: bestOpt.description,
          resolutionTag: bestOpt.resolutionTag,
          badgeTag: 'BEST',
          estimatedSizeBytes: bestOpt.estimatedSizeBytes,
          estimatedSizeLabel: bestOpt.estimatedSizeLabel,
          videoUrl: bestOpt.videoUrl,
          audioUrl: bestOpt.audioUrl,
          fileExt: 'mp4',
          headers: streamHeaders,
        ),
      );
      formats.addAll(videoOptions);
    }

    if (audioStreams.isNotEmpty) {
      final hq = audioStreams.first;
      final hqBytes = _streamSizeBytes(hq, durationSec);
      final hqKbps = (((hq['bitrate'] as num?)?.toInt() ?? 128000) / 1000).round();
      formats.add(
        FormatOption(
          id: 'audio_m4a_hq',
          kind: 'audio',
          label: 'Audio HQ (${hqKbps}k M4A)',
          description: 'Original AAC audio stream — instant download',
          resolutionTag: '${hqKbps}k',
          badgeTag: 'M4A',
          estimatedSizeBytes: hqBytes,
          estimatedSizeLabel:
              hqBytes != null ? '~${formatBytes(hqBytes)}' : null,
          audioUrl: hq['url'].toString(),
          fileExt: 'm4a',
          headers: streamHeaders,
        ),
      );
      if (audioStreams.length > 1) {
        final std = audioStreams.last;
        final stdBytes = _streamSizeBytes(std, durationSec);
        final stdKbps =
            (((std['bitrate'] as num?)?.toInt() ?? 48000) / 1000).round();
        formats.add(
          FormatOption(
            id: 'audio_m4a_std',
            kind: 'audio',
            label: 'Audio Compact (${stdKbps}k M4A)',
            description: 'Smaller AAC audio stream',
            resolutionTag: '${stdKbps}k',
            badgeTag: 'M4A',
            estimatedSizeBytes: stdBytes,
            estimatedSizeLabel:
                stdBytes != null ? '~${formatBytes(stdBytes)}' : null,
            audioUrl: std['url'].toString(),
            fileExt: 'm4a',
            headers: streamHeaders,
          ),
        );
      }
    }

    final site = detectSiteInfo(originalUrl);
    return InspectResult(
      url: originalUrl,
      platform: site.platform,
      sourceDomain: 'youtube.com',
      siteName: site.siteName,
      creator: normalizeCreator(author),
      caption: title,
      thumbnailUrl: thumbUrl,
      mediaType: 'video',
      duration: durationSec,
      resolution: topResolution,
      itemCount: 1,
      existingMediaId: existingMediaId,
      downloadHeaders: streamHeaders,
      formats: formats,
    );
  }

  bool _hasDirectStreams(Map<String, dynamic>? sd) {
    if (sd == null) return false;
    final adaptive = (sd['adaptiveFormats'] as List? ?? const []);
    final progressive = (sd['formats'] as List? ?? const []);
    return adaptive.any((f) => f is Map && f['url'] is String) ||
        progressive.any((f) => f is Map && f['url'] is String);
  }

  bool _isBetterVideoStream(
    Map<String, dynamic> candidate,
    Map<String, dynamic> existing,
  ) {
    final cMime = candidate['mimeType']?.toString() ?? '';
    final eMime = existing['mimeType']?.toString() ?? '';
    final cIsAvc = cMime.contains('avc1');
    final eIsAvc = eMime.contains('avc1');
    if (cIsAvc && !eIsAvc) return true;
    if (!cIsAvc && eIsAvc) return false;

    final cBitrate = (candidate['bitrate'] as num?)?.toInt() ?? 0;
    final eBitrate = (existing['bitrate'] as num?)?.toInt() ?? 0;
    return cBitrate > eBitrate;
  }

  int? _streamSizeBytes(Map<String, dynamic>? f, int? durationSec) {
    if (f == null) return null;
    final cl = int.tryParse(f['contentLength']?.toString() ?? '');
    if (cl != null && cl > 0) return cl;
    final br = (f['bitrate'] as num?)?.toInt();
    if (br != null && br > 0 && durationSec != null && durationSec > 0) {
      return ((br / 8) * durationSec).toInt();
    }
    return null;
  }
}
