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
| `test`, `tool` | Flutter tests, preview scripts, the guide screenshots and Android smoke tests |
| `docs` | Guides and screenshots |

Large screens are split into `part` files of the same library. Each part extends the screen's private `State` class with methods for one area, and calls `_update` in place of `setState`. In `lib/features/occasions`, `planning_page.dart` is the list screen for Occasions, Gift ideas and Life Admin. Next to it are `planning_occasions.dart`, `planning_gifts.dart`, `planning_life_admin.dart` and `planning_record_editor.dart`. In `lib/features/home`, `home_page.dart` is the shell. Next to it are `home_dashboard.dart` for the Home cards, `home_navigation.dart` for sections, the + button and settings, `home_dock.dart` for the bottom bar and `home_widgets.dart` for small shared widgets.

Tapping works the same everywhere, so use the shared pieces for anything new. `lib/app/item_sheet.dart` has `showItemSheet` for an item's own panel (details, one main button, the pencil and **⋯**), `ItemButtons` for the same pencil and **⋯** on a full page, `showEditSheet` for editing and `confirmDelete` for the question before a delete. Rows don't carry edit or delete buttons. `lib/app/back.dart` makes the back gesture close an open panel before the page behind it, which Android's predictive back wouldn't do by itself because each section has its own navigator.

The SQLite module and Drift worker in `web` come from the same Drift release. Update them together. [Drift release assets](https://github.com/simolus3/drift/releases/tag/drift-2.35.4).

## Records, settings and sync

Everything except shopping items is kept in `household_records`: a kind, such as `occasions` or `renewals` (Life Admin), and its fields as JSON text. Settings have their own `settings` table, one row per key.

`lib/data/record_fields.dart` lists, for each kind, the fields shared with a household and the fields that link to another record. Add a new field there when it should sync with a household; fields not listed stay on the phone and survive other members' edits. When you add one, bump the version in `shared_planning.dart` so existing households share it, and raise `householdDataVersion`.

A household member is a person whose shared `member` field holds the name tasks are assigned to. `household_people.dart` has the rules for them: what's planned for a member isn't put in the sync journal, and `loadRecords` leaves it out on that member's own phone. Use `loadPeopleToBuyFor` in place of `loadRecords(RecordKind.people)` for anything about presents.

`householdDataVersion` in `record_fields.dart` is written into the shared files. `household_sync.dart` compares it before reading or saving anything: a phone that's behind is locked out, and a phone that's ahead is locked out unless it's the owner's, which moves the data up. Raise it whenever the shape or meaning of the shared data changes, and never for changes that stay on the phone, because raising it locks out everyone who hasn't updated. `household_version_test.dart` fails if the shared fields change without it. Each phone reports its version in `remember-you-versions.json`, which the household settings read.

Personal backups carry every setting except those listed in `personal_backup.dart` as belonging to the phone.

Rules that don't draw anything, such as checklists, plan progress, birthdays and repeating dates, live in `lib/data` so screens and reminders share them without importing each other.

## In-app updates

`lib/features/updates` reads the repository's releases without signing in, so it only works while the repository is public. It offers `remember-you-<version>.apk`, or `remember-you-<version>-arm64.apk` where the phone can use it, and compares version names: `1.0.3-dev.5` comes before `1.0.3`. Keep those file names and the `v<version>` tags. `AppUpdater.kt` downloads the APK, checks it against GitHub's SHA-256 and opens Android's installer. Android refuses an APK signed with a different key or with a lower build number.

## Test and publish an Android build

1. Raise the version and the Android build number in `pubspec.yaml`, and write what’s new in `docs/releases/<version>.md`. Merge both into `main`.
2. Run the **Publish build** workflow on `main` from the **Actions** tab. It runs the analyser and tests, builds with the project’s signing key from `ANDROID_DEV_KEYSTORE_BASE64`, tags the source and publishes the release. A version that’s already out is skipped.
3. Install it over the previous version on a phone, and check your data is still there.

- A version such as `0.1.0-dev.28` becomes a GitHub prerelease. The workflow builds it with `--dart-define=REMEMBER_YOU_DEBUG_TOOLS=true`, so Settings shows **Debug tools**.
- A version such as `1.0.0` becomes a full release and is marked as the latest. It has no debug tools, and its Dart code is obfuscated, with the symbols kept as a workflow artifact.

Both kinds of build use the same signing key, so a release installs over a dev build. The Android build number must always go up.

The **Android test APK** workflow builds an APK without publishing it, then runs `tool/android_smoke_test.py` on an emulator to check setup, backup and restore.

The **Keep recent dev builds** workflow runs when a prerelease is published. It keeps the three most recently published dev APK releases and removes older release entries and downloads. Git tags remain available for older source revisions.

## Sample data and screenshots

The screenshots in the README and guides are taken by a script, with made-up people and plans. After changing how a screen looks, retake them on Linux with the Noto Color Emoji and DejaVu fonts installed:

```sh
flutter test --update-goldens tool/guide_screenshots_test.dart
```

The festive icons, decorations and pictures are drawn in `tool/festive_drawings.py`, which writes `lib/app/festive_drawings.dart`. `tool/notification_icons_test.dart` saves the same icons as PNGs for phone reminders. After changing a drawing, follow the steps at the top of `tool/festive_drawings.py`, then check the cards, plans, lists and empty screens in dark and light:

```sh
flutter test --update-goldens tool/festive_screenshots_test.dart
```

The pictures are saved in `build/festive`.

The everyday painted icons come from `tool/painted_drawings.py`, and the extra ones for shopping aisles from `tool/aisle_drawings.py`. Run `python3 tool/painted_drawings.py`, then `dart format lib/app/painted_drawings.dart`. A new aisle icon also needs a name and search words in `lib/features/shopping/aisle_icons.dart`. After changing a list's icon, also run `flutter test tool/home_screen_icons_test.dart` and raise `DRAWN` in `ListActions.kt`, so its home screen icon changes too.

To try the app with the same sample records, use **Settings → Debug tools → Add dummy data** in a debug run or a dev build. Keep live household records, account tokens and signing keys out of screenshots and commits.
