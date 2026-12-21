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
    this.onDownloadPlaylist,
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
  final Future<void> Function(String formatId)? onDownloadPlaylist;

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

  Future<void> _confirmPlaylist() async {
    if (_submitting || widget.onDownloadPlaylist == null) return;
    setState(() => _submitting = true);
    try {
      await widget.onDownloadPlaylist!(_selectedFormat);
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
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  // Preview Header
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 72,
                          height: 90,
                          child: widget.result.thumbnailUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: widget.result.thumbnailUrl!,
                                  memCacheWidth: 240,
                                  httpHeaders: const {
                                    'Referrer-Policy': 'no-referrer'
                                  },
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => Container(
                                    color: scheme.surfaceContainerHigh,
                                    child: const Icon(Icons.movie_rounded, size: 26),
                                  ),
                                )
                              : Container(
                                  color: scheme.surfaceContainerHigh,
                                  child: const Icon(Icons.movie_rounded, size: 26),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 5,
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
                                    label: widget.result.playlistVideoUrls.length > 1
                                        ? '${widget.result.playlistVideoUrls.length} videos'
                                        : '${widget.result.itemCount} items',
                                    color: AppColors.primary,
                                    uppercase: false,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            Text(
                              widget.result.caption,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w600,
                                height: 1.28,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.result.creator,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 13.5,
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  if (widget.result.existingMediaId != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: AppColors.warning,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Already in Vault — you can download again anytime.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (widget.onDownloadPlaylist != null &&
                      widget.result.playlistVideoUrls.length > 1) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _submitting ? null : _confirmPlaylist,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: AppColors.primary),
                          foregroundColor: AppColors.primary,
                        ),
                        icon: const Icon(Icons.playlist_add_rounded, size: 20),
                        label: Text(
                          'Queue Full Playlist (${widget.result.playlistVideoUrls.length} videos)',
                        ),
                      ),
                    ),
                  ],

                  if (videoFormats.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _SectionLabel(
                      icon: Icons.videocam_outlined,
                      text: 'Video (${videoFormats.length})',
                    ),
                    const SizedBox(height: 8),
                    for (final fmt in videoFormats) ...[
                      _FormatRow(
                        option: fmt,
                        selected: _selectedFormat == fmt.id,
                        submitting: _submitting,
                        onSelect: () => _selectFormat(fmt.id),
                        onQuickDownload: () => _confirm(fmt.id),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],

                  if (audioFormats.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _SectionLabel(
                      icon: Icons.music_note_outlined,
                      text: 'Audio (${audioFormats.length})',
                    ),
                    const SizedBox(height: 8),
                    for (final fmt in audioFormats) ...[
                      _FormatRow(
                        option: fmt,
                        selected: _selectedFormat == fmt.id,
                        submitting: _submitting,
                        onSelect: () => _selectFormat(fmt.id),
                        onQuickDownload: () => _confirm(fmt.id),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],

                  if (imageFormats.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _SectionLabel(
                      icon: Icons.collections_outlined,
                      text: 'Image (${imageFormats.length})',
                    ),
                    const SizedBox(height: 8),
                    for (final fmt in imageFormats) ...[
                      _FormatRow(
                        option: fmt,
                        selected: _selectedFormat == fmt.id,
                        submitting: _submitting,
                        onSelect: () => _selectFormat(fmt.id),
                        onQuickDownload: () => _confirm(fmt.id),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],

                  if (widget.result.mediaType == 'video' &&
                      widget.result.subtitlesAvailable) ...[
                    const SizedBox(height: 6),
                    SwitchListTile(
                      value: _downloadSubtitles,
                      onChanged: (v) => setState(() => _downloadSubtitles = v),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Include subtitles (.srt / .vtt)'),
                    ),
                  ],

                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ActionChip(
                      avatar: Icon(
                        _showMetaFields
                            ? Icons.expand_less_rounded
                            : Icons.label_outline_rounded,
                        size: 18,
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
                            padding: const EdgeInsets.only(top: 10),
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
                                    const SizedBox(width: 8),
                                    IconButton.filledTonal(
                                      onPressed: _addTag,
                                      icon: const Icon(Icons.add_rounded, size: 20),
                                    ),
                                  ],
                                ),
                                if (_tags.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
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
                                const SizedBox(height: 10),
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

            // Sticky bottom bar
            SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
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
                            size: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Save: ${_folderLabel ?? "Downloads/MediaVault"}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.monoStyle(
                                fontSize: 12,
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
                            child: const Text(
                              'Change',
                              style: TextStyle(fontSize: 14),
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
                                width: 17,
                                height: 17,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.download_rounded, size: 20),
                        label: Text(
                          _submitting
                              ? 'Queueing...'
                              : 'Download ${humanizeFormatId(_selectedFormat)}',
                          style: const TextStyle(fontSize: 15),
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
        Icon(icon, size: 17, color: AppColors.primary),
        const SizedBox(width: 7),
        Text(
          text.toUpperCase(),
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 13,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w700,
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
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: 0.14)
              : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.primary : scheme.outlineVariant,
            width: selected ? 1.25 : 0.9,
          ),
        ),
        child: Row(
          children: [
            StatusPill(
              label: kindLabel,
              color: AppColors.primary,
            ),
            const SizedBox(width: 10),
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
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                      if (option.badgeTag != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          option.badgeTag!,
                          style: AppTheme.monoStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    option.displaySpecs,
                    style: AppTheme.monoStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              onPressed: submitting ? null : onQuickDownload,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.success.withValues(alpha: 0.18),
                foregroundColor: AppColors.success,
                minimumSize: const Size(38, 38),
              ),
              tooltip: 'Download now',
              icon: const Icon(Icons.download_rounded, size: 19),
            ),
          ],
        ),
      ),
    );
  }
}
