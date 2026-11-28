# Remember You

Remember You is a planned Android-first, offline-first household organiser built with Flutter. It stores data on the device in SQLite using Drift so everyday tasks work without an internet connection.

## Development checklist

Updated 27 November 2026. The web preview is the current development target.
Check off an item when its stated verification is complete.

### Done

- [x] **Source repository** — Confirmed `remember-you` is private and has the initial project README on `main`. [GitHub repository](https://github.com/3gfvgFWESAs44545/remember-you)
- [x] **Source handoff** — Published the verified 78-file Flutter source snapshot on the private [`app-source` branch](https://github.com/3gfvgFWESAs44545/remember-you/tree/app-source) for review.
- [x] **Personal setup** — Welcome, no-login setup, people and occasion selection. Records save locally in SQLite through Drift.
- [x] **Short-screen setup** — Added a scroll indicator and verified that all personal setup steps can be completed at 320 × 500. Each new step starts at the top.
- [x] **Household onboarding design** — Reviewed the six setup screens at 390 × 844 and completed the flow with a fictional repository. Occasion choices follow the concept’s order, with Birthdays and Anniversary ahead of the optional Mother’s Day and Father’s Day presets.
- [x] **Home and Occasions** — Watercolor dashboard, compact Christmas feature, upcoming dates and progress, and tappable occasion and birthday checklists. A phone-sized Chrome check confirmed that completing a Christmas task moves it to Done and updates the Home count.
- [x] **Bottom navigation and Quick add** — Home, Occasions, Quick add, Shopping and Settings stay available throughout the app. Settings opens People, Life Admin and Gifts. Quick add opens the item, gift, person, occasion or renewal form.
- [x] **Illustrated occasion presets** — Home and occasion plans show artwork for Christmas, Easter, birthdays, anniversaries and popular holidays. The occasion picker prefills dates and recurrence for presets including St Patrick’s Day, Bonfire Night, Boxing Day and US Thanksgiving.
- [x] **Family dates on Home** — Added a sample birthday and anniversary through setup in phone-sized Chrome. Both appeared below the Christmas feature, displayed their date status, and opened their own checklists from Home.
- [x] **People and Gifts** — Person profiles, gift ideas by recipient, searchable gifts, and yearly gift history. Automated tests verify private surprises stay on the original device during simulated sync.
- [x] **Recipient gift ideas** — Verified in phone-sized Chrome that the round **+** adds a gift for the selected person and that the saved card shows its **Private surprise** label.
- [x] **Private gift ideas on Android** — In the dev.2 APK on Android 14, added a gift from a recipient’s Gift ideas screen. After force-stopping and reopening the app, the idea was still under the same recipient and marked **Private surprise**.

- [x] **Shopping field accessibility** — Flutter verifies that Item and Aisle each expose one label on their editable control.
- [x] **Shopping catalogue on Android** — In the dev.2 APK on Android 14, checked off a bakery item and re-added it from Collected. The item returned to its original aisle with its quantity and notes intact.
- [x] **Life Admin workflow** — Due-soon and overdue filters, provider and cost, recurring reminders, editable next dates, and policy history. Automated tests cover overdue custom renewals and saving old and new terms.
- [x] **Life Admin design** — Verified the compact overview and policy comparison in a phone-sized browser. Recording a sample renewal advanced the date by a year and retained the previous provider and cost.
- [x] **Life Admin on Android** — In the dev.2 APK on Android 14, a car insurance renewal advanced from November 28, 2026 to November 28, 2027. The detail screen showed the updated provider and amount alongside the previous policy.
- [x] **Personal backup and restore** — Verified in a phone-sized Chrome preview that the app downloads an encrypted backup, rejects a wrong password, and restores the same file into a fresh browser profile with the test person intact. Restore errors stay visible until retry, verified in Chrome and a Flutter widget test. Automated tests cover record links, private records, shopping details, renewal history, and rollback of invalid imports.
- [x] **Backup compatibility** — Personal backups retain legacy list tool preferences for compatibility with earlier builds. Restore also accepts backups without those preferences.
- [x] **Android restore safeguards** — The dev.2 APK rejected an incorrect password on Android 14. A retry with the correct password reached the empty-workspace check and preserved the existing shopping data.
- [x] **Restore during setup** — The illustrated Restore screen offers GitHub household restore and encrypted personal-file restore. A 390 × 844 widget check verified that both choices are visible and **Start fresh instead** returns to setup.
- [x] **Household groundwork** — Separate offline workspaces, member and invite screens, and GitHub sync with a session token. Simulated two-workspace tests cover changes made offline, checklist progress, renewals, and privacy.
- [x] **Household repository check** — Sync checks that the target is private and active. A regression test verifies that the development repository is rejected before any household data is read or written, even after a rename.
- [x] **Household settings design** — Verified the concept’s Members, Invite, Household space and Sync layout at phone size. A fictional household opened Members and Invites offline, and the screen indicated that repository privacy would be checked on sync.
- [x] **Web build and tests** — All 50 unit and widget tests pass, including the persistent dock, quick-add forms and holiday dates. Analysis of `lib` and `test` reported no errors or warnings. The preview SDK still reports informational Material import deprecations.
- [x] **Offline web preview** — With the local preview server stopped and Chrome offline, reloaded the app, added a sample person and reloaded again. Both the original and offline records were still present.
- [x] **Wi-Fi preview server** — Verified that the Windows LAN server serves the app at the computer’s private HTTP address. Phone-sized Chrome completed setup and retained a sample person after reloading that address. Reachability from a physical phone depends on the network and Windows firewall.
- [x] **Phone-sized design and navigation review** — Reviewed onboarding, Home, occasion plans, People and gift ideas, household settings, and backup and restore. Flutter checks the new dock and preset picker at 390 × 844.

### Next

The Android QA image has the system file picker but has neither the Play Store nor a Google Drive or OneDrive document provider. Cloud-folder verification needs a device that exposes a writable provider in Android’s folder picker.

Cancelling a change from the three-day schedule to weekly in the native folder picker preserved the three-day interval in both Android JobScheduler and the dev.2 backup settings after reopening the app.

- [ ] **Backup destinations** — The browser download and import round trip passed. An isolated Chrome check verified alternate-save cancellation and writing an encrypted backup to a real browser file handle supplied by a test picker. On Android 14, the dev.2 native save picker wrote an encrypted backup to a local folder. The exact file authenticated and contained the test occasion. The published dev.2 APK restored that file through the welcome screen in an empty emulator workspace and recovered Christmas. Save to a cloud folder exposed by the device still needs verification.
- [ ] **Scheduled Android backups** — An Android 14 emulator granted folder access, saved a daily schedule, and wrote an encrypted backup to the chosen local folder when Android JobScheduler was triggered. The widget test also covers cadence selection, status and stopping. A Flutter widget test also verifies that the Android restore screen imports a payload supplied by the mocked native picker and decryptor. The exact scheduled file authenticated and decrypted independently. The hosted emulator crashed during restore. A separate Windows-hosted Android 14 emulator successfully restored the exact scheduled file through the welcome screen, recovering the shopping item and Christmas checklist progress. On the Windows-hosted Android 14 emulator, Android ran the first daily backup while dev.2 was in the background, without a forced job. The file authenticated and contained the test occasion. Android retained the daily registration after reboot. The native JobScheduler registered the three-day and weekly intervals, and turning the schedule off removed its job. Multi-day execution and cloud-provider folders still need verification.

### Later shared testing

- [ ] **Live household test** — Verify GitHub connection, invites, sync and rejoin on two devices with a dedicated private household data repository. Follow the [two-device test checklist](#later-two-device-household-test).
- [ ] **Android verification** — Installation and local persistence passed on Android 14. A Flutter test verifies retrying a temporary notification initialization failure, scheduling a Life Admin reminder, and turning reminders off. On the Windows-hosted Android 14 emulator, the fixed release APK requested permission and delivered the Christmas reminder while the app was in the background. The test advanced the disposable device clock. Confirm delivery and timing on a physical device.
- [x] **Android development release** — Published the [dev.2 APK](https://github.com/3gfvgFWESAs44545/remember-you/releases/tag/v0.1.0-dev.2) with the reminder fix. The exact universal APK installed and launched on Android 14 and retained the local test workspace and reminder setting. Dev.1 users should export a backup before uninstalling because the signing keys differ.
- [x] **In-place Android upgrades** — GitHub Actions signs development APKs with the repository’s dev.3 keystore and verifies its certificate before uploading. The published [dev.4 APK](https://github.com/3gfvgFWESAs44545/remember-you/releases/tag/v0.1.0-dev.4) installed over dev.3 on Android 14 and preserved shopping and private gift data.
- [x] **Hosted Android build** — GitHub Actions built the APK after 46 Flutter tests passed. A separate runner downloaded and tested the exact candidate. The downloaded file passed checksum and Android signature verification.
- [x] **Android local workflow smoke test** — Android 14 verified installation, launch, personal setup, Christmas task completion and the updated Home count, and Shopping List persistence after a force-stop and restart.

## Planned features

- **Occasions and gifts** — Track recurring occasions, set reminders, and plan gifts with private surprises visible only to the person who records them.
- **Shopping list** — Household members can add and tick off items, sort the shared list by shop aisle, and quickly re-add purchases from a reusable item catalogue. Shopping items are undated.
- **Life Admin** — Track recurring renewals such as car and home insurance. Record the provider, amount paid, and notes. Completing an annual renewal schedules the following year's reminder.

## Modes
.0 ,
- **Personal mode** — Use the app locally with no login.
- **Household mode** — Sync shared records via GitHub using a separate private household data repository. This repository is for development and source code.

## Planned source layout

| Path | Purpose |
| --- | --- |
| `lib/features/` | Occasions, gifts, shopping, and Life Admin |
| `lib/data/` | Drift database, schema, migrations, and data access |
| `lib/sync/` | GitHub household sync |
| `android/` | Android platform project |
| `test/` | Unit and widget tests |
| `integration_test/` | End-to-end app tests |

The browser preview supports personal onboarding and saves records locally
through Drift. People, Occasions, Gifts, Shopping List, and Life Admin can
be used without signing in. Home shows the next birthday for each person,
open occasions and incomplete renewals ordered by date. Occasion cards include
checklist and gift progress. Tap a birthday or occasion to
open its checklist. A birthday plan shows gifts for the upcoming birthday,
keeps earlier gifts in its history and opens the person’s profile from the
person icon. Christmas includes an optional starter checklist.
Completing a recurring occasion resets the checklist for the next date and
moves the previous gifts into that occasion’s Gift history.
Open a person’s **Gift ideas** from People to plan for that recipient, or
search the full Gifts list by gift, recipient or occasion.
Life Admin shows renewals due in the next 60 days and offers an overdue filter.
When you record a renewal, confirm the provider, amount, reference, link and
notes. The app keeps the earlier details in history and proposes an editable
future date for recurring renewals. Shopping
List supports quantities, notes, aisle view, undo, and a searchable catalogue.
Tap **+ → Shopping list item** to add an item. Select a suggested past item as you type to reuse
its saved aisle, quantity and notes.
Use the pencil on the list or catalogue to change a name, aisle, quantity
or note. Editing keeps the item’s collected status. Open **Collected** to
search, edit or re-add past items. Close it to focus on what is left to buy.

Household mode uses a separate offline workspace per household data repository.
On first launch, choose **With my household**, enter the repository address
and choose **Set up a new household** to add people and select occasions while
offline. Choose **Join an existing household** to go straight to the sync prompt.
Remember You reopens the active household after a refresh. Leaving it in
**Household settings** returns to personal mode or setup, with the offline
household records available when you reopen it.

Sync requires a separate private GitHub repository with an initial commit and
a token with access to its contents. Sync can run once or repeat while the
household is open. The token is kept in memory for that session and is never
saved. Household shopping, people, occasions, and records marked Household can
sync. Private surprises and private renewals are kept on the device where they
were added. Changing a shared gift to private removes it from the active
household on the next sync, including when another device has an offline edit.
GitHub retains previous versions of shared data. The private source
repository is reserved for development.

Open **Household settings → Invite a household member** to find the data
repository’s GitHub settings and copy the household address. The repository
owner grants access through GitHub. After accepting, the recipient opens the same
address in Remember You and syncs with their own token.

GitHub’s current fine-grained token restrictions affect repository collaborators.
A classic token can grant access to other repositories available to that
account. See [GitHub’s token documentation](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens)
before choosing a token for a shared test.

### Later two-device household test

Use a dedicated private test repository and fictional records. On two devices,
open the same household and check the following:

1. Add an item on one device and sync. Sync from the other device, tick the
   item off, then confirm it moves to the catalogue on the first device.
2. Add a different item on each device while offline. Sync both devices and
   confirm both items appear on each list.
3. Create a person, an occasion, a gift marked Household, and a private surprise.
   Add a task to the occasion. Confirm the linked records and task arrive,
   check the task off from the second device, and sync the completion back.
   Confirm the private surprise stays on its original device.
4. Complete a shared Life Admin renewal and confirm the edited next date and
   renewal history arrive together.
5. Leave the household and confirm the personal records on each device are
   still independent.

Android includes opt-in phone reminders for birthdays, Occasions and Life Admin. The
browser uses the in-app Coming up list.

### Back up your personal data in the browser

On localhost or HTTPS, open **Settings → Backup and restore** from personal Home.
Use **On this device** to download a password-protected `.rybackup` file.
On browsers that support **Choose another location**, you can save the same
file directly to a local folder or a synced folder available on the device.
The backup contains people, occasions, gift links, shopping, aisle order,
and renewal history. The password is required to
restore the file.

In a fresh browser profile, select **Get started → Restore data** on the setup
choice screen. **Restore from a backup** imports personal data into an empty
workspace. **Restore from GitHub** reopens the separate household and prompts
for its sync token.

### Schedule personal backups on Android

Open **Settings → Backup and restore → Scheduled backups**. The dev.2 APK labels
the menu **More**. Choose **Every day**,
**Every 3 days** or **Weekly**, set a backup password and choose a writable
folder. Google Drive or OneDrive can be chosen if the provider exposes a
writable folder in Android’s picker. Android decides when to run each job
within the schedule. Each run creates a dated encrypted `.rybackup` file.
The schedule shows the last successful save and reports if the latest run fails.
Keep the password for restore. To stop future backups, open **Scheduled
backups** again and choose **Turn off scheduled backups**.

### Verify backups on a physical Android device

Use a test installation with fictional records. For the restore step, use a
second device, Android user profile, or an otherwise empty personal workspace.

1. In personal mode, add a shopping item and complete an occasion task.
2. Open **More → Backup and restore → On this device**. Pick a local folder
   and save a password-protected backup. In the empty workspace, open **Get
   started → Restore data → Restore from a backup**. Check that a wrong
   password is rejected, then use the correct password and verify both records.
3. On the source installation, schedule **Every day** in a writable local
   subfolder. Leave the app closed normally and check for a dated file after
   Android has had time to run the job. Reopen the backup screen and compare
   **Last saved** with the file. Repeat with a OneDrive or Google Drive folder
   if the provider exposes it in Android's folder picker.
4. Restore a scheduled file into an empty workspace and compare its records
   with those on the source installation. Turn off the schedule when done.

For the cloud check, confirm the dated file also appears in the provider’s own
app or on a second device. Record the provider and the time it appeared. To
verify a recurring run, leave the schedule enabled until a second dated file
appears under the selected cadence.

### Verify reminders on a physical Android device

1. In the dev.2 APK, add a one-off test occasion for tomorrow and set **Remind
   me** to **On the day**.
2. Turn on **Phone reminders** in app settings, grant Android notification
   permission, and leave the app in the background.
3. After 9 a.m. local time on the test date, check that Android posted the
   reminder for the test occasion. Record the device model, Android version,
   and actual delivery time. Android can defer delivery, so record any delay.

### dev.3 phone test checklist

1. On an existing install, export a personal backup to a folder outside the
   app and keep the password before changing builds. If Android refuses the
   update because the APK signatures differ, uninstall the old build only
   after confirming the backup file is there. Install dev.3 and use
   **Get started → Restore data → Restore from a backup**.
2. In personal mode, add a person with an upcoming birthday and add Easter
   from **+ → Occasion**. Check that Home shows the cake and Easter artwork
   and that tapping either card opens its plan. Complete a task and confirm
   that Home updates.
3. Try each centre **+** action. Verify the bottom bar stays available on
   People and Life Admin under **Settings**, on Shopping, and inside an
   occasion plan. Add and collect a shopping item, then re-add it from
   **Collected** and check its aisle and quantity.
4. Try the [physical backup test](#verify-backups-on-a-physical-android-device)
   and [phone reminder test](#verify-reminders-on-a-physical-android-device).
   For cloud backup, record whether OneDrive or Google Drive appears in the
   folder picker and whether a dated backup reaches that provider.

For any issue, report the phone model, Android version, the steps taken, and
what happened. A screenshot helps with visual layout issues.

## Run the browser preview

On Windows, double-click `Open Remember You Preview.cmd` to serve and open
an existing build. To rebuild it and start the server manually, run:

```sh
flutter pub get
flutter build web --no-web-resources-cdn
python tool/serve_preview.py
```

Open http://127.0.0.1:8767. Shopping items are stored in the browser for that
address. The preview server also supplies an offline cache on localhost. Open
the preview once with the server running so the browser can save the app files.
The same browser can then reopen the preview when the server is offline.
The SQLite module and Drift worker in `web/` come from the
[Drift 2.35.4 release](https://github.com/simolus3/drift/releases/tag/drift-2.35.4).
Update both together when changing the Drift version.

### Try the preview on a phone

On Windows, double-click `Open Remember You on Wi-Fi.cmd` and open the address
it prints on a phone connected to the same network. Its browser stores a
separate personal workspace. Keep the launcher open while testing.
Offline reload and encrypted backups require localhost or HTTPS.

## Run the Android prototype

With Flutter (Dart 3.10 or later) and the Android toolchain installed, launch
on an emulator or connected device from this project folder.

```sh
flutter pub get
flutter analyze
flutter run
```
