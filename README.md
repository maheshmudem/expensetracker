# ExpenseTracker

An offline-first personal expense tracker for Android and iOS, written in Flutter.
All data lives in one encrypted SQLite database on the device. The app has no backend, no cloud sync and makes no network requests.

The user interface was generated from a template with mock data. It now sits on a real data layer (database, repositories, providers). Some screens are still being connected to that layer; see [Current limitations](#current-limitations).

## Features

- Record expenses, income and transfers between accounts, with category, merchant, note, date and time.
- Transaction history with text search, filters (type, category, account, date range), "load more" paging, swipe to delete and undo.
- Accounts of three types (cash, savings, investment). Balances are always calculated from the transactions, never stored.
- Expense and income categories with an icon and a colour. Categories can be archived, never deleted.
- Monthly budget limit per expense category. Changing a limit never rewrites past months.
- Reports: 14-day balance trend, weekly spending against the previous month, six months of income and expenses, net worth by account type.
- One local account per device, protected by a password (Argon2id) with a lockout after repeated failures.
- Optional biometric lock (fingerprint or face) with the password as fallback, and auto-lock after time in the background.
- Database encrypted at rest with a random key kept in the Android Keystore or iOS Keychain.
- Encrypted backup files (`.etbak`) protected by a passphrase, restorable on another device.
- Plain CSV export of all transactions, hardened against spreadsheet formula injection.
- Eight display currencies (USD, EUR, GBP, INR, AUD, CAD, AED, JPY). One currency per database.

## Tech stack

| Area | Choice | Notes |
|---|---|---|
| Framework | Flutter 3.44.6, Dart 3.12 | Version pinned in CI |
| Database | Drift 2.35 over `package:sqlite3` 3.5 | Schema in `lib/core/database/schema.drift` |
| Encryption at rest | SQLite3MultipleCiphers | Selected by the `hooks: user_defines: sqlite3: source: sqlite3mc` block in `pubspec.yaml` |
| State and dependency injection | `flutter_riverpod` 3 | Hand-written providers, no Riverpod code generation |
| Navigation | `go_router` 14 | Redirects driven by one `AppGate` value |
| Charts | `fl_chart` | |
| Key storage | `flutter_secure_storage` | Android Keystore, iOS Keychain |
| Password hashing | `hashlib` (Argon2id) | Also derives backup keys |
| Biometrics | `local_auth` | Gates the UI only |
| Files | `share_plus`, `file_picker` | Share sheet and file picker for backups and exports |
| Fonts | IBM Plex Sans, bundled in `assets/fonts` | No font download at run time |

The exact versions are in `pubspec.lock`.

## Prerequisites

- Flutter **3.44.6** (stable channel). This is the version CI uses; `pubspec.yaml` requires Flutter `>=3.44.0` and Dart `^3.12.0`.
- Android SDK for Android builds (min SDK 24). Xcode for iOS builds.
- Optional: [gitleaks](https://github.com/gitleaks/gitleaks) on your `PATH`, used by the pre-commit hook when present.

## Quick start

```sh
flutter pub get
dart run build_runner build
flutter run
```

`build_runner` generates `lib/core/database/app_database.g.dart` from `schema.drift`. Run it again after every change to the schema.

Enable the git hooks once per clone:

```sh
git config core.hooksPath .githooks
```

## Everyday commands

| Task | Command |
|---|---|
| Format | `dart format .` |
| Static analysis | `flutter analyze --fatal-infos` |
| All tests | `flutter test` |
| One test file | `flutter test test/features/transaction_repository_test.dart` |
| Tests with coverage | `flutter test --coverage` |
| Coverage thresholds | `dart run tool/check_coverage.dart` |
| Forbidden code patterns | `sh tool/forbidden_patterns.sh` |
| Regenerate Drift code | `dart run build_runner build` |
| Check permissions of a built release APK | `sh tool/check_apk_permissions.sh` |

On Windows the `sh` commands run in Git Bash.

## Project layout

```text
lib/
  main.dart            entry point: error widget, orientation, ProviderScope
  app.dart             root widget: theme, router, auto-lock, privacy cover
  core/                database, money, time, error, security, logging, icons, platform, providers.dart
  features/<name>/     accounts, auth, backup, budgets, categories, reports, settings, transactions
    domain/            plain Dart types, rules and repository interfaces
    data/              Drift implementations of the repositories
    application/       Riverpod providers and controllers
  presentation/        one folder per screen (UI only)
  widget/              widgets shared by several screens
  routes/              app_routes.dart (router), app_gate.dart (redirect rules)
  theme/               AppTheme, AppFonts
test/                  unit, repository, widget and architecture tests
tool/                  coverage, forbidden-pattern and APK permission checks
drift_schemas/         frozen schema snapshot per schema version
docs/                  the documentation listed below
```

## Documentation

| Topic | Document |
|---|---|
| Layers, providers, startup, error handling | [docs/architecture/overview.md](docs/architecture/overview.md) |
| Annotated folder tree, where new code goes | [docs/architecture/folder-structure.md](docs/architecture/folder-structure.md) |
| Tables, columns, indexes, triggers, seed data | [docs/database/schema.md](docs/database/schema.md) |
| Entity relationship diagram | [docs/database/erd.md](docs/database/erd.md) |
| Named queries and repository queries | [docs/database/queries.md](docs/database/queries.md) |
| How to change the schema | [docs/database/migrations.md](docs/database/migrations.md) |
| Startup, sign-in, lock and sign-out flows | [docs/flows/startup-and-auth.md](docs/flows/startup-and-auth.md) |
| Transaction and budget flows | [docs/flows/transactions-and-budgets.md](docs/flows/transactions-and-budgets.md) |
| Backup, restore, export, erase, recovery | [docs/flows/backup-and-recovery.md](docs/flows/backup-and-recovery.md) |
| Coding standards | [docs/coding-standards.md](docs/coding-standards.md) |
| Testing | [docs/testing.md](docs/testing.md) |
| Continuous integration and hooks | [docs/ci.md](docs/ci.md) |
| Threat model | [docs/security/threat-model.md](docs/security/threat-model.md) |
| Security implementation reference | [docs/security/security.md](docs/security/security.md) |
| Architecture decision records | [docs/adr/README.md](docs/adr/README.md) |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md) |
| Changelog | [CHANGELOG.md](CHANGELOG.md) |
| Reporting a vulnerability | [SECURITY.md](SECURITY.md) |

## Current limitations

- **Not run on a real device yet.** The code has only been exercised by unit and widget tests on the development machine. Keystore access, biometrics, the share sheet and the file picker are untested on hardware.
- **iOS build is unverified.**
- **CI has not been executed yet.** `.github/workflows/ci.yml` exists but has never run. There are no device-level integration tests yet.
- **The application id is still `com.example.expensetracker`** (Android and iOS). It must change before any release.
- **Notifications:** the preference is stored, but the app sends no notifications.
- **No cloud sync, no backend, no multi-device use.** Data moves between devices only through a backup file.
- **Light theme only.** A dark theme is defined in `AppTheme` but the app is locked to light.
- **One currency per database.** No currency conversion. Switching between currencies with a different number of decimals is blocked once transactions exist.
- **English only.** Amounts are formatted with the `en_US` number format.
- **Lockout uses the device clock.** Someone who can change the clock can shorten a lockout.
- **No password reset.** A forgotten password or backup passphrase cannot be recovered.
- **The auto-lock delay is fixed at 60 seconds.** The value is stored in the database but there is no way to change it yet.
