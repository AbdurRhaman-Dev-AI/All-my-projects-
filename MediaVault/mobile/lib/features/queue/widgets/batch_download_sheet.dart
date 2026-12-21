import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/extractors/media_extractor_service.dart';
import '../../../core/utils/formatters.dart';

enum _BatchMediaKind { video, audio, image }

class _BatchOption {
  const _BatchOption({
    required this.formatId,
    required this.label,
    required this.sizeHint,
  });

  final String formatId;
  final String label;
  final String sizeHint;
}

class BatchDownloadSheet extends StatefulWidget {
  const BatchDownloadSheet({
    super.key,
    required this.defaultFormat,
    required this.onSubmit,
  });

  final String defaultFormat;
  final Future<int> Function({
    required List<String> urls,
    required String formatId,
    required List<String> tags,
    required int playlistLimit,
  }) onSubmit;

  @override
  State<BatchDownloadSheet> createState() => _BatchDownloadSheetState();
}

class _BatchDownloadSheetState extends State<BatchDownloadSheet> {
  final TextEditingController _urlsController = TextEditingController();
  final TextEditingController _tagsController = TextEditingController();

  late _BatchMediaKind _kind;
  late String _formatId;
  int _playlistLimit = 20;
  bool _hasPlaylistUrl = false;
  bool _submitting = false;

  static const List<_BatchOption> _videoOptions = [
    _BatchOption(formatId: 'best_mp4', label: 'Best MP4', sizeHint: 'Max Res'),
    _BatchOption(formatId: 'mp4_2160p', label: '4K · 2160p', sizeHint: '~120 MB/5m'),
    _BatchOption(formatId: 'mp4_1440p', label: '2K · 1440p', sizeHint: '~65 MB/5m'),
    _BatchOption(formatId: 'mp4_1080p', label: '1080p FHD', sizeHint: '~35 MB/5m'),
    _BatchOption(formatId: 'mp4_720p', label: '720p HD', sizeHint: '~18 MB/5m'),
    _BatchOption(formatId: 'mp4_480p', label: '480p SD', sizeHint: '~9 MB/5m'),
    _BatchOption(formatId: 'mp4_360p', label: '360p Compact', sizeHint: '~5 MB/5m'),
  ];

  static const List<_BatchOption> _audioOptions = [
    _BatchOption(formatId: 'audio_m4a_hq', label: 'Audio HQ · M4A', sizeHint: '~4.5 MB/5m'),
    _BatchOption(formatId: 'audio_m4a_std', label: 'Audio Compact · M4A', sizeHint: '~1.8 MB/5m'),
    _BatchOption(formatId: 'audio_mp3_320', label: 'Audio MP3', sizeHint: 'Best bitrate'),
  ];

  static const List<_BatchOption> _imageOptions = [
    _BatchOption(formatId: 'original_images', label: 'Original Full Res', sizeHint: 'Max size'),
    _BatchOption(formatId: 'cover_image', label: 'Cover / Thumbnail', sizeHint: '~150 KB'),
  ];

  static const List<(int, String)> _limits = [
    (10, '10'),
    (20, '20'),
    (50, '50'),
    (0, 'All'),
  ];

  List<_BatchOption> get _currentOptions {
    switch (_kind) {
      case _BatchMediaKind.audio:
        return _audioOptions;
      case _BatchMediaKind.image:
        return _imageOptions;
      case _BatchMediaKind.video:
        return _videoOptions;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.defaultFormat.startsWith('audio_')) {
      _kind = _BatchMediaKind.audio;
      _formatId = _audioOptions.any((o) => o.formatId == widget.defaultFormat)
          ? widget.defaultFormat
          : _audioOptions.first.formatId;
    } else if (widget.defaultFormat == 'original_images') {
      _kind = _BatchMediaKind.image;
      _formatId = _imageOptions.first.formatId;
    } else {
      _kind = _BatchMediaKind.video;
      _formatId = _videoOptions.any((o) => o.formatId == widget.defaultFormat)
          ? widget.defaultFormat
          : _videoOptions.first.formatId;
    }
    _urlsController.addListener(_onUrlsChanged);
  }

  void _onUrlsChanged() {
    final lines = _urlsController.text.split(RegExp(r'[\n\r]+'));
    final detected = lines.any((line) {
      final url = extractFirstUrl(line);
      return url != null &&
          MediaExtractorService.instance.isYoutubePlaylistUrl(url);
    });
    if (detected != _hasPlaylistUrl && mounted) {
      setState(() => _hasPlaylistUrl = detected);
    }
  }

  void _setKind(_BatchMediaKind next) {
    if (next == _kind) return;
    setState(() {
      _kind = next;
      _formatId = _currentOptions.first.formatId;
    });
  }

  Future<void> _pasteClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    final current = _urlsController.text.trim();
    _urlsController.text = current.isEmpty ? text : '$current\n$text';
    _urlsController.selection = TextSelection.fromPosition(
      TextPosition(offset: _urlsController.text.length),
    );
  }

  @override
  void dispose() {
    _urlsController.removeListener(_onUrlsChanged);
    _urlsController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final urls = _urlsController.text
        .split('\n')
        .map(extractFirstUrl)
        .whereType<String>()
        .toList();

    if (urls.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paste at least one valid link or playlist URL.'),
        ),
      );
      return;
    }

    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim().replaceFirst('#', ''))
        .where((t) => t.isNotEmpty)
        .toList();

    // Map UI helper ID `cover_image` back to canonical `original_images`
    final submitFormatId =
        _formatId == 'cover_image' ? 'original_images' : _formatId;

    setState(() => _submitting = true);
    try {
      final queuedCount = await widget.onSubmit(
        urls: urls,
        formatId: submitFormatId,
        tags: tags,
        playlistLimit: _playlistLimit,
      );
      if (mounted) Navigator.of(context).pop(queuedCount);
    } catch (e) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 18 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Batch Download',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _submitting ? null : _pasteClipboard,
                icon: const Icon(Icons.content_paste_rounded, size: 18),
                label: const Text('Paste'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'Paste YT Music / Mix playlists or multiple links (one per line). Up to 20 download simultaneously.',
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _urlsController,
            maxLines: 4,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText:
                  'https://music.youtube.com/playlist?list=...\nhttps://youtube.com/watch?v=...&list=RD...\nhttps://instagram.com/reel/...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: scheme.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(
                  color: scheme.primary,
                  width: 1.4,
                ),
              ),
            ),
          ),
          if (_hasPlaylistUrl) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.playlist_play_rounded,
                    size: 18,
                    color: AppColors.secondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'YouTube Playlist / Mix detected — will expand automatically.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        color: AppColors.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'FILE TYPE',
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.6,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<_BatchMediaKind>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: _BatchMediaKind.video,
                  icon: Icon(Icons.videocam_outlined, size: 18),
                  label: Text('Video', maxLines: 1, softWrap: false),
                ),
                ButtonSegment(
                  value: _BatchMediaKind.audio,
                  icon: Icon(Icons.music_note_outlined, size: 18),
                  label: Text('Audio', maxLines: 1, softWrap: false),
                ),
                ButtonSegment(
                  value: _BatchMediaKind.image,
                  icon: Icon(Icons.image_outlined, size: 18),
                  label: Text('Image', maxLines: 1, softWrap: false),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (sel) => _setKind(sel.first),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'RESOLUTION & EST. SIZE',
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.6,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final opt in _currentOptions)
                ChoiceChip(
                  selected: _formatId == opt.formatId,
                  onSelected: (_) => setState(() => _formatId = opt.formatId),
                  label: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        opt.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        opt.sizeHint,
                        style: AppTheme.monoStyle(
                          fontSize: 10.5,
                          color: _formatId == opt.formatId
                              ? AppColors.secondary
                              : scheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'PLAYLIST / MIX ITEMS (UP TO 20 AT ONCE)',
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.6,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _limits)
                ChoiceChip(
                  label: Text(entry.$2),
                  selected: _playlistLimit == entry.$1,
                  onSelected: (_) => setState(() => _playlistLimit = entry.$1),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tagsController,
            decoration: const InputDecoration(
              hintText: 'Tags (comma-separated, optional)',
              isDense: true,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.playlist_add_rounded, size: 20),
              label: Text(
                _submitting ? 'Expanding playlist...' : 'Download Batch',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
