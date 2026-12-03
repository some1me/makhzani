# مخزني | Makhzani

Flutter inventory/POS prototype using local SQLite, Arabic RTL and English LTR.

## Features implemented so far
- Product catalogue, barcode lookup/scanning, and basic POS cart.
- Transactional checkout with stock validation, discount/payment method, sale lines and stock movement ledger.
- Product editing, archiving/restoring, and input validation.
- Purchase entry with supplier text, cost snapshots, and inventory replenishment.
- Excel product-template export/import and multi-sheet inventory, low-stock, sales and purchase reports.
- Sales history, date filters, estimated period summaries, and item returns with stock restoration.
- Local database schema migrations, backup export/integrity check, and Flutter CI checks.

## Run locally
Install a compatible Flutter stable SDK, Android Studio/Android SDK, then from the repository root:

```sh
flutter doctor
flutter pub get
flutter analyze
flutter test
flutter run
```

If platform folders are missing, generate scaffolding with `flutter create . --platforms android,ios`. Camera testing requires a camera-capable device. iOS builds require macOS and Xcode.

## Build and test Android APK
A physical Android phone or tablet (including Android 15) can install an APK, subject to supported CPU architecture and Android version. A tablet running Android is suitable; an Apple iPad runs iPadOS and cannot install APK files.

1. Install Flutter and Android SDK on a supported Windows/macOS/Linux computer and check `flutter doctor`.
2. Connect an Android device with USB debugging enabled, or use an emulator if the computer has enough memory.
3. Run these commands from the project root:

```sh
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run
flutter build apk --release
```

The release APK is normally written to `build/app/outputs/flutter-apk/app-release.apk`. For private testing, install/share the APK and allow installation from that source on the device when Android asks. For a public release or repeatable upgrades, configure a private Android release keystore and keep it outside source control; never commit signing passwords or keystore files.

## Cloud build and iPhone testing
If you do not have a recent Mac, a cloud CI provider with macOS build workers (for example, Codemagic) can build the iOS app and Android APK. Start by connecting this GitHub repository and selecting the Flutter project. Configure the Flutter version to match the project/CI, select the feature branch or a tag, and add build steps for `flutter pub get`, `flutter analyze`, `flutter test`, and platform builds.

For Android, request a release APK artifact. For iOS physical-device testing, configure Apple code signing in the provider's secure signing settings. An installable ad-hoc IPA requires an Apple signing certificate and provisioning profile that includes each test device's UDID; TestFlight distribution requires App Store Connect setup and the applicable Apple Developer membership. Downloading an IPA alone does not bypass Apple's signing/provisioning requirements. Never commit `.p12`, `.mobileprovision`, API keys, passwords, or keystores to this repository; store credentials only in the CI provider's encrypted secrets/signing vault.

Use the provider's current official Flutter/iOS signing guide for exact UI steps, as service plans and screens can change. Build for the iOS versions supported by the selected Xcode and project deployment target. Older iPhones may not support the newest iOS releases; test on the actual device. Jailbreaking is not required for normal signed development/ad-hoc installation and is not recommended as a substitute for provisioning.

## Troubleshooting
- `flutter doctor` reports missing tools: install the indicated Android SDK components and accept Android licenses with `flutter doctor --android-licenses`.
- Device not listed: check cable, USB debugging/authorization, then rerun `flutter devices`.
- iOS build unavailable: use a macOS/Xcode cloud worker and set up valid signing credentials.
- Build/test failure: save the complete terminal output and CI log; the project has not been verified on every device/OS combination.

## Important
This is a prototype, not yet suitable as the only business accounting system. Test migrations on a copy of existing data and back up business records. Backup export and database integrity checks are available, but a complete in-app restore workflow still requires implementation and testing. Returns, persistent customer/supplier profiles, receipt printing, full profit analytics, access control, and production release/device verification may require further implementation. Run `flutter analyze` and `flutter test` against the exact commit before relying on a build.
