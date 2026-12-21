import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../shared/widgets/glass_card.dart';
import '../../shared/widgets/status_pill.dart';
import '../../state/settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: ref.read(settingsProvider).serverUrl,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    FocusScope.of(context).unfocus();
    await ref
        .read(settingsProvider.notifier)
        .setServerUrl(_urlController.text.trim());
    if (!mounted) return;
    final status = ref.read(settingsProvider).connection;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          status == ConnectionStateStatus.connected
              ? 'Connected to MediaVault server'
              : 'Could not connect — check URL and Wi-Fi',
        ),
      ),
    );
  }

  Future<void> _openCookiesEditor() async {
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
                'Update cookies.txt',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'Paste Netscape cookies.txt for private or age-restricted Instagram / X posts. Leave empty to clear.',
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
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Server cookies updated')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final (connLabel, connColor) = switch (settings.connection) {
      ConnectionStateStatus.connected => ('Connected', AppColors.success),
      ConnectionStateStatus.checking => ('Checking', AppColors.warning),
      ConnectionStateStatus.error => ('Offline', AppColors.danger),
      ConnectionStateStatus.unknown => ('Unknown', scheme.outline),
    };

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          Text(
            'Settings',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 16),

          // Server Connection Card
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'MEDIAVAULT SERVER',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.7,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    StatusPill(label: connLabel, color: connColor),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveAndTest(),
                  decoration: const InputDecoration(
                    hintText: 'http://192.168.x.x:8000',
                    prefixIcon: Icon(Icons.dns_rounded, size: 19),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [
                      ('USB', 'http://127.0.0.1:8000'),
                      ('Wi-Fi', 'http://192.168.10.193:8000'),
                      ('Emulator', 'http://10.0.2.2:8000'),
                    ])
                      ActionChip(
                        label: Text(
                          '${preset.$1} · ${preset.$2.replaceFirst('http://', '')}',
                          style: AppTheme.monoStyle(fontSize: 10),
                        ),
                        onPressed: () {
                          _urlController.text = preset.$2;
                          _saveAndTest();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'USB uses adb reverse tcp:8000 tcp:8000. On Wi-Fi, use your PC IP.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    height: 1.4,
                  ),
                ),
                if (settings.connectionError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    settings.connectionError!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontSize: 11.5,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed:
                        settings.connection == ConnectionStateStatus.checking
                            ? null
                            : _saveAndTest,
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: const Text('Save & Test Connection'),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Appearance Card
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
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('System'),
                        icon: Icon(Icons.brightness_auto_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Dark'),
                        icon: Icon(Icons.dark_mode_rounded, size: 16),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Light'),
                        icon: Icon(Icons.light_mode_rounded, size: 16),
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

          const SizedBox(height: 14),

          // Default Format Card
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DEFAULT QUALITY',
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.7,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in const [
                      ('best_mp4', 'Best MP4'),
                      ('mp4_1080p', '1080p'),
                      ('mp4_720p', '720p'),
                      ('audio_mp3_320', 'MP3 320k'),
                    ])
                      ChoiceChip(
                        label: Text(opt.$2),
                        selected: settings.defaultFormat == opt.$1,
                        onSelected: (_) => ref
                            .read(settingsProvider.notifier)
                            .setDefaultFormat(opt.$1),
                      ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Backend Status & Cookies
          GlassCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.movie_filter_rounded, size: 20),
                  title: const Text('FFmpeg Engine'),
                  trailing: StatusPill(
                    label: settings.backendStatus?.ffmpegConfigured == true
                        ? 'Ready'
                        : 'Unknown',
                    color: settings.backendStatus?.ffmpegConfigured == true
                        ? AppColors.success
                        : scheme.outline,
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.cookie_outlined, size: 20),
                  title: const Text('Platform Cookies'),
                  subtitle: const Text('For private Instagram / X posts'),
                  trailing: StatusPill(
                    label: settings.backendStatus?.cookiesConfigured == true
                        ? 'Loaded'
                        : 'Not set',
                    color: settings.backendStatus?.cookiesConfigured == true
                        ? AppColors.success
                        : AppColors.warning,
                  ),
                  onTap: _openCookiesEditor,
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          Center(
            child: Text(
              'MediaVault Android · v1.0.0',
              style: AppTheme.monoStyle(
                fontSize: 10,
                color: scheme.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
