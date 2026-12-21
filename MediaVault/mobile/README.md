# MediaVault Android (Flutter)

A clean, minimalistic, Material 3 Flutter Android client for **MediaVault** that connects to your FastAPI backend (`backend/`), supports sharing links directly from other Android apps (YouTube, Instagram, TikTok, X, etc.), and saves downloaded media straight to `Downloads/MediaVault/` via Android MediaStore.

## Features
- **Clean Material 3 UI** with Liquid Glass-inspired dark, light, and system themes.
- **Smart URL Bar** with one-tap Clipboard Paste, Force Scan mode toggle, and format picker bottom sheet (`Best MP4`, `1080p`, `720p`, `MP3 320k/256k/128k`, `Original Images`, subtitles, tags, notes).
- **Android Share Sheet Integration**: Share any link from YouTube, Instagram, TikTok, or X straight to **MediaVault** to auto-inspect it.
- **Live Download Queue**: Smart polling (pauses automatically when idle), progress bars, speed/ETA telemetry, batch multi-link download sheet, and clear-completed action.
- **Vault Library & Viewer**: Search, media-type and dynamic platform filter chips, built-in video player, swipeable carousel viewer, inline tag/note editing, delete, and one-tap **Save to Phone**.
- **Settings**: Configurable Server URL with live connection test, FFmpeg & cookies status, and built-in `cookies.txt` editor.

## Project Structure
```text
mobile/
├── android/                  # Kotlin DSL Gradle config, AndroidManifest (ACTION_SEND), MainActivity.kt (Share + MediaStore)
└── lib/
    ├── main.dart             # App entry point (Riverpod ProviderScope + SharedPreferences)
    ├── app/                  # MaterialApp & Material 3 theme tokens
    ├── core/                 # API client (Dio), constants, Android MethodChannel bridge, formatters
    ├── data/                 # Immutable models & MediaVaultRepository
    ├── state/                # Riverpod Notifiers (settings, library, queue, inspector)
    ├── shared/widgets/       # Reusable UI primitives (GlassCard, PlatformChip, StatusPill, ProgressStrip, EmptyState)
    └── features/
        ├── shell/            # 3-tab NavigationBar & Share Intent listener
        ├── vault/            # URL bar, grid, InspectSheet, MediaDetailScreen
        ├── queue/            # QueueScreen, QueueJobCard, BatchDownloadSheet
        └── settings/         # Server URL, theme, default format, cookies editor
```

## Prerequisites
1. **Flutter SDK 3.24+** (Dart 3.5+)
2. **Android Studio** (with Android SDK 35 & emulator or USB debugging enabled on your phone)
3. The **MediaVault FastAPI backend** running on your PC (`http://0.0.0.0:8000`)

## Connecting to Your Backend
- **Android Emulator:** Use the default URL: `http://10.0.2.2:8000`
- **Physical Android Phone (same Wi-Fi):** Open **Settings** in the app and set the Server URL to your PC's local IP address, for example:
  ```text
  http://192.168.10.193:8000
  ```
  (Make sure Windows Firewall allows inbound TCP port `8000`.)

## Running & Building
```bash
cd mobile
flutter pub get
flutter run
```

To build a release APK:
```bash
flutter build apk --release
```
The APK will be generated at `mobile/build/app/outputs/flutter-apk/app-release.apk`.
