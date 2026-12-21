import 'format_option.dart';

class InspectResult {
  const InspectResult({
    required this.url,
    required this.platform,
    required this.sourceDomain,
    required this.siteName,
    required this.creator,
    required this.caption,
    required this.mediaType,
    required this.formats,
    this.resolvedStreamUrl,
    this.referer,
    this.thumbnailUrl,
    this.duration,
    this.resolution,
    this.itemCount = 1,
    this.subtitlesAvailable = false,
    this.existingMediaId,
    this.imageUrls = const [],
    this.downloadHeaders = const {},
    this.playlistVideoUrls = const [],
  });

  final String url;
  final String? resolvedStreamUrl;
  final String? referer;
  final String platform;
  final String sourceDomain;
  final String siteName;
  final String creator;
  final String caption;
  final String? thumbnailUrl;
  final String mediaType; // video | image | carousel | audio
  final int? duration;
  final String? resolution;
  final int itemCount;
  final bool subtitlesAvailable;
  final String? existingMediaId;
  final List<FormatOption> formats;

  /// Full-resolution image URLs for single photos, carousels, and YT community posts.
  final List<String> imageUrls;

  /// Default HTTP headers for downloading streams/images belonging to this result.
  final Map<String, String> downloadHeaders;

  /// Individual video URLs when the pasted link is a YouTube playlist.
  final List<String> playlistVideoUrls;

  InspectResult copyWith({
    String? url,
    String? resolvedStreamUrl,
    String? referer,
    String? platform,
    String? sourceDomain,
    String? siteName,
    String? creator,
    String? caption,
    String? thumbnailUrl,
    String? mediaType,
    int? duration,
    String? resolution,
    int? itemCount,
    bool? subtitlesAvailable,
    String? existingMediaId,
    List<FormatOption>? formats,
    List<String>? imageUrls,
    Map<String, String>? downloadHeaders,
    List<String>? playlistVideoUrls,
  }) {
    return InspectResult(
      url: url ?? this.url,
      resolvedStreamUrl: resolvedStreamUrl ?? this.resolvedStreamUrl,
      referer: referer ?? this.referer,
      platform: platform ?? this.platform,
      sourceDomain: sourceDomain ?? this.sourceDomain,
      siteName: siteName ?? this.siteName,
      creator: creator ?? this.creator,
      caption: caption ?? this.caption,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      mediaType: mediaType ?? this.mediaType,
      duration: duration ?? this.duration,
      resolution: resolution ?? this.resolution,
      itemCount: itemCount ?? this.itemCount,
      subtitlesAvailable: subtitlesAvailable ?? this.subtitlesAvailable,
      existingMediaId: existingMediaId ?? this.existingMediaId,
      formats: formats ?? this.formats,
      imageUrls: imageUrls ?? this.imageUrls,
      downloadHeaders: downloadHeaders ?? this.downloadHeaders,
      playlistVideoUrls: playlistVideoUrls ?? this.playlistVideoUrls,
    );
  }

  factory InspectResult.fromJson(Map<String, dynamic> json) {
    final rawFormats = json['formats'] as List<dynamic>? ?? const [];
    final rawImages = json['image_urls'] as List<dynamic>? ?? const [];
    final rawPlaylist = json['playlist_video_urls'] as List<dynamic>? ?? const [];
    final rawHeaders = json['download_headers'];
    return InspectResult(
      url: json['url'] as String? ?? '',
      resolvedStreamUrl: json['resolved_stream_url'] as String?,
      referer: json['referer'] as String?,
      platform: json['platform'] as String? ?? 'other',
      sourceDomain: json['source_domain'] as String? ?? '',
      siteName: json['site_name'] as String? ?? '',
      creator: json['creator'] as String? ?? '@unknown',
      caption: json['caption'] as String? ?? 'Untitled Media',
      thumbnailUrl: json['thumbnail_url'] as String?,
      mediaType: json['media_type'] as String? ?? 'video',
      duration: (json['duration'] as num?)?.toInt(),
      resolution: json['resolution'] as String?,
      itemCount: (json['item_count'] as num?)?.toInt() ?? 1,
      subtitlesAvailable: json['subtitles_available'] as bool? ?? false,
      existingMediaId: json['existing_media_id'] as String?,
      formats: rawFormats
          .whereType<Map<String, dynamic>>()
          .map(FormatOption.fromJson)
          .toList(),
      imageUrls: rawImages.map((e) => e.toString()).toList(),
      downloadHeaders: rawHeaders is Map
          ? rawHeaders.map((k, v) => MapEntry(k.toString(), v.toString()))
          : const {},
      playlistVideoUrls: rawPlaylist.map((e) => e.toString()).toList(),
    );
  }
}
