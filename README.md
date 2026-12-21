# All My Projects

A personal library of full-stack applications and developer tools—each organized in its own isolated folder so projects never collide.

## Projects

| Project | Description | Stack | Guide |
| :--- | :--- | :--- | :--- |
| **[MediaVault](./MediaVault/README.md)** | Free, open-source Media Downloader & Library — ultra-light standalone Android APK (**under 30 MB**, native Dart extractors + background Foreground Service + hardware `MediaMuxer`, no server required) plus PC Web/FastAPI app | Flutter (Android), Kotlin `MediaMuxer`, Next.js, FastAPI, `yt-dlp`, FFmpeg, SQLite | [Download APK (v3.2.1)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.1/MediaVault-v3.2.1.apk) · [Setup Guide](./MediaVault/README.md) |
| **[MediaStream](./MediaStream/README.md)** | Search, Stream & Universal Media Downloader with Aurora Oceanic frosted glass UI (Google Stitch), multi-source search (Videos, Anime, TV Shows, Public Archive), live autocomplete, Safe Mode, and in-app stream player | Next.js, FastAPI, `yt-dlp`, `gallery-dl`, Playwright, FFmpeg, SQLite | [Design System](./MediaStream/DESIGN.md) |

## Download MediaVault Android APK (Standalone — Under 30 MB, No Server Needed)
- **Latest Release (v3.2.1):** [Download `MediaVault-v3.2.1.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.1/MediaVault-v3.2.1.apk) · [Older 32-bit Phones (`armv7`)](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.1/MediaVault-v3.2.1-armv7.apk) ([Release Notes](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v3.2.1))
- Works 24/7 on any Android phone (`arm64-v8a` & `armeabi-v7a`) over Wi-Fi / 4G / 5G — YouTube & YT Music Playlists/Mixes (20x batch download), Pinterest, Instagram, X/Twitter, Facebook, and TikTok, with Background Downloads, Pause/Resume, and Persistent History!

---

## Repository Layout
Each project lives in its own top-level folder (for example, `MediaVault/`) with its own `backend/`, `frontend/`, `mobile/`, `README.md`, and startup scripts.
