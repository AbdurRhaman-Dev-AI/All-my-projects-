# MediaVault Android v3.0.2 (Ultra-Light Native Open-Source)

A **100% standalone, free, open-source** Material 3 Flutter Android app powered by **pure-Dart native extractors** and Android's built-in hardware **`MediaMuxer`** — **under 30 MB** and works on both `arm64-v8a` and `armeabi-v7a` Android devices.

- **No PC or cloud server required** — works 24/7 on your phone's own Wi-Fi / 4G / 5G internet.
- **Instant link detection (<1s)** and zero cold-start engine delay.
- **Supported platforms:**
  - **YouTube:** Videos, Shorts, Audio (M4A/AAC), and **Community Post Images / Carousels** (`/post/Ugkx...`)
  - **Instagram:** Public Reels, Videos, Photos, and Multi-Photo Carousels
  - **X / Twitter:** Videos, GIFs (MP4), Photos, and Multi-Photo Carousels
  - **Facebook:** `/share/v/...`, `/share/r/...`, `/share/p/...`, Reels, Watch, HD/SD MP4 videos, and photos
  - **TikTok:** No-watermark HD/SD videos, MP3 audio, and photo slideshows
- **Custom Save Folders:** Pick separate folders for **Videos**, **Audio**, and **Images** (SAF).
- **Android Share Sheet & Offline Vault:** Share any link directly into **MediaVault**.

## Download APK
- **GitHub Releases:** https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v3.0.2

## Build from Source
```bash
cd mobile
flutter pub get
flutter analyze --no-fatal-infos
flutter build apk --release --no-tree-shake-icons --target-platform android-arm,android-arm64
```
