# Spendly Build & Release Guide

## Prerequisites
- **Flutter SDK**: `3.50.0` (Dart `3.14.0`)
- **Windows 11 Build Toolchain**: Visual Studio 2022 (`17.14+`) with "Desktop development with C++" and Windows 10/11 SDK (`10.0.26100.0`).
- **Android Build Toolchain**: Android SDK Platform `36` (`D:\Android\sdk`), OpenJDK `17`, Gradle `8.x`.
  - Note: `android/gradle.properties` sets `kotlin.incremental=false` to prevent Kotlin 2.x Windows cross-drive incremental cache lock errors when Pub Cache (`C:`) and project workspace (`D:`) reside on different drives.

## 1. Install Dependencies & Verify Quality
```powershell
flutter pub get
flutter analyze --no-fatal-infos
flutter test --reporter expanded
```

## 2. Build Windows 11 Release (`x64`)
```powershell
flutter build windows --release
```
- **Output Executable**: `build\windows\x64\runner\Release\spendly.exe` (`84,480 bytes`, SHA-256: `4F2416587922F5D0FC225118C09D17A8CCB9F6DFD1CF975DB7C9767955C20F4E`)
- **Distribution Bundle**: Distribute the entire `build\windows\x64\runner\Release\` folder (`35.67 MB`, containing `spendly.exe`, `flutter_windows.dll`, `sqlite3.dll`, `url_launcher_windows_plugin.dll`, `dartjni.dll`, and `data/`).

## 3. Build Android Release APK
```powershell
flutter build apk --release
```
- **Output APK**: `build\app\outputs\flutter-apk\app-release.apk` (`70,434,733 bytes` / `67.17 MB`, SHA-256: `2A4165588F74C829C60F996E9F0FCFF7A1D2A293B0766729E532CE0EFE9BEF6D`)
- **Package ID**: `com.spendly.spendly` (`versionName 1.0.0`, `versionCode 1`, `minSdk 24`, `targetSdk 36`)
- **Offline Privacy Profile**: `android.permission.INTERNET` is used only by the updater and by local sync, which are both off until the person allows them. Zero OAuth deep-link intent filters.
- **Install on Connected Device**:
  ```powershell
  adb install -r build\app\outputs\flutter-apk\app-release.apk
  ```

## 4. Production Android Signing Note
Before publishing to Google Play or public distribution, generate a dedicated release keystore and configure `signingConfigs.release` in `android/app/build.gradle.kts` via an untracked `android/key.properties` file.
