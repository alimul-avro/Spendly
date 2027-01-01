# Spendly — Compiled Build Output Locations

**Build Date:** 2026-11-20  
**Flutter SDK:** `3.50.0` (Dart `3.14.0`)  
**Static Analysis:** `flutter analyze --no-fatal-infos` → **0 errors, 0 warnings**  
**Automated Tests:** `flutter test` → **36 / 36 PASSED**

---

## 1. Windows 11 Desktop Release (`x64`)

- **Build Status:** SUCCEEDED (`flutter build windows --release`, runtime launch verified)
- **Complete Required Release Folder:**
  ```text
  d:\Projects\SPENDLY\build\windows\x64\runner\Release\
  ```
- **Main Executable:**
  ```text
  d:\Projects\SPENDLY\build\windows\x64\runner\Release\spendly.exe
  ```
- **Artifact Sizes:**
  - `spendly.exe`: `84,480 bytes` (`82.5 KB`)
  - Complete `Release\` bundle (required for distribution): `39,674,069 bytes` (`37.84 MB`)
  - Key bundled runtime DLLs: `flutter_windows.dll` (`20.34 MB`), `harfbuzz_ffi.dll` (`2.56 MB`), `sqlite3.dll` (`1.65 MB`), `url_launcher_windows_plugin.dll` (`96.0 KB`), `dartjni.dll` (`60.5 KB`) + `data/` folder.
- **Executable SHA-256:**
  ```text
  92DE5BEBBC7B1F2DBE1FAA7249E3D193028BE9AB12D56AAF8A75231A46F23844
  ```
- **How to Locate & Launch on Windows 11:**
  1. Open File Explorer and navigate to `d:\Projects\SPENDLY\build\windows\x64\runner\Release\`.
  2. Double-click `spendly.exe` (or run `.\build\windows\x64\runner\Release\spendly.exe` in PowerShell).
  3. **Important:** When copying or sharing the Windows app, copy the **entire `Release\` folder** (do not copy `spendly.exe` alone, because it requires the accompanying DLLs and `data\` directory in the same folder).

---

## 2. Android Release APK

- **Build Status:** SUCCEEDED (`flutter build apk --release`, `aapt2` & ZIP contents verified; no physical Android device was connected via ADB for live hardware execution)
- **APK File Path:**
  ```text
  d:\Projects\SPENDLY\build\app\outputs\flutter-apk\app-release.apk
  ```
- **APK Size:** `78,398,970 bytes` (`74.77 MB`)
- **APK SHA-256:**
  ```text
  51A08266B72F3C9481684F3392B4C84FA7C86D0C5BD66F4FEA486294C875A61C
  ```
- **Package Metadata:**
  - Application ID: `com.spendly.spendly`
  - Version: `1.0.0` (`versionCode: 1`)
  - Min SDK: `24` (Android 7.0) • Target SDK: `36`
  - Permissions: Zero `INTERNET` permission (v1.1.0 adds it for the updater), zero broad external storage permissions.
  - Bundled Native HarfBuzz Libraries: `arm64-v8a`, `armeabi-v7a`, `x86_64` (`libharfbuzz_ffi.so`).
- **How to Install on an Android Device:**
  - **Option A — Direct File Transfer:** Copy `d:\Projects\SPENDLY\build\app\outputs\flutter-apk\app-release.apk` to your Android phone (via USB, Quick Share, or SD card), open it in the device's file manager, allow installing unknown apps if prompted, and tap **Install**.
  - **Option B — Via ADB (USB or Wireless Debugging):**
    ```powershell
    adb install -r "d:\Projects\SPENDLY\build\app\outputs\flutter-apk\app-release.apk"
    ```
