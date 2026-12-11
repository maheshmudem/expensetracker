# ExpenseTracker

Offline-first personal expense tracker for Android and iOS. Flutter 3.44.6 (Dart 3.12), Riverpod 3, Drift on an encrypted SQLite database (SQLite3MultipleCiphers). No backend and no network access.

If a standalone Dart SDK comes first on `PATH`, call the Dart bundled with Flutter (`<flutter>/bin/dart`) for `dart run` and `dart format`; the standalone one cannot resolve the Flutter SDK.

Full documentation is in `docs/`. Start with `docs/architecture/overview.md`.

## Commands

Run from the repository root.

| Task | Command |
|---|---|
| Install dependencies | `flutter pub get` |
| Regenerate Drift code (after editing `schema.drift` or `app_database.dart`) | `dart run build_runner build` |
| Format | `dart format lib test tool` |
| Analyze | `flutter analyze --fatal-infos` |
| All tests | `flutter test` |
| One test file | `flutter test test/features/transaction_repository_test.dart` |
| Coverage gate | `flutter test --coverage` then `dart run tool/check_coverage.dart` |
| Security pattern check | `sh tool/forbidden_patterns.sh` |
| Enable git hooks (once per clone) | `git config core.hooksPath .githooks` |
| Debug APK | `flutter build apk --debug` |

A change is done when format, analyze, forbidden patterns and all tests pass, new logic has tests, and docs are updated if behaviour changed.

## Architecture

```
lib/
  main.dart, app.dart        bootstrap, theme, lifecycle (auto-lock, privacy cover)
  routes/                    app_routes.dart (GoRouter), app_gate.dart (redirect logic)
  core/                      database, money, time, error, security, logging, icons, platform, providers.dart
  features/<name>/
    domain/                  entities, rules, repository interfaces (pure Dart)
    data/                    Drift implementations of the repositories
    application/             Riverpod providers and controllers
  presentation/<x>_screen/   screens and their widgets
  widget/                    widgets shared by several screens
  theme/                     AppTheme, AppFonts
```

Dependency rule: `presentation → application → domain ← data`. `test/architecture/import_rules_test.dart` fails the build when it is broken.

Data flows one way. Screens `ref.watch` a `StreamProvider`; the provider wraps a Drift `watch()` query; a write through a repository makes every affected stream emit again. Screens never refresh data manually.

Navigation is state driven. `appGateProvider` (`lib/routes/app_gate.dart`) decides between splash, startup error, onboarding, login, lock and the app. Screens never navigate after login, logout or unlock.

## Rules that must not be broken

1. **Money is `int` minor units** (cents). Never `double`, in the database or in Dart. Parse with `MoneyParser`, display with `ref.watch(moneyFormatterProvider)`. Doubles are allowed only when handing values to `fl_chart` (`money.toMajor`).
2. **Period maths uses `local_date`** (`YYYY-MM-DD` text) with half-open ranges, via `LocalDate` and `YearMonth`. Never bucket by UTC timestamps.
3. **Use `clock.now()`** from `package:clock`, never `DateTime.now()`. Tests freeze the clock.
4. **UI never imports** `package:drift`, `lib/core/database`, `lib/core/security` or `lib/features/*/data`.
5. **Writes return `Result<T>`** through `guard()`. Never throw to the UI, never ignore a failure: show `failure.message`.
6. **Never log user data**: no amounts, merchants, notes, emails, keys, passwords or SQL arguments. Use `AppLogger`, never `print`. `Failure` messages must stay free of user data.
7. **The database must be encrypted.** Do not remove the `hooks:` block in `pubspec.yaml` or the cipher check in `applyKey` (`lib/core/database/database_opener.dart`). The key comes only from `DbKeyStore`.
8. **The app is offline.** No network packages, no `Image.network`, no `INTERNET` permission in the release manifest. Reminders are local notifications only, and their texts never contain amounts.
9. **Never hand-edit generated files** (`*.g.dart`, `test/generated_migrations/`, `drift_schemas/`).
10. **Never delete data automatically.** When the database cannot be opened, the user chooses between restore and erase.
11. **Category icon keys and seed ids are permanent** (`CategoryIcons`, `SeedIds`). Add new ones; never rename or remove.
12. **Use the design tokens.** Colours come from `context.colors` (`lib/theme/app_colors.dart`, light and dark), durations and curves from `AppMotion.of(context)` (zero under reduced motion), text from `AppFonts.ibmPlexSans`, haptics from `hapticsProvider`. Do not hard-code colours or durations; keep the green brand.
13. **Platform plugins go through `core/platform` gateways** (`NotificationGateway`, `ImageGateway`, `Haptics`, `FileGateway`) and `DeviceIntegrity`; UI never imports the plugins directly. Each gateway has a fake in `test/helpers/pump_app.dart`.

## Changing the database schema

Follow `docs/database/migrations.md` exactly. In short: edit `lib/core/database/schema.drift`, bump `schemaVersion` and add an `onUpgrade` step in `app_database.dart`, bump `_schemaVersion` in `lib/features/backup/data/backup_service.dart`, run `build_runner`, dump a new snapshot into `drift_schemas/`, regenerate `test/generated_migrations/`, add a migration test, update `docs/database/`.

`test/core/database/migration_test.dart` fails if the schema changes without these steps.

## Testing notes

- Repository tests use a real in-memory database: `newTestDatabase()` in `test/helpers/test_database.dart`. Do not mock Drift.
- Widget tests boot the whole app with `pumpApp(tester, db)` from `test/helpers/pump_app.dart` and end with `disposeApp(tester, db)`.
- Do not use `pumpAndSettle`; use `settle(tester)` or `act(tester, …)`. Some screens animate forever.
- "Now" in tests is `testNow`: 26 July 2026, 14:30.
- Platform services have fakes: `InMemorySecureStore`, `FakeBiometricAuth`, `FakeFileGateway`.

## Not verified by automated tests

Behaviour on real Android and iOS devices, biometric hardware, the system share sheet and file picker, and the iOS build. Check these by hand before a release (`docs/security/security.md` has the release checklist).
