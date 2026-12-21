import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class UrlIngestBar extends StatefulWidget {
  const UrlIngestBar({
    super.key,
    required this.isInspecting,
    required this.onInspect,
  });

  final bool isInspecting;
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
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 9, right: 4),
            child: Icon(
              Icons.link_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                hintText: 'Paste YouTube, IG, X, FB, or TikTok link...',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                isDense: true,
              ),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 13),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _controller,
            builder: (_, value, __) {
              if (value.text.isEmpty) {
                return IconButton(
                  onPressed: widget.isInspecting ? null : _pasteAndInspect,
                  tooltip: 'Paste & inspect',
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(minimumSize: const Size(32, 32)),
                  icon: Icon(
                    Icons.content_paste_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                );
              }
              return IconButton(
                onPressed: widget.isInspecting ? null : () => _controller.clear(),
                tooltip: 'Clear',
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(minimumSize: const Size(32, 32)),
                icon: Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: scheme.onSurfaceVariant,
                ),
              );
            },
          ),
          const SizedBox(width: 2),
          FilledButton(
            onPressed: widget.isInspecting ? null : _submit,
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              minimumSize: const Size(0, 34),
            ),
            child: widget.isInspecting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.arrow_forward_rounded, size: 17),
          ),
        ],
      ),
    );
  }
}
