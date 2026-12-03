# مخزني | Makhzani

Flutter inventory/POS prototype using local SQLite, Arabic RTL and English LTR interfaces.

## Features
- Product catalogue and stock tracking
- Barcode lookup/scanning (mobile_scanner)
- POS cart, sales, discounts and payment methods
- Purchases and supplier/cost snapshots
- Low-stock views and stock movement ledger
- Sales history and item-level returns
- Date-filtered sales summaries
- Excel inventory/report export and product import
- Product edit/archive/restore
- SQLite backup export and integrity check
- Arabic/English localization

## Run locally

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

For Android:

```sh
flutter build apk --debug
```

The APK will be written to `build/app/outputs/flutter-apk/app-debug.apk`.

For iOS, macOS and Xcode are required:

```sh
flutter pub get
cd ios
pod install
cd ..
flutter build ios --release --no-codesign
```

A locally signed `.ipa` is only possible through a valid Apple signing certificate and provisioning profile.

## Cloud builds

GitHub Actions can build an unsigned/debug Android APK. iOS builds require a macOS runner and Apple signing credentials.

Do not commit certificates, provisioning profiles, keystores, passwords or API keys.

## Production notice

This is a local-database prototype. Before financial or production use, test migrations, backup/restore, signed builds, printing, accounting rules, tax rules, access control and real-device behavior.
