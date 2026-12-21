import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';

class UrlIngestBar extends StatefulWidget {
  const UrlIngestBar({
    super.key,
    required this.isInspecting,
    required this.forceMode,
    required this.onToggleForce,
    required this.onInspect,
  });

  final bool isInspecting;
  final bool forceMode;
  final VoidCallback onToggleForce;
  final ValueChanged<String> onInspect;

  @override
  State<UrlIngestBar> createState() => _UrlIngestBarState();
}

class _UrlIngestBarState extends State<UrlIngestBar> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pasteAndInspect() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) return;
    _controller.text = text;
    if (mounted) setState(() {});
    widget.onInspect(text);
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty || widget.isInspecting) return;
    FocusScope.of(context).unfocus();
    widget.onInspect(text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: widget.forceMode
              ? AppColors.secondary.withValues(alpha: 0.65)
              : scheme.outlineVariant,
        ),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: widget.onToggleForce,
            tooltip: widget.forceMode ? 'Force Mode ON' : 'Enable Force Mode',
            style: IconButton.styleFrom(
              backgroundColor: widget.forceMode
                  ? AppColors.secondary.withValues(alpha: 0.2)
                  : Colors.transparent,
              minimumSize: const Size(36, 36),
            ),
            icon: Icon(
              Icons.bolt_rounded,
              size: 20,
              color: widget.forceMode
                  ? AppColors.secondary
                  : scheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: widget.forceMode
                    ? 'Paste webpage URL (Force scan)...'
                    : 'Paste any video or photo URL...',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                isDense: true,
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          if (_controller.text.isEmpty)
            IconButton(
              onPressed: widget.isInspecting ? null : _pasteAndInspect,
              tooltip: 'Paste & inspect',
              style: IconButton.styleFrom(minimumSize: const Size(36, 36)),
              icon: Icon(
                Icons.content_paste_rounded,
                size: 19,
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            IconButton(
              onPressed: widget.isInspecting
                  ? null
                  : () {
                      _controller.clear();
                      setState(() {});
                    },
              tooltip: 'Clear',
              style: IconButton.styleFrom(minimumSize: const Size(36, 36)),
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(width: 2),
          FilledButton(
            onPressed: widget.isInspecting ? null : _submit,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              minimumSize: const Size(0, 38),
            ),
            child: widget.isInspecting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.arrow_forward_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}
