import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../core/platform/android_bridge.dart';
import '../../core/utils/formatters.dart';
import '../../state/inspector_provider.dart';
import '../../state/queue_provider.dart';
import '../../state/settings_provider.dart';
import '../queue/queue_screen.dart';
import '../settings/settings_screen.dart';
import '../vault/vault_screen.dart';
import '../vault/widgets/inspect_sheet.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _tabIndex = 0;
  StreamSubscription<String>? _shareSub;

  @override
  void initState() {
    super.initState();
    _initShareReceiver();
  }

  Future<void> _initShareReceiver() async {
    AndroidBridge.instance.init();
    _shareSub = AndroidBridge.instance.sharedTextStream.listen(_handleShared);

    final initial = await AndroidBridge.instance.getInitialSharedText();
    if (initial != null && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleShared(initial);
      });
    }
  }

  Future<void> _handleShared(String rawText) async {
    final url = extractFirstUrl(rawText);
    if (url == null || !mounted) return;

    setState(() => _tabIndex = 0);
    final res = await ref.read(inspectorProvider.notifier).inspect(url);
    if (!mounted || res == null) return;

    final defaultFormat = ref.read(settingsProvider).defaultFormat;
    final queued = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InspectSheet(
        result: res,
        defaultFormat: defaultFormat,
        folderLabelResolver: (mediaType) =>
            ref.read(settingsProvider).folderLabelFor(mediaType),
        onChangeFolder: (mediaType) async {
          final picked = await ref
              .read(settingsProvider.notifier)
              .pickFolderFor(mediaType);
          return picked?.label;
        },
        onDownload: ({
          required formatId,
          required tags,
          required notes,
          required downloadSubtitles,
        }) async {
          await ref.read(queueProvider.notifier).enqueue(
                inspected: res,
                formatId: formatId,
                tags: tags,
                notes: notes,
                downloadSubtitles: downloadSubtitles,
              );
        },
        onDownloadPlaylist: res.playlistVideoUrls.length > 1
            ? (formatId) async {
                await ref.read(queueProvider.notifier).enqueueBatch(
                      urls: res.playlistVideoUrls,
                      formatId: formatId,
                    );
              }
            : null,
      ),
    );

    if (queued == true && mounted) {
      setState(() => _tabIndex = 1);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Shared link added to download queue')),
      );
    }
  }

  @override
  void dispose() {
    _shareSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final badgeCount = ref.watch(queueProvider.select((s) => s.inFlightCount));

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: [
          VaultScreen(
            onGoToQueue: () => setState(() => _tabIndex = 1),
            onGoToSettings: () => setState(() => _tabIndex = 2),
          ),
          const QueueScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.video_library_outlined),
              selectedIcon: Icon(Icons.video_library_rounded),
              label: 'Vault',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: badgeCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$badgeCount'),
                child: const Icon(Icons.downloading_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: badgeCount > 0,
                backgroundColor: AppColors.primary,
                label: Text('$badgeCount'),
                child: const Icon(Icons.downloading_rounded),
              ),
              label: 'Queue',
            ),
            const NavigationDestination(
              icon: Icon(Icons.tune_outlined),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
