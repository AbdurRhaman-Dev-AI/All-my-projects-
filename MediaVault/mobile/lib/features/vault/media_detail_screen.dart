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
      controller.addListener(() {
        if (mounted) setState(() {});
      });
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
      final single = (index != null && index < files.length) ? files[index] : null;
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
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _shareMedia,
            tooltip: 'Share',
            icon: const Icon(Icons.share_rounded, size: 20),
          ),
          IconButton(
            onPressed: _confirmDelete,
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // Offline Local Media Preview
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Container(
              color: Colors.black,
              constraints: const BoxConstraints(minHeight: 220, maxHeight: 380),
              child: _buildPreview(files),
            ),
          ),

          const SizedBox(height: 16),

          // Primary Actions
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _exporting ? null : () => _saveToDownloads(),
                  icon: _exporting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_alt_rounded, size: 18),
                  label: Text(
                    files.length > 1 ? 'Save All to Downloads' : 'Save to Downloads',
                  ),
                ),
              ),
              if (files.length > 1) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: _exporting
                      ? null
                      : () => _saveToDownloads(index: _carouselIndex),
                  child: const Text('This'),
                ),
              ],
              const SizedBox(width: 8),
              IconButton.outlined(
                onPressed: () async {
                  final uri = Uri.tryParse(_item.originalUrl);
                  if (uri != null) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                tooltip: 'Open original link',
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Metadata Card
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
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
                const SizedBox(height: 12),
                Text(
                  _item.caption.isNotEmpty ? _item.caption : 'Untitled media',
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                ),
                const SizedBox(height: 8),
                Text(
                  'Saved ${formatRelativeDate(_item.createdAt)}',
                  style: AppTheme.monoStyle(
                    fontSize: 10,
                    color: scheme.outline,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Tags & Notes Editor
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TAGS & NOTES',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _tagInput,
                        onSubmitted: (_) => _addTag(),
                        decoration: const InputDecoration(
                          hintText: 'Add tag...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: _addTag,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                if (_tags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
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
                const SizedBox(height: 12),
                TextField(
                  controller: _notesInput,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Add notes about this media...',
                  ),
                ),
                const SizedBox(height: 12),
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
                child: AnimatedOpacity(
                  opacity: vc.value.isPlaying ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 36,
                      color: Colors.white,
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
        height: 200,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.graphic_eq_rounded,
              size: 56,
              color: AppColors.primary,
            ),
            const SizedBox(height: 16),
            if (_videoReady && vc != null)
              IconButton.filled(
                onPressed: () => vc.value.isPlaying ? vc.pause() : vc.play(),
                icon: Icon(
                  vc.value.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                ),
              ),
          ],
        ),
      );
    }

    if (files.isNotEmpty &&
        (_item.mediaType == 'image' || _item.mediaType == 'carousel')) {
      return SizedBox(
        height: 360,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            PageView.builder(
              itemCount: files.length,
              onPageChanged: (i) => setState(() => _carouselIndex = i),
              itemBuilder: (context, i) {
                final f = File(files[i]);
                if (!f.existsSync()) return const SizedBox.shrink();
                return InteractiveViewer(
                  child: Image.file(f, fit: BoxFit.contain),
                );
              },
            ),
            if (files.length > 1)
              Positioned(
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${_carouselIndex + 1} / ${files.length}',
                    style: AppTheme.monoStyle(
                      fontSize: 11,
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
    if (thumb != null && thumb.isNotEmpty && File(thumb).existsSync()) {
      return Image.file(File(thumb), fit: BoxFit.contain, height: 280);
    }

    return const SizedBox(
      height: 220,
      child: Center(
        child: Icon(Icons.movie_outlined, size: 48, color: Colors.white38),
      ),
    );
  }
}
