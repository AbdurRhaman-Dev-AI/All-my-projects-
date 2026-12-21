<div align="center">
  <img src="mobile/assets/icon/app_icon.png" alt="MediaVault Logo" width="120" style="border-radius: 24px;" />
  <h1>MediaVault</h1>
  <p><strong>Free, Open-Source Media Downloader &amp; Library (Standalone Android APK + PC Web/FastAPI App)</strong></p>
</div>

## Download Standalone Android App (v2.1.0 — No Server Required!)
Install **MediaVault** directly on any Android phone (`arm64-v8a`). It embeds `yt-dlp` + `FFmpeg` + `QuickJS` inside the app via [`youtubedl-android`](https://github.com/JunkFood02/youtubedl-android), so it stays **online 24/7 on your phone's own Wi-Fi / 4G / 5G connection** — completely free, private, and open-source with **no PC or server needed**.

- **Latest APK (GitHub Releases):** [Download `MediaVault-v2.1.0.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v2.1.0/MediaVault-v2.1.0.apk)
- **Release Notes:** [MediaVault Android v2.1.0](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v2.1.0)

### Android Features
- **Always Online (Standalone):** Works anywhere on mobile data or Wi-Fi with zero backend setup.
- **Share Sheet Integration:** Share links from YouTube, Instagram, TikTok, Facebook, or X directly to **MediaVault**.
- **Format Picker:** `Best MP4`, `1080p`, `720p`, `480p`, `MP3 320k/256k/128k`, optional subtitles, tags & notes.
- **Built-in `yt-dlp` Updater:** Keep extractors fresh in one tap via **Settings → Update yt-dlp Engine**.
- **Local Offline Vault & MediaStore Export:** Plays downloaded videos/audio offline and auto-saves to `Downloads/MediaVault/`.
- **Optional Cookies:** Paste local `cookies.txt` in **Settings → Platform Cookies** for private or age-restricted posts (never leaves your phone).

---

## PC Full-Stack App (`backend/` + `frontend/`)
Also includes the self-hosted desktop **FastAPI + Next.js** web version with Apple Liquid Glass UI, `gallery-dl` carousels, Force SPA mode, and Playwright fallback.

### Quick Start (PC)
- **Windows:** `start.bat`
- **macOS / Linux:** `chmod +x start.sh && ./start.sh`
- Web UI: `http://localhost:3000` · API Docs: `http://localhost:8000/docs`
