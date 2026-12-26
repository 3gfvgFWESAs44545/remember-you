# Development

[Project home](../README.md) · [User guide](user-guide.md) · [Household setup](household-guide.md)

## Run the app

Install Flutter. For an Android build or emulator run, also set up the Android SDK. Run these commands from the repository root.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

For the browser preview, build and serve the Flutter web app.

```sh
flutter build web --no-web-resources-cdn
python tool/serve_preview.py
```

The preview is available on port 8767 at localhost by default. The Windows launchers can open it on this computer or serve it to another device on the same Wi-Fi. Browser storage depends on the origin and profile. Use localhost or HTTPS for offline reload and encrypted backups in the browser.

## Source layout

| Path | What’s there |
| --- | --- |
| `lib/app` | Theme, assets and shared interface components |
| `lib/features` | One folder per area of the app: `home`, `people`, `occasions`, `life_admin`, `lists`, `shopping`, `recommendations`, `reminders`, `household`, `backup`, `settings`, `onboarding` and `updates` |
| `lib/data` | Storage (`app_database.dart`), the fields each record kind keeps (`record_fields.dart`), date and plan rules, backup and household data |
| `lib/sync` | GitHub access, repository validation and merge logic |
| `android` | Android build configuration and platform integrations |
| `web` | Browser shell, SQLite module and Drift worker |
| `test`, `tool` | Flutter tests, preview scripts and Android smoke tests |
| `docs` | Guides and screenshots |

Large screens are split into `part` files of the same library. Each part extends the screen's private `State` class with methods for one area, and calls `_update` in place of `setState`. In `lib/features/occasions`, `planning_page.dart` is the list screen for Occasions, Gift ideas and Life Admin. Next to it are `planning_occasions.dart`, `planning_gifts.dart`, `planning_life_admin.dart` and `planning_record_editor.dart`. In `lib/features/home`, `home_page.dart` is the shell. Next to it are `home_dashboard.dart` for the Home cards, `home_navigation.dart` for sections, the + button and settings, `home_dock.dart` for the bottom bar and `home_widgets.dart` for small shared widgets.

The SQLite module and Drift worker in `web` come from the same Drift release. Update them together. [Drift release assets](https://github.com/simolus3/drift/releases/tag/drift-2.35.4).

## Records, settings and sync

Everything except shopping items is kept in `household_records`: a kind, such as `occasions` or `renewals` (Life Admin), and its fields as JSON text. Settings have their own `settings` table, one row per key.

`lib/data/record_fields.dart` lists, for each kind, the fields shared with a household and the fields that link to another record. Add a new field there when it should sync with a household; fields not listed stay on the phone and survive other members' edits. When you add one, bump the version in `shared_planning.dart` so existing households share it, and raise `householdDataVersion`.

`householdDataVersion` in `record_fields.dart` is written into the shared files. `household_sync.dart` compares it before reading or saving anything: a phone that's behind is locked out, and a phone that's ahead is locked out unless it's the owner's, which moves the data up. Raise it whenever the shape or meaning of the shared data changes, and never for changes that stay on the phone, because raising it locks out everyone who hasn't updated. `household_version_test.dart` fails if the shared fields change without it. Each phone reports its version in `remember-you-versions.json`, which About reads.

Personal backups carry every setting except those listed in `personal_backup.dart` as belonging to the phone.

Rules that don't draw anything, such as checklists, plan progress, birthdays and repeating dates, live in `lib/data` so screens and reminders share them without importing each other.

## In-app updates

`lib/features/updates` reads the repository's releases without signing in, so it only works while the repository is public. It offers `remember-you-<version>.apk`, or `remember-you-<version>-arm64.apk` where the phone can use it, and compares version names: `1.0.3-dev.5` comes before `1.0.3`. Keep those file names and the `v<version>` tags. `AppUpdater.kt` downloads the APK, checks it against GitHub's SHA-256 and opens Android's installer. Android refuses an APK signed with a different key or with a lower build number.

## Test and publish an Android build

1. Increment the version and Android build number in `pubspec.yaml`. Run analysis and tests.
2. Build with the repository’s development signing key. The **Android test APK** workflow reads `ANDROID_DEV_KEYSTORE_BASE64` from repository secrets and saves the APK as a workflow artifact.
3. Check a clean install and an in-place update from the previous APK. The Android smoke workflow exercises the encrypted backup and restore flow on a disposable emulator.
4. Attach the verified APK to a prerelease in the source repository, tag the exact source revision, and record the user-visible changes in the release notes.

The **Publish build** workflow on the `dev-combined` branch does steps 2 and 4 when `pubspec.yaml` gets a new version. It reads the notes from `docs/releases/<version>.md`.

- A version such as `0.1.0-dev.28` becomes a GitHub prerelease. The workflow builds it with `--dart-define=REMEMBER_YOU_DEBUG_TOOLS=true`, so Settings shows **Debug tools**.
- A version such as `1.0.0` becomes a full release and is marked as the latest. It has no debug tools, and its Dart code is obfuscated, with the symbols kept as a workflow artifact.

Both kinds of build use the same signing key, so a release installs over a dev build. The Android build number must always go up.

The **Keep recent dev builds** workflow runs when a prerelease is published. It keeps the three most recently published dev APK releases and removes older release entries and downloads. Git tags remain available for older source revisions.

## Sample data and screenshots

Use an isolated app profile and fictional records when refreshing the guides. **Settings → Debug tools → Add dummy data** fills the personal workspace’s core sections. Optional lists can be populated through **Lists** (tap the gear) and the normal add flows. The household screenshots use two fictional identities and a local GitHub API fixture. Keep live household records, account tokens and signing keys out of screenshots and commits.
