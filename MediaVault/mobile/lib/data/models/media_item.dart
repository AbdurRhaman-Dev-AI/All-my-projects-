class MediaItem {
  const MediaItem({
    required this.id,
    required this.platform,
    required this.sourceDomain,
    required this.siteName,
    required this.originalUrl,
    required this.creator,
    required this.caption,
    required this.mediaType,
    required this.filePaths,
    required this.fileSize,
    required this.tags,
    required this.notes,
    required this.createdAt,
    this.thumbnailPath,
    this.resolution,
    this.duration,
    this.exportedPaths = const [],
  });

  final String id;
  final String platform;
  final String sourceDomain;
  final String siteName;
  final String originalUrl;
  final String creator;
  final String caption;
  final String mediaType; // video | image | carousel | audio
  final List<String> filePaths;
  final String? thumbnailPath;
  final int fileSize;
  final String? resolution;
  final int? duration;
  final List<String> tags;
  final String notes;
  final DateTime createdAt;
  final List<String> exportedPaths;

  /// Primary media files excluding subtitle sidecars (.srt / .vtt).
  List<String> get primaryFilePaths {
    final mediaOnly = filePaths.where((p) {
      final lower = p.toLowerCase();
      return !lower.endsWith('.srt') && !lower.endsWith('.vtt');
    }).toList();
    return mediaOnly.isNotEmpty ? mediaOnly : filePaths;
  }

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    return MediaItem(
      id: json['id'] as String? ?? '',
      platform: json['platform'] as String? ?? 'other',
      sourceDomain: json['source_domain'] as String? ?? '',
      siteName: json['site_name'] as String? ?? '',
      originalUrl: json['original_url'] as String? ?? '',
      creator: json['creator'] as String? ?? '@unknown',
      caption: json['caption'] as String? ?? '',
      mediaType: json['media_type'] as String? ?? 'video',
      filePaths: (json['file_paths'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      thumbnailPath: json['thumbnail_path'] as String?,
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      resolution: json['resolution'] as String?,
      duration: (json['duration'] as num?)?.toInt(),
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      notes: json['notes'] as String? ?? '',
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      exportedPaths: (json['exported_paths'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'platform': platform,
        'source_domain': sourceDomain,
        'site_name': siteName,
        'original_url': originalUrl,
        'creator': creator,
        'caption': caption,
        'media_type': mediaType,
        'file_paths': filePaths,
        'thumbnail_path': thumbnailPath,
        'file_size': fileSize,
        'resolution': resolution,
        'duration': duration,
        'tags': tags,
        'notes': notes,
        'created_at': createdAt.toUtc().toIso8601String(),
        'exported_paths': exportedPaths,
      };

  MediaItem copyWith({
    List<String>? tags,
    String? notes,
    String? thumbnailPath,
    List<String>? exportedPaths,
  }) {
    return MediaItem(
      id: id,
      platform: platform,
      sourceDomain: sourceDomain,
      siteName: siteName,
      originalUrl: originalUrl,
      creator: creator,
      caption: caption,
      mediaType: mediaType,
      filePaths: filePaths,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      fileSize: fileSize,
      resolution: resolution,
      duration: duration,
      tags: tags ?? this.tags,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      exportedPaths: exportedPaths ?? this.exportedPaths,
    );
  }
}

class PlatformFilterInfo {
  const PlatformFilterInfo({
    required this.platform,
    required this.sourceDomain,
    required this.siteName,
    required this.count,
  });

  final String platform;
  final String sourceDomain;
  final String siteName;
  final int count;

  factory PlatformFilterInfo.fromJson(Map<String, dynamic> json) {
    return PlatformFilterInfo(
      platform: json['platform'] as String? ?? 'other',
      sourceDomain: json['source_domain'] as String? ?? '',
      siteName: json['site_name'] as String? ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class LibraryStats {
  const LibraryStats({
    this.totalItems = 0,
    this.totalSizeBytes = 0,
    this.platforms = const [],
  });

  final int totalItems;
  final int totalSizeBytes;
  final List<PlatformFilterInfo> platforms;

  factory LibraryStats.fromJson(Map<String, dynamic> json) {
    final rawPlatforms = json['platforms'] as List<dynamic>? ?? const [];
    return LibraryStats(
      totalItems: (json['total_items'] as num?)?.toInt() ?? 0,
      totalSizeBytes: (json['total_size_bytes'] as num?)?.toInt() ?? 0,
      platforms: rawPlatforms
          .whereType<Map<String, dynamic>>()
          .map(PlatformFilterInfo.fromJson)
          .toList(),
    );
  }
}
