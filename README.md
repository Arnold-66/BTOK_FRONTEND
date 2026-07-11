### Prerequisites

- **Flutter SDK** (Dart ^3.7) — https://docs.flutter.dev/get-started/install
- **JDK 17** — point Flutter at it: `flutter config --jdk-dir <path-to-jdk17>`
- **Android SDK** (installed automatically with Android Studio)
- An Android phone with USB debugging, or an emulator (minSdk 26)

### Steps

```bash
flutter pub get
flutter run                          # debug, on a connected device
flutter build apk --release --split-per-abi   # release APKs
```

Release APKs land in `build/app/outputs/flutter-apk/`; install
`app-arm64-v8a-release.apk` on modern phones.