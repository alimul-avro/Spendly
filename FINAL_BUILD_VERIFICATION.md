# Spendly — Final Build Verification Report
**Date:** 2026-11-20  
**Flutter SDK:** `3.50.0` (Dart `3.14.0`)  
**Platforms Verified:** Windows 11 (`x64` Release) & Android (`arm64` / universal Release APK)

---

## 1. Static Analysis & Automated Test Verification

| Check | Exact Command | Exit Code | Result |
|---|---|---|---|
| Dependencies | `flutter pub get` | `0` | Clean (`app_links`, `flutter_secure_storage`, `http` removed) |
| Static Analysis | `flutter analyze --no-fatal-infos` | `0` | **0 errors, 0 warnings** (22 Flutter 3.50 `material.dart` deprecation `info`s only) |
| Automated Tests | `flutter test --reporter expanded` | `0` | **36 / 36 PASSED** (0 failures, 0 overflows) |
| Google OAuth Audit | PowerShell `Select-String` across `lib/`, `test/`, `pubspec.yaml`, `AndroidManifest.xml` | `0` | **0 Google OAuth / Drive / Sheets code or dependency references** |
| Bengali PDF Visual Audit | WinRT `Windows.Data.Pdf.PdfDocument` render of HarfBuzz-shaped 5-page bilingual PDF to `1400px` PNGs + visual inspection | `0` | Verified authentic HarfBuzz GSUB/GPOS conjuncts (`সর্বোচ্চ`, `রাষ্ট্র`, `শ্রদ্ধা`, `স্বাধীনতা`, `দৃষ্টান্ত`, `কার্যক্রম`, `ব্যাংক`, `সম্পূর্ণ`, `প্রয়োজনীয়`), reph, vowel signs, `৳` Lakh/Crore Bengali numerals, SVG logo, repeated table headers, `পৃষ্ঠা ১ / ৫` |

---

## 2. Windows 11 Release Build (`x64`)

- **Build Command**:
  ```powershell
  Remove-Item -Recurse -Force "d:\Projects\SPENDLY\build\windows\x64\runner\Release"
  flutter build windows --release
  ```
- **Build Duration**: `94.8s` (clean Release directory rebuild)
- **Executable Path**: `d:\Projects\SPENDLY\build\windows\x64\runner\Release\spendly.exe`
- **Executable Size**: `84,480 bytes` (`82.5 KB`)
- **Total Release Bundle Size** (`Release\` directory including `data/` & DLLs): `39,674,069 bytes` (`37.84 MB`)
- **Executable SHA-256**:
  ```text
  92DE5BEBBC7B1F2DBE1FAA7249E3D193028BE9AB12D56AAF8A75231A46F23844
  ```
- **Bundled Runtime DLLs Verified** (zero leftover OAuth/secure-storage DLLs):
  - `flutter_windows.dll` (`20,832.5 KB`)
  - `harfbuzz_ffi.dll` (`2,616.5 KB`)
  - `sqlite3.dll` (`1,690.5 KB`)
  - `url_launcher_windows_plugin.dll` (`96.0 KB`)
  - `dartjni.dll` (`60.5 KB`)
- **Runtime Launch Verification**: Launched `spendly.exe` directly from `Release\` directory, verified live process (`PID=10272`, `HasExited=False` after 3 seconds with zero crash), and closed cleanly.

---

## 3. Android Release APK Build

- **Build Command**:
  ```powershell
  flutter build apk --release
  ```
- **Build Duration**: `309.3s`
- **APK Path**: `d:\Projects\SPENDLY\build\app\outputs\flutter-apk\app-release.apk`
- **APK Size**: `78,398,970 bytes` (`74.77 MB`)
- **APK SHA-256**:
  ```text
  51A08266B72F3C9481684F3392B4C84FA7C86D0C5BD66F4FEA486294C875A61C
  ```
- **Manifest, Permissions & Native Library Verification (`aapt2` + APK ZIP inspection)**:
  - `package`: `com.spendly.spendly`
  - `versionCode`: `1`, `versionName`: `1.0.0`
  - `application-label`: `Spendly`
  - `minSdkVersion`: `24`, `targetSdkVersion`: `36` (`compileSdkVersion: 36`)
  - `launchable-activity`: `com.spendly.spendly.MainActivity`
  - **Permissions**: ONLY `com.spendly.spendly.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (AndroidX internal broadcast guard). **Zero `android.permission.INTERNET`**, **zero storage permissions**, **zero OAuth redirect intent filters**.
  - **Native HarfBuzz Libraries**: `lib/arm64-v8a/libharfbuzz_ffi.so`, `lib/armeabi-v7a/libharfbuzz_ffi.so`, `lib/x86_64/libharfbuzz_ffi.so` + all `HindSiliguri-*.ttf` fonts bundled cleanly.
- **Physical Device / Emulator Status**: `adb devices -l` reported zero connected Android devices or emulators at verification time; APK installation on physical hardware was not executed in this run and can be installed directly via `adb install -r build\app\outputs\flutter-apk\app-release.apk`.
