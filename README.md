# All My Projects

A personal library of full-stack applications and developer tools—each organized in its own isolated folder so projects never collide.

## Projects

| Project | Description | Stack | Guide |
| :--- | :--- | :--- | :--- |
| **[Result Maker](./Result-Maker/README.md)** | 100% offline Android app (**~32 MB**) for school teachers in Bangladesh (বাংলা ও English) — 4-card exam dashboard, student management with Excel/CSV import, document scanner, automatic NCTB 5.0 GPA/merit calculation, encrypted SQLCipher storage, and printable Bengali PDF report cards & tabulation sheets | Flutter (Dart), Material 3, SQLCipher, Android `PdfDocument` (Kotlin) | [Download APK (v1.0.1)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/result-maker-v1.0.1/Result-Maker-v1.0.1.apk) · [Setup Guide](./Result-Maker/README.md) |
| **[MediaVault](./MediaVault/README.md)** | Free, open-source Media Downloader & Library — ultra-light standalone Android APK (**~14 MB**, native Dart extractors + background Foreground Service + always-on auto-save to Gallery/Music + hardware `MediaMuxer`, no server required) plus PC Web/FastAPI app | Flutter (Android), Kotlin `MediaMuxer`, Next.js, FastAPI, `yt-dlp`, FFmpeg, SQLite | [Download APK (v3.2.4)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.4/MediaVault-v3.2.4.apk) · [Setup Guide](./MediaVault/README.md) |
| **[MediaStream](./MediaStream/README.md)** | Search, Stream & Universal Media Downloader with Aurora Oceanic frosted glass UI (Google Stitch), multi-source search (Videos, Anime, TV Shows, Public Archive), live autocomplete, Safe Mode, and in-app stream player | Next.js, FastAPI, `yt-dlp`, `gallery-dl`, Playwright, FFmpeg, SQLite | [Design System](./MediaStream/DESIGN.md) |

## Download MediaVault Android APK (Standalone — Under 25 MB / ~14 MB, No Server Needed)
- **Latest Release (v3.2.4):** [Download `MediaVault-v3.2.4.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.4/MediaVault-v3.2.4.apk) · [Older 32-bit Phones (`armv7`)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.4/MediaVault-v3.2.4-armv7.apk) ([Release Notes](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v3.2.4))
- Works 24/7 on any Android phone (`arm64-v8a` & `armeabi-v7a`) over Wi-Fi / 4G / 5G — unlimited **1 MB to 100 GB+** streaming downloads, always-on auto-save to **Gallery / Music / Files** (zero manual Save buttons!), aspect ratio/resolution/size display, Home-screen **Batch Download** for YouTube & YT Music Playlists/Mixes (20 at once), Instagram, TikTok, Pinterest, X/Twitter, Facebook, and Pornhub!

## Download Result Maker Android APK (100% Offline — Bengali & English)
- **Latest Release (v1.0.1):** [Download `Result-Maker-v1.0.1.apk` (31.97 MB — Modern 64-bit Phones)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/result-maker-v1.0.1/Result-Maker-v1.0.1.apk) · [Older 32-bit Phones (`armv7`, 28.69 MB)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/result-maker-v1.0.1/Result-Maker-v1.0.1-armv7.apk) ([Release Notes](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/result-maker-v1.0.1))
- Built for school teachers in Bangladesh — **no internet connection required**. Includes 4-card exam dashboard (`১ম/২য়/৩য় পর্ব` + `চূড়ান্ত ফলাফল`), 6 customizable default subjects, bulk mark entry (accepts both `০-৯` and `0-9`), Excel/CSV student import, offline document scanner, **encrypted SQLCipher storage** + PIN/biometric lock, and properly shaped Bengali **PDF report cards & tabulation sheets**.
- **How to install:**
  1. Tap the download link above matching your Android phone (`Result-Maker-v1.0.1.apk` works on almost all modern phones).
  2. Open the downloaded `.apk` file and allow **Install unknown apps** if Android prompts you.
  3. Complete the quick 2-step setup on first launch (save your 8-character **Recovery Code** if you enable PIN lock).

---

## Repository Layout
Each project lives in its own top-level folder (for example, `Result-Maker/`, `MediaVault/`, `MediaStream/`) with its own source code, assets, `README.md`, and releases.
