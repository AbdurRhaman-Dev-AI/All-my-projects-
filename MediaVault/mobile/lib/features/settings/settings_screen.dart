import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/status_pill.dart';
import '../../state/settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _pickFolder(
    BuildContext context,
    WidgetRef ref,
    String mediaType,
    String displayName,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final picked =
          await ref.read(settingsProvider.notifier).pickFolderFor(mediaType);
      if (picked != null) {
        messenger.showSnackBar(
          SnackBar(content: Text('$displayName folder: ${picked.label}')),
        );
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Folder picker failed: $e')),
      );
    }
  }

  Future<void> _openCookiesEditor(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final bottom = MediaQuery.viewInsetsOf(context).bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Platform Cookies (cookies.txt)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Stored locally on your phone only. Paste Netscape cookies.txt for private or age-restricted Instagram / Facebook / YouTube posts. Leave empty to clear.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 6,
                style: AppTheme.monoStyle(fontSize: 11),
                decoration: InputDecoration(
                  hintText: '# Netscape HTTP Cookie File...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () async {
                    try {
                      await ref
                          .read(settingsProvider.notifier)
                          .saveCookies(controller.text);
                      if (context.mounted) Navigator.of(context).pop(true);
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(e.toString())),
                        );
                      }
                    }
                  },
                  child: const Text('Save Cookies'),
                ),
              ),
            ],
          ),
        );
      },
    );
    controller.dispose();
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('On-device cookies updated')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 22),
        children: [
          Text(
            'Settings',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 10),

          // Slim Native Fast Engine Card
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'NATIVE FAST ENGINE',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.7,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const StatusPill(label: 'Ready', color: AppColors.success),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Pure native extractors + Android background downloader + hardware MediaMuxer. Downloads continue even when you close the app.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 14,
                    color: scheme.onSurfaceVariant,
                    height: 1.42,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'YouTube & Playlists · Instagram · Pinterest · X · Facebook · TikTok',
                  style: AppTheme.monoStyle(
                    fontSize: 12,
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Custom Save Locations Card (Videos / Audio / Images)
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: Text(
                    'SAVE LOCATIONS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      letterSpacing: 0.7,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                _FolderRow(
                  icon: Icons.videocam_outlined,
                  title: 'Videos Folder',
                  subtitle: settings.folderLabelFor('video'),
                  hasCustom: settings.videoFolderUri != null,
                  onTap: () => _pickFolder(context, ref, 'video', 'Videos'),
                  onReset: () =>
                      ref.read(settingsProvider.notifier).resetFolderFor('video'),
                ),
                const Divider(),
                _FolderRow(
                  icon: Icons.music_note_outlined,
                  title: 'Audio Folder',
                  subtitle: settings.folderLabelFor('audio'),
                  hasCustom: settings.audioFolderUri != null,
                  onTap: () => _pickFolder(context, ref, 'audio', 'Audio'),
                  onReset: () =>
                      ref.read(settingsProvider.notifier).resetFolderFor('audio'),
                ),
                const Divider(),
                _FolderRow(
                  icon: Icons.image_outlined,
                  title: 'Images Folder',
                  subtitle: settings.folderLabelFor('image'),
                  hasCustom: settings.imageFolderUri != null,
                  onTap: () => _pickFolder(context, ref, 'image', 'Images'),
                  onReset: () =>
                      ref.read(settingsProvider.notifier).resetFolderFor('image'),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Appearance Card (text-only segments so "System" never wraps)
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'APPEARANCE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System', maxLines: 1, softWrap: false),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark', maxLines: 1, softWrap: false),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light', maxLines: 1, softWrap: false),
                      ),
                    ],
                    selected: {settings.themeMode},
                    onSelectionChanged: (sel) => ref
                        .read(settingsProvider.notifier)
                        .setThemeMode(sel.first),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Downloads & Default Quality Card
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DOWNLOADS & QUALITY',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                const ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  leading: Icon(
                    Icons.check_circle_rounded,
                    size: 19,
                    color: AppColors.success,
                  ),
                  title: Text('Auto-save to Gallery, Music & Files'),
                  subtitle: Text('No manual save step needed'),
                  trailing: StatusPill(
                    label: 'Always On',
                    color: AppColors.success,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in const [
                      ('best_mp4', 'Best MP4'),
                      ('mp4_1080p', '1080p'),
                      ('mp4_720p', '720p'),
                      ('audio_m4a_hq', 'Audio HQ'),
                    ])
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: settings.defaultFormat == opt.$1 ||
                            (opt.$1 == 'audio_m4a_hq' &&
                                settings.defaultFormat.startsWith('audio_')),
                        onSelected: (_) => ref
                            .read(settingsProvider.notifier)
                            .setDefaultFormat(opt.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Cookies Card
          GlassCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.cookie_outlined, size: 19),
              title: const Text('Platform Cookies'),
              subtitle: const Text('Optional for private / restricted posts'),
              trailing: StatusPill(
                label: settings.cookiesConfigured ? 'Loaded' : 'Not set',
                color: settings.cookiesConfigured
                    ? AppColors.success
                    : AppColors.warning,
              ),
              onTap: () => _openCookiesEditor(context, ref),
            ),
          ),

          const SizedBox(height: 14),
          Center(
            child: Text(
              'MediaVault Android · v3.2.4 · Lightweight Native Engine',
              style: AppTheme.monoStyle(
                fontSize: 11.5,
                color: scheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.hasCustom,
    required this.onTap,
    required this.onReset,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool hasCustom;
  final VoidCallback onTap;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      leading: Icon(icon, size: 19, color: AppColors.primary),
      title: Text(title, style: Theme.of(context).textTheme.bodyMedium),
      subtitle: Text(
        subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTheme.monoStyle(
          fontSize: 12,
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasCustom)
            IconButton(
              onPressed: onReset,
              tooltip: 'Reset to default',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.restore_rounded, size: 18),
            ),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: scheme.outline,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
