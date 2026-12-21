import '../../core/utils/formatters.dart';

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
    this.extractAudioOnly = false,
    this.width,
    this.height,
    this.bitrateKbps,
    this.customImageUrls,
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

  /// When true, the native downloader downloads [videoUrl] and extracts its
  /// audio track into a standalone `.m4a` file using Android MediaMuxer.
  final bool extractAudioOnly;

  /// Optional media dimensions and bitrate for clear resolution + size display.
  final int? width;
  final int? height;
  final int? bitrateKbps;

  /// Optional per-format image URLs (e.g. Original vs 736px vs 474px on Pinterest).
  final List<String>? customImageUrls;

  /// Clean aspect ratio string (e.g. `16:9`, `9:16`, `4:5`, `1:1`) derived
  /// from [width] and [height], snapping near-standard ratios cleanly.
  String? get aspectRatioLabel {
    final w = width;
    final h = height;
    if (w == null || h == null || w <= 0 || h <= 0) return null;
    final r = w / h;
    const standards = <(double, String)>[
      (16 / 9, '16:9'),
      (9 / 16, '9:16'),
      (4 / 5, '4:5'),
      (5 / 4, '5:4'),
      (1.0, '1:1'),
      (4 / 3, '4:3'),
      (3 / 4, '3:4'),
      (2 / 3, '2:3'),
      (3 / 2, '3:2'),
      (21 / 9, '21:9'),
    ];
    for (final (ratio, label) in standards) {
      if ((r - ratio).abs() / ratio <= 0.04) return label;
    }
    int gcd(int a, int b) => b == 0 ? a : gcd(b, a % b);
    final g = gcd(w, h);
    final rw = w ~/ g;
    final rh = h ~/ g;
    if (rw <= 32 && rh <= 32) return '$rw:$rh';
    return '${r.toStringAsFixed(2)}:1';
  }

  /// Human-readable spec line combining resolution/dimensions/ratio/bitrate + size.
  String get displaySpecs {
    final parts = <String>[];
    if (width != null && height != null && width! > 0 && height! > 0) {
      final ratio = aspectRatioLabel;
      parts.add(ratio != null ? '$width×$height ($ratio)' : '$width×$height');
    } else if (resolutionTag != null &&
        resolutionTag!.isNotEmpty &&
        resolutionTag != 'MP4' &&
        resolutionTag != 'JPG' &&
        resolutionTag != 'M4A' &&
        resolutionTag != 'MP3' &&
        resolutionTag != 'ORIG') {
      parts.add(resolutionTag!);
    }
    if (bitrateKbps != null && bitrateKbps! > 0) {
      parts.add('$bitrateKbps kbps');
    }
    if (estimatedSizeLabel != null && estimatedSizeLabel!.trim().isNotEmpty) {
      parts.add(estimatedSizeLabel!.trim());
    } else if (estimatedSizeBytes != null && estimatedSizeBytes! > 0) {
      parts.add('~${formatBytes(estimatedSizeBytes)}');
    } else {
      parts.add('Size on download');
    }
    return parts.join(' · ');
  }

  FormatOption copyWith({
    String? id,
    String? kind,
    String? label,
    String? description,
    String? resolutionTag,
    String? badgeTag,
    int? estimatedSizeBytes,
    String? estimatedSizeLabel,
    bool? available,
    String? videoUrl,
    String? audioUrl,
    String? fileExt,
    Map<String, String>? headers,
    bool? extractAudioOnly,
    int? width,
    int? height,
    int? bitrateKbps,
    List<String>? customImageUrls,
  }) {
    return FormatOption(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      label: label ?? this.label,
      description: description ?? this.description,
      resolutionTag: resolutionTag ?? this.resolutionTag,
      badgeTag: badgeTag ?? this.badgeTag,
      estimatedSizeBytes: estimatedSizeBytes ?? this.estimatedSizeBytes,
      estimatedSizeLabel: estimatedSizeLabel ?? this.estimatedSizeLabel,
      available: available ?? this.available,
      videoUrl: videoUrl ?? this.videoUrl,
      audioUrl: audioUrl ?? this.audioUrl,
      fileExt: fileExt ?? this.fileExt,
      headers: headers ?? this.headers,
      extractAudioOnly: extractAudioOnly ?? this.extractAudioOnly,
      width: width ?? this.width,
      height: height ?? this.height,
      bitrateKbps: bitrateKbps ?? this.bitrateKbps,
      customImageUrls: customImageUrls ?? this.customImageUrls,
    );
  }

  factory FormatOption.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final rawCustomImgs = json['custom_image_urls'] as List?;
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
      extractAudioOnly: json['extract_audio_only'] as bool? ?? false,
      width: (json['width'] as num?)?.toInt(),
      height: (json['height'] as num?)?.toInt(),
      bitrateKbps: (json['bitrate_kbps'] as num?)?.toInt(),
      customImageUrls: rawCustomImgs?.map((e) => e.toString()).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'label': label,
        'description': description,
        'resolution_tag': resolutionTag,
        'badge_tag': badgeTag,
        'estimated_size_bytes': estimatedSizeBytes,
        'estimated_size_label': estimatedSizeLabel,
        'available': available,
        'video_url': videoUrl,
        'audio_url': audioUrl,
        'file_ext': fileExt,
        'headers': headers,
        'extract_audio_only': extractAudioOnly,
        'width': width,
        'height': height,
        'bitrate_kbps': bitrateKbps,
        if (customImageUrls != null) 'custom_image_urls': customImageUrls,
      };
}
