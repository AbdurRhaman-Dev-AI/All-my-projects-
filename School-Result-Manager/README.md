# School Result Manager (স্কুল ফলাফল ব্যবস্থাপক)

Offline-first Android application built with **pure Flutter & Dart** for school teachers in Bangladesh to manage students, examination marks, scanned exam documents, automatic NCTB grading/GPA calculations, and printable Bengali/English PDF report cards.

## Latest Release APK
- **APK:** [`release/School-Result-Manager-v1.0.0.apk`](release/School-Result-Manager-v1.0.0.apk) (`58.36 MB`)
- **Targets:** `arm64-v8a`, `armeabi-v7a` (Android 7.0+ / API 24+)
- **Offline fonts & encryption:** Bundled static `NotoSansBengali` (Regular & Bold) and SQLCipher native libraries (`libsqlcipher.so`).

## Key Features
- **Uncluttered 4-Card Home Dashboard:**
  1. ১ম পর্ব (First Term)
  2. ২য় পর্ব (Second Term)
  3. ৩য় পর্ব (Third Term)
  4. চূড়ান্ত ফলাফল (Final Result)
- **Consistent Examination Structure:** Each term includes Monthly Test (20 marks) and Term Examination (80 marks), combining to 100 marks/term and 300 marks/year per subject.
- **6 Default Subjects (Customizable):** বাংলা (Bangla), ইংরেজি (English), গণিত (Mathematics), ধর্ম (Religion), চারু ও কারুকলা (Art), বিজ্ঞান (Science) — with snapshot preservation so changing subject settings never corrupts historical exam records.
- **Student Management:** Add/edit/delete with confirmation, search by name/roll (Bengali or English digits), filter by class/section/year, duplicate-roll prevention (`UNIQUE(roll_number, class_name, section, academic_year)`), optional compressed photo, and Excel (`.xlsx`) / CSV bulk import.
- **Fast Bulk Mark Entry:** Roll-ordered input accepting both Bengali (`০-৯`) and English (`0-9`) digits, live validation, distinct Absent (`অনুপস্থিত`) toggle, unsaved-change protection, and scan shortcut.
- **Offline Document Scanner:** Live camera preview with A4 guide frame, flash toggle, gallery fallback, pure-Dart rotate/crop/filter processing (`Original`, `Enhanced`, `Grayscale`, `B&W Scan`), linked to students/subjects/terms.
- **Automatic NCTB 5.0 Grading & Native Bengali PDFs:**
  - Individual A4 Portrait **Report Cards (প্রগতিপত্র)**
  - Multi-page A4 Landscape **Class Tabulation Sheets (ফলাফল তালিকা)**
  - HarfBuzz-shaped Bengali rendering via Android `PdfDocument` + `StaticLayout` + bundled `NotoSansBengali` fonts (`PdfGenerator.kt`).
- **Local Security & Backup:** SQLCipher-encrypted SQLite (`flutter_secure_storage` key in Android Keystore), 4-digit PIN lock + biometric unlock + 8-character offline recovery code, and SHA-256 checksummed `.srmbackup` export/restore.

## Build & Verify
```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64,android-arm --no-tree-shake-icons
```

## Verification Status (v1.0.0)
- `flutter analyze`: **0 issues found**
- `flutter test`: **8/8 passed**
