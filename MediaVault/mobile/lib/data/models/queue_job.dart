enum QueueStatus {
  queued,
  downloading,
  processing,
  paused,
  completed,
  failed;

  bool get isActive =>
      this == queued || this == downloading || this == processing;

  bool get isPaused => this == paused;

  bool get isInFlight => isActive || isPaused;

  String get label {
    switch (this) {
      case QueueStatus.queued:
        return 'Queued';
      case QueueStatus.downloading:
        return 'Downloading';
      case QueueStatus.processing:
        return 'Processing';
      case QueueStatus.paused:
        return 'Paused';
      case QueueStatus.completed:
        return 'Completed';
      case QueueStatus.failed:
        return 'Failed';
    }
  }

  static QueueStatus fromString(String? raw) {
    switch (raw?.toLowerCase()) {
      case 'downloading':
        return QueueStatus.downloading;
      case 'processing':
        return QueueStatus.processing;
      case 'paused':
        return QueueStatus.paused;
      case 'completed':
        return QueueStatus.completed;
      case 'failed':
        return QueueStatus.failed;
      default:
        return QueueStatus.queued;
    }
  }
}

class QueueJob {
  const QueueJob({
    required this.jobId,
    required this.url,
    required this.platform,
    required this.creator,
    required this.caption,
    required this.formatId,
    required this.status,
    required this.percent,
    required this.createdAt,
    this.sourceDomain = '',
    this.siteName = '',
    this.thumbnailUrl,
    this.speed,
    this.eta,
    this.error,
    this.mediaId,
    this.exportedPaths = const [],
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.mediaType = 'video',
    this.resolution,
    this.tags = const [],
    this.notes = '',
    this.downloadSpec,
  });

  final String jobId;
  final String url;
  final String platform;
  final String sourceDomain;
  final String siteName;
  final String creator;
  final String caption;
  final String? thumbnailUrl;
  final String formatId;
  final QueueStatus status;
  final double percent;
  final String? speed;
  final String? eta;
  final String? error;
  final String? mediaId;
  final List<String> exportedPaths;
  final DateTime createdAt;
  final int downloadedBytes;
  final int totalBytes;
  final String mediaType;
  final String? resolution;
  final List<String> tags;
  final String notes;
  final Map<String, dynamic>? downloadSpec;

  factory QueueJob.fromJson(Map<String, dynamic> json) {
    final rawSpec = json['download_spec'];
    return QueueJob(
      jobId: json['job_id'] as String? ?? '',
      url: json['url'] as String? ?? '',
      platform: json['platform'] as String? ?? 'other',
      sourceDomain: json['source_domain'] as String? ?? '',
      siteName: json['site_name'] as String? ?? '',
      creator: json['creator'] as String? ?? '@unknown',
      caption: json['caption'] as String? ?? 'Downloading...',
      thumbnailUrl: json['thumbnail_url'] as String?,
      formatId: json['format_id'] as String? ?? 'best_mp4',
      status: QueueStatus.fromString(json['status'] as String?),
      percent: (json['percent'] as num?)?.toDouble() ?? 0.0,
      speed: json['speed'] as String?,
      eta: json['eta'] as String?,
      error: json['error'] as String?,
      mediaId: json['media_id'] as String?,
      exportedPaths: (json['exported_paths'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.now(),
      downloadedBytes: (json['downloaded_bytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['total_bytes'] as num?)?.toInt() ?? 0,
      mediaType: json['media_type'] as String? ?? 'video',
      resolution: json['resolution'] as String?,
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      notes: json['notes'] as String? ?? '',
      downloadSpec: rawSpec is Map
          ? rawSpec.map((k, v) => MapEntry(k.toString(), v))
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'job_id': jobId,
        'url': url,
        'platform': platform,
        'source_domain': sourceDomain,
        'site_name': siteName,
        'creator': creator,
        'caption': caption,
        'thumbnail_url': thumbnailUrl,
        'format_id': formatId,
        'status': status.name,
        'percent': percent,
        'speed': speed,
        'eta': eta,
        'error': error,
        'media_id': mediaId,
        'exported_paths': exportedPaths,
        'created_at': createdAt.toUtc().toIso8601String(),
        'downloaded_bytes': downloadedBytes,
        'total_bytes': totalBytes,
        'media_type': mediaType,
        'resolution': resolution,
        'tags': tags,
        'notes': notes,
        if (downloadSpec != null) 'download_spec': downloadSpec,
      };

  QueueJob copyWith({
    String? creator,
    String? caption,
    String? thumbnailUrl,
    QueueStatus? status,
    double? percent,
    String? speed,
    bool clearSpeed = false,
    String? eta,
    bool clearEta = false,
    String? error,
    bool clearError = false,
    String? mediaId,
    List<String>? exportedPaths,
    int? downloadedBytes,
    int? totalBytes,
    String? mediaType,
    String? resolution,
    List<String>? tags,
    String? notes,
    Map<String, dynamic>? downloadSpec,
  }) {
    return QueueJob(
      jobId: jobId,
      url: url,
      platform: platform,
      sourceDomain: sourceDomain,
      siteName: siteName,
      creator: creator ?? this.creator,
      caption: caption ?? this.caption,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      formatId: formatId,
      status: status ?? this.status,
      percent: percent ?? this.percent,
      speed: clearSpeed ? null : (speed ?? this.speed),
      eta: clearEta ? null : (eta ?? this.eta),
      error: clearError ? null : (error ?? this.error),
      mediaId: mediaId ?? this.mediaId,
      exportedPaths: exportedPaths ?? this.exportedPaths,
      createdAt: createdAt,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      mediaType: mediaType ?? this.mediaType,
      resolution: resolution ?? this.resolution,
      tags: tags ?? this.tags,
      notes: notes ?? this.notes,
      downloadSpec: downloadSpec ?? this.downloadSpec,
    );
  }
}
