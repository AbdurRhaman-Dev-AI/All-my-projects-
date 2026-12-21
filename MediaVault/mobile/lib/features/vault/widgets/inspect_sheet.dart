import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../app/theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/format_option.dart';
import '../../../data/models/inspect_result.dart';
import '../../../shared/widgets/platform_chip.dart';
import '../../../shared/widgets/status_pill.dart';

class InspectSheet extends StatefulWidget {
  const InspectSheet({
    super.key,
    required this.result,
    required this.defaultFormat,
    required this.onDownload,
    this.saveFolderLabel,
    this.folderLabelResolver,
    this.onChangeFolder,
  });

  final InspectResult result;
  final String defaultFormat;
  final String? saveFolderLabel;
  final String Function(String mediaType)? folderLabelResolver;
  final Future<String?> Function(String mediaType)? onChangeFolder;
  final Future<void> Function({
    required String formatId,
    required List<String> tags,
    required String notes,
    required bool downloadSubtitles,
  }) onDownload;

  @override
  State<InspectSheet> createState() => _InspectSheetState();
}

class _InspectSheetState extends State<InspectSheet> {
  late String _selectedFormat;
  String? _folderLabel;
  bool _downloadSubtitles = false;
  bool _showMetaFields = false;
  bool _submitting = false;
  final TextEditingController _tagsController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final List<String> _tags = [];

  @override
  void initState() {
    super.initState();
    final ids = widget.result.formats.map((f) => f.id).toSet();
    if (ids.contains(widget.defaultFormat)) {
      _selectedFormat = widget.defaultFormat;
    } else if (widget.defaultFormat.startsWith('audio_')) {
      final audio = widget.result.formats.where((f) => f.kind == 'audio');
      _selectedFormat = audio.isNotEmpty
          ? audio.first.id
          : (widget.result.formats.isNotEmpty
              ? widget.result.formats.first.id
              : 'best_mp4');
    } else if (widget.result.formats.isNotEmpty) {
      _selectedFormat = widget.result.formats.first.id;
    } else {
      _selectedFormat = 'best_mp4';
    }
    _folderLabel = _resolveFolderFor(_selectedFormat);
  }

  String _selectedKind(String formatId) {
    final fmt =
        widget.result.formats.where((f) => f.id == formatId).firstOrNull;
    return fmt?.kind ?? widget.result.mediaType;
  }

  String? _resolveFolderFor(String formatId) {
    final kind = _selectedKind(formatId);
    if (widget.folderLabelResolver != null) {
      return widget.folderLabelResolver!(kind);
    }
    return widget.saveFolderLabel;
  }

  void _selectFormat(String formatId) {
    setState(() {
      _selectedFormat = formatId;
      _folderLabel = _resolveFolderFor(formatId);
    });
  }

  @override
  void dispose() {
    _tagsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _addTag() {
    final cleaned = _tagsController.text.trim().replaceFirst('#', '');
    if (cleaned.isNotEmpty && !_tags.contains(cleaned)) {
      setState(() {
        _tags.add(cleaned);
        _tagsController.clear();
      });
    }
  }

  Future<void> _confirm(String formatId) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.onDownload(
        formatId: formatId,
        tags: _tags,
        notes: _notesController.text.trim(),
        downloadSubtitles: _downloadSubtitles,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final videoFormats =
        widget.result.formats.where((f) => f.kind == 'video').toList();
    final audioFormats =
        widget.result.formats.where((f) => f.kind == 'audio').toList();
    final imageFormats =
        widget.result.formats.where((f) => f.kind == 'image').toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.68,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                children: [
                  // Compact Preview Header
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: SizedBox(
                          width: 66,
                          height: 82,
                          child: widget.result.thumbnailUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: widget.result.thumbnailUrl!,
                                  memCacheWidth: 220,
                                  httpHeaders: const {
                                    'Referrer-Policy': 'no-referrer'
                                  },
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => Container(
                                    color: scheme.surfaceContainerHigh,
                                    child: const Icon(Icons.movie_rounded, size: 22),
                                  ),
                                )
                              : Container(
                                  color: scheme.surfaceContainerHigh,
                                  child: const Icon(Icons.movie_rounded, size: 22),
                                ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 5,
                              runSpacing: 4,
                              children: [
                                PlatformChip(
                                  platform: widget.result.platform,
                                  siteName: widget.result.siteName,
                                ),
                                if (widget.result.duration != null)
                                  StatusPill(
                                    label: formatDuration(widget.result.duration),
                                    uppercase: false,
                                  ),
                                if (widget.result.itemCount > 1)
                                  StatusPill(
                                    label: '${widget.result.itemCount} items',
                                    color: AppColors.primary,
                                    uppercase: false,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              widget.result.caption,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.result.creator,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (widget.result.existingMediaId != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              'Already saved in your Vault.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (videoFormats.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    const _SectionLabel(
                      icon: Icons.videocam_outlined,
                      text: 'Video Quality',
                    ),
                    const SizedBox(height: 6),
                    for (final fmt in videoFormats) ...[
                      _FormatRow(
                        option: fmt,
                        selected: _selectedFormat == fmt.id,
                        submitting: _submitting,
                        onSelect: () => _selectFormat(fmt.id),
                        onQuickDownload: () => _confirm(fmt.id),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],

                  if (audioFormats.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const _SectionLabel(
                      icon: Icons.music_note_outlined,
                      text: 'Audio Only',
                    ),
                    const SizedBox(height: 6),
                    for (final fmt in audioFormats) ...[
                      _FormatRow(
                        option: fmt,
                        selected: _selectedFormat == fmt.id,
                        submitting: _submitting,
                        onSelect: () => _selectFormat(fmt.id),
                        onQuickDownload: () => _confirm(fmt.id),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],

                  if (imageFormats.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const _SectionLabel(
                      icon: Icons.collections_outlined,
                      text: 'Images / Carousel',
                    ),
                    const SizedBox(height: 6),
                    for (final fmt in imageFormats) ...[
                      _FormatRow(
                        option: fmt,
                        selected: _selectedFormat == fmt.id,
                        submitting: _submitting,
                        onSelect: () => _selectFormat(fmt.id),
                        onQuickDownload: () => _confirm(fmt.id),
                      ),
                      const SizedBox(height: 6),
                    ],
                  ],

                  if (widget.result.mediaType == 'video' &&
                      widget.result.subtitlesAvailable) ...[
                    const SizedBox(height: 4),
                    SwitchListTile(
                      value: _downloadSubtitles,
                      onChanged: (v) => setState(() => _downloadSubtitles = v),
                      contentPadding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      title: const Text('Include subtitles (.srt / .vtt)'),
                    ),
                  ],

                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ActionChip(
                      avatar: Icon(
                        _showMetaFields
                            ? Icons.expand_less_rounded
                            : Icons.label_outline_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _showMetaFields
                            ? 'Hide tags & note'
                            : (_tags.isEmpty
                                ? 'Add tags or note'
                                : '${_tags.length} tag${_tags.length == 1 ? '' : 's'}'),
                      ),
                      onPressed: () =>
                          setState(() => _showMetaFields = !_showMetaFields),
                    ),
                  ),

                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: !_showMetaFields
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _tagsController,
                                        textInputAction: TextInputAction.done,
                                        onSubmitted: (_) => _addTag(),
                                        decoration: const InputDecoration(
                                          hintText: 'Add tag (e.g. music, 4k)',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton.filledTonal(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: _addTag,
                                      icon: const Icon(Icons.add_rounded, size: 18),
                                    ),
                                  ],
                                ),
                                if (_tags.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    children: _tags
                                        .map(
                                          (tag) => InputChip(
                                            label: Text('#$tag'),
                                            onDeleted: () => setState(
                                              () => _tags.remove(tag),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _notesController,
                                  maxLines: 2,
                                  decoration: const InputDecoration(
                                    hintText: 'Optional note...',
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ],
              ),
            ),

            // Compact sticky bottom bar
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  border: Border(top: BorderSide(color: scheme.outlineVariant)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.onChangeFolder != null) ...[
                      Row(
                        children: [
                          Icon(
                            Icons.folder_outlined,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Save: ${_folderLabel ?? "Downloads/MediaVault"}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.monoStyle(
                                fontSize: 10,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () async {
                              final updated = await widget.onChangeFolder!(
                                _selectedKind(_selectedFormat),
                              );
                              if (updated != null && mounted) {
                                setState(() => _folderLabel = updated);
                              }
                            },
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            child: const Text(
                              'Change',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _submitting
                            ? null
                            : () => _confirm(_selectedFormat),
                        icon: _submitting
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 17),
                        label: Text(
                          _submitting
                              ? 'Queueing...'
                              : 'Download ${humanizeFormatId(_selectedFormat)}',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 5),
        Text(
          text.toUpperCase(),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _FormatRow extends StatelessWidget {
  const _FormatRow({
    required this.option,
    required this.selected,
    required this.submitting,
    required this.onSelect,
    required this.onQuickDownload,
  });

  final FormatOption option;
  final bool selected;
  final bool submitting;
  final VoidCallback onSelect;
  final VoidCallback onQuickDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final kindLabel = option.fileExt.isNotEmpty
        ? option.fileExt.toUpperCase()
        : (option.kind == 'audio'
            ? 'M4A'
            : option.kind == 'image'
                ? 'IMG'
                : 'MP4');

    return InkWell(
      onTap: onSelect,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : scheme.outlineVariant,
            width: selected ? 1.15 : 0.8,
          ),
        ),
        child: Row(
          children: [
            StatusPill(
              label: kindLabel,
              color: AppColors.primary,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          option.label,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      if (option.badgeTag != null) ...[
                        const SizedBox(width: 5),
                        Text(
                          option.badgeTag!,
                          style: AppTheme.monoStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    option.estimatedSizeLabel ?? 'Auto size',
                    style: AppTheme.monoStyle(
                      fontSize: 9.5,
                      color: scheme.outline,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              onPressed: submitting ? null : onQuickDownload,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.success.withValues(alpha: 0.16),
                foregroundColor: AppColors.success,
                minimumSize: const Size(32, 32),
              ),
              tooltip: 'Download now',
              icon: const Icon(Icons.download_rounded, size: 16),
            ),
          ],
        ),
      ),
    );
  }
}
