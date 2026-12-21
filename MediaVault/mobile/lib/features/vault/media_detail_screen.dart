import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/media_item.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/platform_chip.dart';
import '../../shared/widgets/status_pill.dart';
import '../../state/library_provider.dart';
import '../../state/settings_provider.dart';

class MediaDetailScreen extends ConsumerStatefulWidget {
  const MediaDetailScreen({super.key, required this.item});

  final MediaItem item;

  @override
  ConsumerState<MediaDetailScreen> createState() => _MediaDetailScreenState();
}

class _MediaDetailScreenState extends ConsumerState<MediaDetailScreen> {
  late MediaItem _item;
  VideoPlayerController? _videoController;
  bool _videoReady = false;
  int _carouselIndex = 0;

  bool _exporting = false;
  bool _savingMeta = false;

  late List<String> _tags;
  final TextEditingController _tagInput = TextEditingController();
  late final TextEditingController _notesInput;

  @override
  void initState() {
    super.initState();
    _item = widget.item;
    _tags = List<String>.from(_item.tags);
    _notesInput = TextEditingController(text: _item.notes);
    _initVideoIfNeeded();
  }

  Future<void> _initVideoIfNeeded() async {
    if (_item.mediaType != 'video' && _item.mediaType != 'audio') return;
    final files = _item.primaryFilePaths;
    if (files.isEmpty) return;

    final file = File(files.first);
    if (!await file.exists()) return;

    final controller = VideoPlayerController.file(file);
    _videoController = controller;
    try {
      await controller.initialize();
      // Do NOT call setState() on every frame tick; ValueListenableBuilder
      // updates only the overlay controls smoothly at 60/120fps.
      if (mounted) setState(() => _videoReady = true);
    } catch (_) {
      // Fallback UI handles unsupported codecs gracefully.
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _tagInput.dispose();
    _notesInput.dispose();
    super.dispose();
  }

  Future<void> _saveToDownloads({int? index}) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final files = _item.primaryFilePaths;
      final single =
          (index != null && index < files.length) ? files[index] : null;
      final customUri = ref.read(settingsProvider).folderUriFor(_item.mediaType);
      final saved = await ref
          .read(localVaultRepositoryProvider)
          .exportFilesToDownloads(
            files,
            mediaType: _item.mediaType,
            customTreeUri: customUri,
            indexOnlyPath: single,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              saved.isNotEmpty
                  ? 'Saved to ${saved.first}'
                  : 'No files found to save.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _shareMedia() async {
    final files = _item.primaryFilePaths;
    if (files.isNotEmpty && await File(files.first).exists()) {
      await Share.shareXFiles([XFile(files.first)], text: _item.caption);
    } else {
      await Share.share(_item.originalUrl);
    }
  }

  Future<void> _saveMeta() async {
    setState(() => _savingMeta = true);
    try {
      final updated = await ref.read(libraryProvider.notifier).updateItem(
            _item.id,
            tags: _tags,
            notes: _notesInput.text.trim(),
          );
      if (mounted) {
        setState(() => _item = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tags & notes saved')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingMeta = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete item?'),
        content: const Text(
          'This removes the file from your on-device Vault library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await ref.read(libraryProvider.notifier).deleteItem(_item.id);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Delete failed: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final files = _item.primaryFilePaths;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _item.creator,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _shareMedia,
            visualDensity: VisualDensity.compact,
            tooltip: 'Share',
            icon: const Icon(Icons.share_rounded, size: 19),
          ),
          IconButton(
            onPressed: _confirmDelete,
            visualDensity: VisualDensity.compact,
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline_rounded, size: 19),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          // Offline Local Media Preview
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              color: Colors.black,
              constraints: const BoxConstraints(minHeight: 200, maxHeight: 360),
              child: _buildPreview(files),
            ),
          ),

          const SizedBox(height: 12),

          // Primary Actions
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _exporting ? null : () => _saveToDownloads(),
                  icon: _exporting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_alt_rounded, size: 17),
                  label: Text(
                    files.length > 1 ? 'Save All' : 'Save to Downloads',
                  ),
                ),
              ),
              if (files.length > 1) ...[
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: _exporting
                      ? null
                      : () => _saveToDownloads(index: _carouselIndex),
                  child: const Text('This'),
                ),
              ],
              const SizedBox(width: 6),
              IconButton.outlined(
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  final uri = Uri.tryParse(_item.originalUrl);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                tooltip: 'Open original link',
                icon: const Icon(Icons.open_in_new_rounded, size: 17),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Metadata Card
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    PlatformChip(
                      platform: _item.platform,
                      siteName: _item.siteName,
                    ),
                    StatusPill(label: formatBytes(_item.fileSize)),
                    if (_item.resolution != null)
                      StatusPill(label: _item.resolution!, uppercase: false),
                    if (_item.duration != null)
                      StatusPill(
                        label: formatDuration(_item.duration),
                        uppercase: false,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _item.caption.isNotEmpty ? _item.caption : 'Untitled media',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Saved ${formatRelativeDate(_item.createdAt)}',
                  style: AppTheme.monoStyle(
                    fontSize: 12,
                    color: scheme.outline,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // Tags & Notes Editor
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TAGS & NOTES',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontSize: 13,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _tagInput,
                        onSubmitted: (_) => _addTag(),
                        decoration: const InputDecoration(
                          hintText: 'Add tag...',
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
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: _tags
                        .map(
                          (tag) => InputChip(
                            label: Text('#$tag'),
                            onDeleted: () => setState(() => _tags.remove(tag)),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: _notesInput,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Add notes about this media...',
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: _savingMeta ? null : _saveMeta,
                    child: Text(_savingMeta ? 'Saving...' : 'Save Changes'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _addTag() {
    final cleaned = _tagInput.text.trim().replaceFirst('#', '');
    if (cleaned.isNotEmpty && !_tags.contains(cleaned)) {
      setState(() {
        _tags.add(cleaned);
        _tagInput.clear();
      });
    }
  }

  Widget _buildPreview(List<String> files) {
    if (_item.mediaType == 'video' &&
        _videoReady &&
        _videoController != null) {
      final vc = _videoController!;
      return AspectRatio(
        aspectRatio: vc.value.aspectRatio > 0 ? vc.value.aspectRatio : 16 / 9,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Center(child: VideoPlayer(vc)),
            GestureDetector(
              onTap: () => vc.value.isPlaying ? vc.pause() : vc.play(),
              child: Container(
                color: Colors.transparent,
                alignment: Alignment.center,
                child: ValueListenableBuilder<VideoPlayerValue>(
                  valueListenable: vc,
                  builder: (_, val, __) => AnimatedOpacity(
                    opacity: val.isPlaying ? 0.0 : 1.0,
                    duration: const Duration(milliseconds: 160),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        size: 34,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            VideoProgressIndicator(
              vc,
              allowScrubbing: true,
              colors: const VideoProgressColors(
                playedColor: AppColors.primary,
                backgroundColor: Colors.white24,
                bufferedColor: Colors.white54,
              ),
            ),
          ],
        ),
      );
    }

    if (_item.mediaType == 'audio') {
      final vc = _videoController;
      return SizedBox(
        height: 170,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.graphic_eq_rounded,
              size: 46,
              color: AppColors.primary,
            ),
            const SizedBox(height: 12),
            if (_videoReady && vc != null)
              ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: vc,
                builder: (_, val, __) => Column(
                  children: [
                    IconButton.filled(
                      onPressed: () =>
                          val.isPlaying ? vc.pause() : vc.play(),
                      icon: Icon(
                        val.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatDuration(val.position.inSeconds)} / ${formatDuration(val.duration.inSeconds)}',
                      style: AppTheme.monoStyle(
                        fontSize: 10,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }

    if (files.isNotEmpty &&
        (_item.mediaType == 'image' || _item.mediaType == 'carousel')) {
      return SizedBox(
        height: 340,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            PageView.builder(
              itemCount: files.length,
              onPageChanged: (i) => setState(() => _carouselIndex = i),
              itemBuilder: (context, i) {
                return InteractiveViewer(
                  child: Image.file(
                    File(files[i]),
                    gaplessPlayback: true,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white38,
                      ),
                    ),
                  ),
                );
              },
            ),
            if (files.length > 1)
              Positioned(
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${_carouselIndex + 1} / ${files.length}',
                    style: AppTheme.monoStyle(
                      fontSize: 10.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final thumb = _item.thumbnailPath;
    if (thumb != null && thumb.isNotEmpty) {
      return Image.file(
        File(thumb),
        fit: BoxFit.contain,
        height: 260,
        errorBuilder: (_, __, ___) => const SizedBox(
          height: 200,
          child: Center(
            child: Icon(Icons.movie_outlined, size: 42, color: Colors.white38),
          ),
        ),
      );
    }

    return const SizedBox(
      height: 200,
      child: Center(
        child: Icon(Icons.movie_outlined, size: 42, color: Colors.white38),
      ),
    );
  }
}
