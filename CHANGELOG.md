# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). No version has been released yet.

## [Unreleased]

The app is fully wired to its encrypted, offline data layer and upgraded to schema version 2 with new personal-finance features, security enhancements, Quick Ball access, dark mode and motion polish.

### Added (2.0 upgrade)

- **Database schema v2** (`lib/core/database/schema.drift`, `drift_schemas/drift_schema_v2.json`): 7 new tables (`recurring_rules`, `goals`, `goal_contributions`, `tags`, `transaction_tags`, `attachments`, `templates`), new columns on `app_settings`, `user_account` (`pin_hash`) and `transactions` (`recurring_id` with unique idempotency index `tx_recurring_once`), 6 new named queries and a verified v1 → v2 migration preserving all data.
- **Quick Ball**: floating draggable quick-add orb (`lib/widget/quick_ball/`) that springs to the nearest edge and saves its position; tap opens a custom-keypad Quick Add sheet with top-8 categories and animated save morph; long-press fans out a 5-action radial pie menu (Expense, Income, Transfer, Favourites, Receipt).
- **Recurring transactions & subscriptions** (`lib/features/recurring/`, `/recurring`): daily/weekly/monthly/yearly rules with anchor-day clamping, automatic idempotent materialization on startup and day rollover, monthly subscription totals, pause/resume and optional bill reminders.
- **Savings goals** (`lib/features/goals/`, `/goals`, `/goals/:id`): animated progress rings, deposit/withdrawal history, per-month target guidance and a zero-dependency confetti burst on reaching 100 %.
- **Tags & encrypted receipt photos** (`lib/features/tags/`, `lib/features/attachments/`, `/tags`): coloured tags filterable in history and exported in CSV; camera/gallery receipts compressed to <= 2 MiB and stored as BLOBs inside the encrypted database (travelling with backups).
- **Favourite templates** (`lib/features/templates/`, `/templates`): drag-to-reorder favourites with fixed or ask-each-time amounts, one-tap logging and Save as favourite on Add.
- **Calendar heat map & Smart insights** (`lib/features/insights/`, `CalendarViewWidget`, `InsightCarousel`): List/Calendar toggle on Transactions with spend-intensity heat map and income dots; Home bento tiles, swipeable insights carousel, upcoming bills strip and status banners.
- **Local reminders & budget alerts** (`lib/features/reminders/`, `NotificationGateway`, `/settings/notifications`): offline scheduled bill and backup reminders (inexact, private on lock screen, never containing amounts) and level-up budget threshold alerts (80 % / 100 %).
- **Security upgrades**: optional 4–6 digit Argon2id PIN sharing lockout counters with passwords; `PinPad` with animated dots and error shake; app lock decoupled from biometrics with configurable auto-lock delay (immediately to 15 min); privacy mode (`hideAmounts`) masking every displayed amount; backup reminders; best-effort native root/jailbreak check (`MainActivity.kt`, `AppDelegate.swift`) with a dismissible warning banner; Security settings screen (`/settings/security`).
- **Dark mode, design tokens & polish**: `AppColors` (`ThemeExtension`) + `AppMotion` (reduced-motion aware) + `Haptics` gateway, System/Light/Dark appearance settings (`/settings/appearance`), floating frosted-glass bottom navigation bar, animated money counters, staggered list entrances, chart animations and swipe-right-to-edit on transactions.
- **ADRs 0011–0015** covering recurring materialization, app lock & PIN, local notifications, encrypted attachments and design tokens.

### Added (initial offline encrypted layer)

- Encrypted local database: Drift over `package:sqlite3` with SQLite3MultipleCiphers. Schema version 1 with 8 tables, 6 indexes, 2 triggers, the `account_movements` view and named aggregate queries (`lib/core/database/schema.drift`).
- Seed data for new databases: three accounts and thirteen categories.
- Database key handling: random 32-byte key in the Android Keystore / iOS Keychain, verified on every connection; the app refuses to run without the cipher (`DatabaseOpener`, `applyKey`, `DbKeyStore`).
- Feature layers under `lib/features` for accounts, auth, backup, budgets, categories, reports, settings and transactions, each with `domain`, `data` and `application`.
- Local account with Argon2id password hashing, a remembered session and a lockout after repeated wrong passwords.
- Optional biometric lock with password fallback, auto-lock after 60 seconds in the background, and a lock screen.
- Startup gate (`AppGate`) that drives all router redirects: splash, startup error, onboarding, login, lock, main app.
- Startup-error screen with "try again", "restore from backup" and "erase data".
- Transactions: expenses, income and transfers; soft delete with undo; automatic purge 30 days after deletion.
- Transaction history screen with search, filters and "load more" paging; edit route `/transactions/edit/:id`.
- Effective-dated monthly budgets and a shared budget status for Home, Budget, Reports and Profile.
- Report queries: 14-day balance trend, weekly spending against the previous month, six-month cashflow, assets by account type, profile statistics.
- Encrypted backups (`.etbak`) protected by a passphrase, restore with verification and rollback, plaintext CSV export with a formula-injection guard, and "erase everything" (`BackupService`, `BackupController`).
- Money helpers working on integer minor units: `Currency` (8 currencies), `MoneyFormatter`, `MoneyParser`.
- Date helpers: `LocalDate`, `YearMonth`; `todayProvider` refreshed when the app resumes.
- `Failure` hierarchy, `Result` type and `guard` for error handling.
- `AppLogger`, a logger that is a no-op in release builds.
- `CategoryIcons`, a registry from stored icon keys to icons.
- `FileGateway` abstraction over the share sheet and the file picker.
- Bundled IBM Plex Sans font (five weights) with its licence, and `AppFonts`.
- Shared `TransactionTile` widget.
- Screens for account management, category management, and backup, restore and CSV export.
- Privacy cover while the app is in the background.
- Tests: money, dates, schema constraints, database opener, encryption, migrations, all repositories, backup service, auth flows, architecture/import rules, and widget tests for wired screens; shared helpers in `test/helpers`.
- Schema snapshot `drift_schemas/drift_schema_v1.json` and generated migration test helpers.
- Tooling: `tool/check_coverage.dart`, `tool/forbidden_patterns.sh`, `tool/check_apk_permissions.sh`, git hooks in `.githooks`.
- CI workflow, Dependabot configuration and pull request template under `.github` (the workflow has not been run yet).
- Documentation set under `docs/`, `CONTRIBUTING.md`, `SECURITY.md` and this changelog.

### Changed

- State management moved to Riverpod (`flutter_riverpod` 3, hand-written providers). `main.dart` now only sets up the error widget, orientation and `ProviderScope`; the root widget lives in `lib/app.dart`.
- The router is created by `routerProvider` and redirects according to `appGateProvider`; screens no longer navigate after login or logout.
- Screens under `lib/presentation` are being converted from hard-coded mock data to providers and domain types (in progress).
- Typography uses the bundled font through `AppFonts` instead of `google_fonts`.
- Minimum SDKs raised: Dart `^3.12.0`, Flutter `>=3.44.0`; Android `minSdk` is at least 24.
- `intl` upgraded from 0.19 to 0.20.
- App display name is "ExpenseTracker" on Android and iOS.
- `MainActivity` extends `FlutterFragmentActivity` (required by `local_auth`).
- The README was rewritten.

### Removed

- `env.json` with entries for third-party service keys. It is now git-ignored. **The file is still present in the history of the initial commit**; any real credential in it must be rotated.
- Dependencies: `google_fonts`, `shared_preferences`, `dio`, `cached_network_image`, `connectivity_plus`, `fluttertoast`, `web`.
- `lib/core/app_export.dart` (barrel export), `lib/widget/custom_icon_widget.dart`, `lib/widget/custom_image_widget.dart`.
- `lib/presentation/home_screen/widgets/transection_item_widget.dart`, replaced by `lib/widget/transaction_tile.dart`.
- The template counter test `test/widget_test.dart`.
- Mock data and screen-local model classes from the converted screens.

### Fixed

- Bottom navigation highlight could get out of sync with the visible tab: the bar kept its own selected index. It now mirrors the router's current branch (`lib/widget/app_navigation.dart`).
- The "Back" button of the error screen called `context.goNamed` with a path although no route has a name, which throws. It now uses `context.go` (`lib/widget/custom_error_widget.dart`).
- The system font size was ignored (text scale forced to 1.0). It is now honoured between 1.0 and 1.3 (`lib/app.dart`).

### Security

- All data is encrypted at rest; the key never leaves the platform keystore.
- No `INTERNET` permission in the Android release manifest; network client code is blocked by `tool/forbidden_patterns.sh` and the built APK is checked by `tool/check_apk_permissions.sh`.
- Android: Auto Backup and device transfer disabled (`allowBackup="false"`, `backup_rules.xml`, `data_extraction_rules.xml`), `FLAG_SECURE` on the activity.
- Android release builds fail without a release signing configuration unless debug signing is explicitly allowed.
- iOS: Keychain item restricted to this device; `NSFaceIDUsageDescription` added.
- Secret scanning (gitleaks) and dependency audit (OSV-Scanner) defined in CI; `.gitignore` extended for secrets, signing material, database files and backups.
- Architecture test prevents UI code from reaching the database, secure storage or hashing directly.
- Threat model and security reference added under `docs/security/`.
