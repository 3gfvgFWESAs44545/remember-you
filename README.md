# Remember You

Remember You is a planned Android-first, offline-first household organiser built with Flutter. It stores data on the device in SQLite using Drift so everyday tasks work without an internet connection.

## Planned features

- **Occasions and gifts** — Track recurring occasions, set reminders, and keep gift surprises private to the person planning them.
- **Shopping list** — Household members can add and tick off undated items, sort the shared list by shop aisle, and quickly re-add purchases from a reusable item catalogue.
- **Life Admin** — Track recurring renewals such as car and home insurance, including the provider, amount paid, and notes. Completing an annual renewal schedules the following year’s reminder.

## Modes

- **Personal mode** — Use the app locally with no login.
- **Household mode** — Sync shared records via GitHub using a separate private household data repository. This repository holds the app source code.

## Planned source layout

| Path | Purpose |
| --- | --- |
| `lib/features/` | Occasions, gifts, shopping, and Life Admin |
| `lib/data/` | Drift database, migrations, and data access |
| `lib/sync/` | GitHub household sync |
| `android/` | Android platform project |
| `test/` | Unit and widget tests |
| `integration_test/` | End-to-end app tests |
