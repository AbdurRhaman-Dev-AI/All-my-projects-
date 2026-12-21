import 'package:flutter/material.dart';

import '../../../core/utils/formatters.dart';

class BatchDownloadSheet extends StatefulWidget {
  const BatchDownloadSheet({
    super.key,
    required this.defaultFormat,
    required this.onSubmit,
  });

  final String defaultFormat;
  final Future<void> Function({
    required List<String> urls,
    required String formatId,
    required List<String> tags,
  }) onSubmit;

  @override
  State<BatchDownloadSheet> createState() => _BatchDownloadSheetState();
}

class _BatchDownloadSheetState extends State<BatchDownloadSheet> {
  final TextEditingController _urlsController = TextEditingController();
  final TextEditingController _tagsController = TextEditingController();
  late String _formatId;
  bool _submitting = false;

  static const _formats = [
    ('best_mp4', 'Best MP4'),
    ('mp4_1080p', '1080p'),
    ('mp4_720p', '720p'),
    ('audio_m4a_hq', 'Audio HQ'),
    ('original_images', 'Images'),
  ];

  @override
  void initState() {
    super.initState();
    _formatId = _formats.any((f) => f.$1 == widget.defaultFormat)
        ? widget.defaultFormat
        : (widget.defaultFormat.startsWith('audio_')
            ? 'audio_m4a_hq'
            : 'best_mp4');
  }

  @override
  void dispose() {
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
        const SnackBar(content: Text('Paste at least one valid URL per line.')),
      );
      return;
    }

    final tags = _tagsController.text
        .split(',')
        .map((t) => t.trim().replaceFirst('#', ''))
        .where((t) => t.isNotEmpty)
        .toList();

    setState(() => _submitting = true);
    try {
      await widget.onSubmit(urls: urls, formatId: _formatId, tags: tags);
      if (mounted) Navigator.of(context).pop(urls.length);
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
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 2, 16, 16 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Batch Download',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'Paste one link per line to queue them all at once.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _urlsController,
            maxLines: 4,
            minLines: 3,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              hintText: 'https://youtube.com/watch?v=...\nhttps://instagram.com/reel/...',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(
                  color: theme.colorScheme.primary,
                  width: 1.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final fmt in _formats)
                ChoiceChip(
                  label: Text(fmt.$2),
                  selected: _formatId == fmt.$1,
                  onSelected: (_) => setState(() => _formatId = fmt.$1),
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
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.playlist_add_rounded, size: 20),
              label: Text(_submitting ? 'Queueing...' : 'Queue All'),
            ),
          ),
        ],
      ),
    );
  }
}
