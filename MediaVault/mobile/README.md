# MediaVault Android v2.0.0 (Standalone Open-Source)

A **100% standalone, free, open-source** Material 3 Flutter Android app with **`yt-dlp` + `FFmpeg` embedded directly inside the APK** (via [`youtubedl-android`](https://github.com/JunkFood02/youtubedl-android)).

- **No PC or cloud server required** — works 24/7 on your phone's own Wi-Fi / 4G / 5G internet.
- **No datacenter IP blocks** — downloads run directly from your device.
- **Private & offline-first Vault** — downloaded videos, audio, and photos stay on your phone and auto-save to `Downloads/MediaVault/`.
- **Built-in `yt-dlp` updater** — update extractors right from **Settings → Update yt-dlp Engine**.
- **Android Share Sheet** — share any link from YouTube, Instagram, TikTok, Facebook, or X directly into **MediaVault**.

## Download APK
- **GitHub Releases:** https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v2.0.0

## Build from Source
```bash
cd mobile
flutter pub get
flutter build apk --release --no-tree-shake-icons --target-platform android-arm64
```
