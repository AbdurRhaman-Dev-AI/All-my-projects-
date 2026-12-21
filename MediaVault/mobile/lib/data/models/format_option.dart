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

  factory FormatOption.fromJson(Map<String, dynamic> json) {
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
    );
  }
}
