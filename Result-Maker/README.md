# Result Maker (রেজাল্ট মেকার)

**100% offline-first Android application** built with **Flutter & Dart** for school teachers in Bangladesh to manage students, examination marks, scanned exam documents, automatic NCTB 5.0 GPA/merit calculations, and printable Bengali/English PDF report cards.

---

## Quick Download & Install (ডাউনলোড ও ইনস্টল)

| Android Phone Type | Download Link | Size |
| :--- | :--- | :--- |
| **Modern 64-bit Phones (`arm64-v8a`) — Recommended** | [Download `Result-Maker-v1.0.1.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/result-maker-v1.0.1/Result-Maker-v1.0.1.apk) | **31.97 MB** |
| **Older 32-bit Phones (`armeabi-v7a`)** | [Download `Result-Maker-v1.0.1-armv7.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/download/result-maker-v1.0.1/Result-Maker-v1.0.1-armv7.apk) | **28.69 MB** |

- **Release Notes & All Assets:** [Result Maker Android `v1.0.1`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/releases/tag/result-maker-v1.0.1)
- **Fallback (direct from repo):** [`release/Result-Maker-v1.0.1.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/raw/main/Result-Maker/release/Result-Maker-v1.0.1.apk) · [`release/Result-Maker-v1.0.1-armv7.apk`](https://github.com/AbdurRhaman-Dev-AI/All-my-projects-/raw/main/Result-Maker/release/Result-Maker-v1.0.1-armv7.apk)

### Install Steps (Android 7.0+ / API 24+)
1. Tap the download link above matching your phone (most phones use `Result-Maker-v1.0.1.apk`).
2. Open the downloaded `.apk` file and allow **Install unknown apps** when Android asks.
3. On first launch, complete the quick 2-step setup (language, school name, and optional PIN/biometric lock — **save the 8-character Recovery Code** if you turn on PIN lock).

---

## Examination Structure (পরীক্ষার কাঠামো)

The Home screen stays clean and uncluttered with **only four primary cards**:
1. **১ম পর্ব** (First Term)
2. **২য় পর্ব** (Second Term)
3. **৩য় পর্ব** (Third Term)
4. **চূড়ান্ত ফলাফল** (Final Result)

| Examination Period | Monthly Test (মাসিক) | Term Exam (সাময়িক) | Combined Total |
| :--- | :---: | :---: | :---: |
| ১ম পর্ব (First Term) | 20 | 80 | **100** |
| ২য় পর্ব (Second Term) | 20 | 80 | **100** |
| ৩য় পর্ব (Third Term) | 20 | 80 | **100** |
| **চূড়ান্ত ফলাফল (Final Result)** | — | — | **300 / subject** |

**6 Default Subjects (Customizable):** বাংলা (Bangla), ইংরেজি (English), গণিত (Mathematics), ধর্ম (Religion), চারু ও কারুকলা (Art), বিজ্ঞান (Science). Editing subject settings **never** corrupts previously recorded exam marks because each saved mark keeps its own metadata/full-marks snapshot.

## NCTB 5.0 Grading Scale

| Marks (%) | Letter Grade | GPA |
| :---: | :---: | :---: |
| 80 – 100 | **A+** | 5.00 |
| 70 – 79 | **A** | 4.00 |
| 60 – 69 | **A-** | 3.50 |
| 50 – 59 | **B** | 3.00 |
| 40 – 49 | **C** | 2.00 |
| 33 – 39 | **D** | 1.00 |
| 0 – 32 | **F** | 0.00 |

---

## Key Features
- **Student Management:** Add/edit/delete with confirmation, search by name/roll (Bengali or English digits), filter by class/section/year, duplicate-roll prevention (`UNIQUE(roll_number, class_name, section, academic_year)`), optional compressed photo, and **Excel (`.xlsx`) / CSV bulk import** with preview & sample template export.
- **Fast Bulk Mark Entry:** Roll-ordered sheet accepting both Bengali (`০-৯`) and English (`0-9`) digits, live validation, distinct **Absent (`অনুপস্থিত`)** toggle, unsaved-changes guard, and direct document scan shortcut.
- **Offline Document Scanner:** Live camera preview with A4 alignment frame, flash toggle, gallery fallback, pure-Dart rotate/crop/4 scan filters (`Original`, `Enhanced`, `Grayscale`, `B&W Scan`), linked to students/subjects/terms.
- **Properly Shaped Bengali PDFs:** Individual **A4 Portrait Report Cards (প্রগতিপত্র)** and multi-page **A4 Landscape Class Tabulation Sheets (ফলাফল তালিকা)** generated 100% offline via Android `PdfDocument` + `StaticLayout` + bundled static `NotoSansBengali` fonts (`PdfGenerator.kt`).
- **Offline Security & Backup:** SQLCipher-encrypted SQLite database with key stored in Android Keystore (`flutter_secure_storage`), optional 4-digit PIN + biometric unlock + 8-character recovery code, and SHA-256 checksummed `.srmbackup` export/restore.

---

## Developer Build & Verification
```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64,android-arm --no-tree-shake-icons
```

### Verification Status (`v1.0.1`)
- `flutter analyze`: **0 issues found**
- `flutter test`: **8/8 passed**
- Split APKs verified to bundle both static `NotoSansBengali` TTFs and matching `libsqlcipher.so`.
