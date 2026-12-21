class FormatOption {
  const FormatOption({
    required this.id,
    required this.kind,
    required this.label,
    required this.description,
    this.resolutionTag,
    this.badgeTag,
    this.estimatedSizeBytes,
    this.estimatedSizeLabel,
    this.available = true,
    this.videoUrl,
    this.audioUrl,
    this.fileExt = 'mp4',
    this.headers = const {},
  });

  final String id;
  final String kind; // video | audio | image
  final String label;
  final String description;
  final String? resolutionTag;
  final String? badgeTag;
  final int? estimatedSizeBytes;
  final String? estimatedSizeLabel;
  final bool available;

  /// Direct MP4/video URL (or muxed stream URL when [audioUrl] is null).
  final String? videoUrl;

  /// Separate AAC/M4A audio URL to mux with [videoUrl] via hardware MediaMuxer,
  /// OR the direct audio URL when [kind] == 'audio'.
  final String? audioUrl;

  /// Target file extension without leading dot (e.g. 'mp4', 'm4a', 'mp3', 'jpg').
  final String fileExt;

  /// Optional HTTP headers (User-Agent, Referer, Cookie) required by the CDN.
  final Map<String, String> headers;

  factory FormatOption.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    return FormatOption(
      id: json['id'] as String? ?? 'best_mp4',
      kind: json['kind'] as String? ?? 'video',
      label: json['label'] as String? ?? 'Best MP4',
      description: json['description'] as String? ?? '',
      resolutionTag: json['resolution_tag'] as String?,
      badgeTag: json['badge_tag'] as String?,
      estimatedSizeBytes: (json['estimated_size_bytes'] as num?)?.toInt(),
      estimatedSizeLabel: json['estimated_size_label'] as String?,
      available: json['available'] as bool? ?? true,
      videoUrl: json['video_url'] as String?,
      audioUrl: json['audio_url'] as String?,
      fileExt: json['file_ext'] as String? ?? 'mp4',
      headers: rawHeaders is Map
          ? rawHeaders.map((k, v) => MapEntry(k.toString(), v.toString()))
          : const {},
    );
  }
}
