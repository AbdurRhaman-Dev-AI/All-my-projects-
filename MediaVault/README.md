<div align="center">
  <img src="mobile/assets/icon/app_icon.png" alt="MediaVault Logo" width="120" style="border-radius: 24px;" />
  <h1>MediaVault</h1>
  <p><strong>Self-hosted Unified Media Downloader &amp; Library (Web + FastAPI + Flutter Android)</strong></p>
</div>

A self-hosted, ad-free full-stack **Unified Media Downloader &amp; Library** built with **Next.js (App Router + Tailwind CSS)**, **FastAPI**, **yt-dlp**, **gallery-dl**, **FFmpeg**, and **SQLite**, plus a clean, minimalistic **Flutter Material 3 Android app**.

## Download Android App (APK)
Install **MediaVault** directly on your Android phone:
- **Latest APK (GitHub Releases):** [Download from Releases](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v1.0.0)
- **Direct APK in Repo (when bundled):** [`releases/MediaVault-v1.0.0.apk`](releases/MediaVault-v1.0.0.apk)

> **Android Setup:** Open **MediaVault → Settings**, choose your server connection:
> - **USB (`adb reverse tcp:8000 tcp:8000`):** `http://127.0.0.1:8000`
> - **Wi-Fi (same network):** `http://<YOUR-PC-IP>:8000`
> - **Android Emulator:** `http://10.0.2.2:8000`
>
> You can also use Android's **Share Sheet** from YouTube, Instagram, TikTok, or X to send any link directly to **MediaVault**.

## Features
- **Smart URL Inspector (`POST /api/inspect`)**: Auto-detects YouTube, Shorts, Instagram, TikTok, Facebook, X (Twitter), and other URLs, fetching thumbnail, creator handle, caption, media type (`video`, `image`, `carousel`), and selectable formats.
- **YouTube JS Challenge Support**: Auto-detects installed JS runtimes (`node`, `deno`, `bun`, `quickjs`) for `yt-dlp-ejs` and automatically retries via HLS (`proto:m3u8`) if YouTube returns `403 Forbidden`.
- **Windows-Safe Async Subprocesses**: Runs `yt-dlp`, `gallery-dl`, `ffprobe`, FFmpeg thumbnailing, and folder picking reliably under Windows `uvicorn --reload`.
- **Async Background Queue**: Live progress bars, speed, ETA, batch multi-link download, and status badges (`Queued`, `Downloading`, `Processing`, `Completed`, `Failed`).
- **Media Vault & Lightbox**: Full-text search across captions, creators, and tags; platform & media-type filters; inline tag/note editing; keyboard paste shortcut (`Ctrl/Cmd + V`); and light/dark themes.
- **Android App (`mobile/`)**: Flutter Material 3 client with custom adaptive icon, Share-to-MediaVault intent receiver, built-in video/carousel/audio viewer, and MediaStore **Save to Phone** (`Downloads/MediaVault/`).

## Prerequisites (PC Backend & Web UI)
1. **Node.js 20+** (also used as JS runtime for YouTube `yt-dlp` extraction) and **npm**
2. **Python 3.12+**
3. **FFmpeg** on your system `PATH`:
   - **Windows**: `winget install Gyan.FFmpeg`
   - **macOS**: `brew install ffmpeg`
   - **Linux**: `sudo apt install ffmpeg`

## Optional: Private / Logged-In Content (`cookies.txt`)
1. Export browser cookies in Netscape format (e.g., *Get cookies.txt LOCALLY*).
2. Save as `backend/cookies.txt` (or paste them inside **Settings → Cookies** in either the Web UI or Android app).

## Quick Start (PC)

### Windows
```bat
start.bat
```

### macOS / Linux
```bash
chmod +x start.sh
./start.sh
```

- **Web UI:** `http://localhost:3000`
- **Backend API & Docs:** `http://localhost:8000/docs`

## Build Android App from Source
```bash
cd mobile
flutter pub get
flutter build apk --release --no-tree-shake-icons --target-platform android-arm64
```
