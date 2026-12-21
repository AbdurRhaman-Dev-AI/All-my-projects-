<div align="center">
  <img src="mobile/assets/icon/app_icon.png" alt="MediaVault Logo" width="120" style="border-radius: 24px;" />
  <h1>MediaVault</h1>
  <p><strong>Free, Open-Source Media Downloader &amp; Library (Ultra-Light Standalone Android APK + PC Web/FastAPI App)</strong></p>
</div>

## Download Standalone Android App (v3.0.1 — Under 30 MB, No Server Required!)
Install **MediaVault** directly on any Android phone (`arm64-v8a` & `armeabi-v7a`, Android 7.0+). Powered by **pure-Dart native extractors** and Android's built-in hardware **`MediaMuxer`**, it detects links in under a second and stays **online 24/7 on your phone's own Wi-Fi / 4G / 5G connection** — completely free, private, and open-source with **no PC or server needed**.

- **Latest APK (GitHub Releases):** [Download `MediaVault-v3.0.1.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.0.1/MediaVault-v3.0.1.apk) ([32-bit older phones](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.0.1/MediaVault-v3.0.1-armv7.apk))
- **Release Notes:** [MediaVault Android v3.0.1](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v3.0.1)

### Android Features (v3.0.0)
- **Under 30 MB Universal APK:** Zero Python/FFmpeg bloat; works on both 32-bit and 64-bit ARM Android phones.
- **YouTube Videos, Shorts, Audio & Community Post Images:** Parallel H.264 + AAC downloading with <1s native `MediaMuxer` merging, plus full-resolution (`=s0`) image & carousel extraction from `/post/Ugkx...` links.
- **Instagram (No Login Required):** Public Reels, Videos, Photos, and Multi-Photo Carousels.
- **X / Twitter:** Videos, GIFs (MP4), Photos, and Multi-Photo Carousels.
- **Facebook:** `/share/v/...`, `/share/r/...`, `/share/p/...`, Reels, Watch, HD/SD MP4 videos, and photos.
- **TikTok:** No-watermark HD/SD videos, MP3 audio, and photo slideshows.
- **Custom Save Locations:** Separate Android SAF folder pickers for **Videos**, **Audio**, and **Images**.
- **Share Sheet Integration & Offline Vault:** Share directly from any app, browse/play offline, and manage optional local `cookies.txt` for private posts.

---

## PC Full-Stack App (`backend/` + `frontend/`)
Also includes the self-hosted desktop **FastAPI + Next.js** web version with Apple Liquid Glass UI, `gallery-dl` carousels, Force SPA mode, and Playwright fallback.

### Quick Start (PC)
- **Windows:** `start.bat`
- **macOS / Linux:** `chmod +x start.sh && ./start.sh`
- Web UI: `http://localhost:3000` · API Docs: `http://localhost:8000/docs`
