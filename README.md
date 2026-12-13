# RJ Video (v1.2.6+1) — Flutter Android App

Pure Flutter Android app (`package: com.rjvibe.app`) with persistent state, native ExoPlayer media playback, in-app WebView browser with AdBlock filtering, real HTTP file downloader, PIN-protected Private Vault, 100+ media portals, and 50 Free AI Models directory.

## Build APK Locally (PC / Android Studio / Flutter CLI)
```bash
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build apk --release
```
Output APK:
`build/app/outputs/flutter-apk/app-release.apk`

## Build APK in the Cloud (GitHub Actions)
1. Upload the contents of this `flutter-app` folder (including `.github/workflows/build-apk.yml`) to a GitHub repository.
2. Open the **Actions** tab on GitHub and run **Build RJ Video Android APK** (or push to `main`).
3. Download the generated **RJ-Video-v1.7.2-APK** (`app-release.apk`) artifact on your Android phone and install it.
