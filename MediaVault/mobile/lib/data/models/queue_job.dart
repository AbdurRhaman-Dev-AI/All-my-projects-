enum QueueStatus {
  queued,
  downloading,
  processing,
  completed,
  failed;

  bool get isActive =>
      this == queued || this == downloading || this == processing;

  String get label {
    switch (this) {
      case QueueStatus.queued:
        return 'Queued';
      case QueueStatus.downloading:
        return 'Downloading';
      case QueueStatus.processing:
        return 'Processing';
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

  factory QueueJob.fromJson(Map<String, dynamic> json) {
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
    );
  }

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
    );
  }
}
