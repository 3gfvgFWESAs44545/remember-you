# Development

[Project home](../README.md) · [User guide](user-guide.md)

## Run and test

Install Flutter and run these commands from the repository root. Android builds also require the Android toolchain.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

For the browser preview:

```sh
flutter build web --no-web-resources-cdn
python tool/serve_preview.py
```

Open http://127.0.0.1:8767. On Windows, the preview launchers open an existing build on this computer or serve it to a phone on the same Wi-Fi. Browser data is separate for each origin and profile. Offline reload and encrypted browser backups require localhost or HTTPS.

## Repository layout

| Path | Contents |
| --- | --- |
| lib/app | Shared design and app styling |
| lib/features | Onboarding, Home, planning, shopping, household and backup interfaces |
| lib/data | Drift-backed data, workspace setup and backups |
| lib/sync | GitHub household repository validation, invitations and snapshot merging |
| android | Android build and platform integrations |
| web | Browser shell and SQLite/Drift worker assets |
| test and tool | Flutter tests, preview tooling and Android smoke checks |
| docs | User guides and screenshots |

The SQLite module and Drift worker in web come from [Drift 2.35.4](https://github.com/simolus3/drift/releases/tag/drift-2.35.4). Update them together when changing Drift.

## Android development releases

The Android test workflow uses the repository’s signing secret to build an upgrade-compatible APK. Test a development build on the emulator before publishing. Keep code and releases in this private source repository. Use separate private repositories with fictional records for household sync testing.
