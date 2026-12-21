<div align="center">
  <img src="mobile/assets/icon/app_icon.png" alt="MediaVault Logo" width="120" style="border-radius: 24px;" />
  <h1>MediaVault</h1>
  <p><strong>Free, Open-Source Media Downloader &amp; Library (Standalone Android APK + PC Web/FastAPI App)</strong></p>
</div>

## Download Standalone Android App (v3.2.4 — Under 25 MB, No Server Required!)
Install **MediaVault** directly on any Android phone (`arm64-v8a` & `armeabi-v7a`, Android 7.0+). Powered by **pure-Dart native extractors**, a **background Foreground Service**, and Android's built-in hardware **`MediaMuxer`**, it detects links in under a second and auto-saves directly to your phone's **Gallery / Music / Files** — completely free, private, and open-source with **no PC or server needed**.

- **Latest APK (GitHub Releases):** [Download `MediaVault-v3.2.4.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.4/MediaVault-v3.2.4.apk) ([32-bit older phones](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/mediavault-v3.2.4/MediaVault-v3.2.4-armv7.apk))
- **Release Notes:** [MediaVault Android v3.2.4](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/mediavault-v3.2.4)

### Android Features (v3.2.4)
- **Pornhub Support (`pornhub.com`, `pornhub.org`, regional subdomains):** Extracts direct MP4 resolutions (`1080p`, `720p`, `480p`, `240p`) + HLS `.m3u8` fallback, audio-only M4A extraction, and cover images with automatic age-gate cookie handling.
- **Unlimited File Size Downloads (1 MB to 100 GB+):** Full 64-bit streaming I/O with zero size cap, no 4-hour WakeLock cutoff, `StatFs` free-space pre-checks (with 50 MB safety buffer), 7-day ETA formatting, TB unit display, and fast **256 KB buffered** MediaStore/SAF exports.
- **Under 25 MB (~14 MB) Split-Per-ABI APKs & Smooth 60/120fps UI:** Legacy compressed native libs, obfuscated AOT builds, crisp resized app icon, coalesced queue progress batching, 2s throttled disk writes, and capped image cache (`60 MB`).
- **Always-On Auto-Save to Gallery & Music (Zero Manual Save Buttons):** Completed videos save automatically to `Movies/MediaVault`, images to `Pictures/MediaVault`, and audio to `Music/MediaVault` (or your custom SAF folders).
- **Aspect Ratio, Resolution & Size Display:** Formats display dimensions + clean aspect ratio (`16:9`, `9:16`, `4:5`, `1:1`) + real probed file sizes, with complete Video/Audio/Image coverage across YouTube, YT Music/Mix Playlists (20x batch), Instagram, Pinterest, TikTok, X/Twitter, and Facebook.
- **Batch Download for YT Music / Mix Playlists (20 at once):** Paste any YouTube playlist, YouTube Music playlist, or Mix link (`list=RD...`, `OLAK5uy_...`, `PL...`), choose **Video / Audio / Image**, pick **resolution & estimated size**, and download up to **20 items simultaneously** with no queue or library limits.
- **Background Downloading + Pause & Resume:** Native Android Foreground Service (`stopWithTask="false"`) with WakeLock/WifiLock keeps large/long downloads running when you close the app, supports true `.part` HTTP `Range` / chunked pause & resume, and persists download history across restarts.
- **Video, Audio & Image Sections with Real Sizes:** Shows exact/probed sizes and resolutions across platforms, with native `.m4a` audio extraction for videos without separate audio streams.
- **YouTube, Shorts, Playlists & Community Posts:** Parallel H.264 + AAC downloading with native `MediaMuxer` merging, plus full-resolution (`=s0`) image & carousel extraction.
- **Pinterest (`pinterest.com` & `pin.it`):** Video Pins (MP4 + HLS), extracted audio, original/resized images, and Story/Carousel pins.
- **Instagram (No Login Required):** Public Reels, Videos, Audio, Photos, and Multi-Photo Carousels with normalized platform filter chips.
- **X / Twitter, Facebook (DASH multi-res + audio) & TikTok:** Videos, GIFs (MP4), audio, photos, and multi-photo carousels.
- **Clean Readable Minimalistic UI:** Larger typography, no clutter/search bar, separate SAF folders for **Videos**, **Audio**, and **Images**, and Share Sheet integration.

---

## PC Full-Stack App (`backend/` + `frontend/`)
Also includes the self-hosted desktop **FastAPI + Next.js** web version with Apple Liquid Glass UI, `gallery-dl` carousels, Force SPA mode, and Playwright fallback.

### Quick Start (PC)
- **Windows:** `start.bat`
- **macOS / Linux:** `chmod +x start.sh && ./start.sh`
- Web UI: `http://localhost:3000` · API Docs: `http://localhost:8000/docs`
