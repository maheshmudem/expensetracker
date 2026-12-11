# Architecture overview

ExpenseTracker is a single Flutter app with a local, encrypted SQLite database. There is no server. The code is split into layers so that the user interface never touches the database directly and the business rules can be tested without Flutter widgets.

Related: [folder-structure.md](folder-structure.md), [../database/schema.md](../database/schema.md), [../flows/startup-and-auth.md](../flows/startup-and-auth.md).

## Layers and the dependency rule

```mermaid
flowchart LR
    P["presentation, widget, routes"] --> A["features/*/application"]
    A --> D["features/*/domain"]
    DATA["features/*/data"] --> D
    A --> DATA
    DATA --> CORE["core (database, security, money, time, error)"]
    D --> CORE2["core (error, money, time)"]
    P --> D
```

In words: **presentation → application → domain ← data**.

- The UI reads providers from `application` and uses the types from `domain`.
- `data` implements the repository interfaces declared in `domain`.
- `application` is the only place that connects an interface to its implementation.
- Nothing below the UI imports the UI.

The rule is enforced by `test/architecture/import_rules_test.dart`, which scans every import in `lib/`:

| Check | Meaning |
|---|---|
| UI never talks to the database directly | `lib/presentation` and `lib/widget` may not import `package:drift`, `package:sqlite3`, `core/database/` or any `features/*/data/` |
| UI never touches secure storage or hashing directly | no `flutter_secure_storage`, `hashlib`, `local_auth` or `core/security/` in UI code |
| UI uses platform plugins only through gateways | no `flutter_local_notifications`, `image_picker`, `timezone` or `flutter_timezone` in UI code |
| Domain is pure | `features/*/domain` may not import `package:flutter/`, Riverpod, Drift, `data`, `application`, `presentation` or `core/database/` |
| Data and core never depend on UI | no imports of `presentation/`, `widget/` or `routes/` from `core` or `features` |
| Package imports only | no relative imports inside `lib/core` and `lib/features`, so the scan cannot be bypassed |
| Money is never a double | no `double` field or variable named like an amount in `domain` or `data` |

## What belongs where

| Layer | Contains | Example file |
|---|---|---|
| `lib/core` | Building blocks shared by all features: the database, encryption key handling, money and date helpers, the `Failure` and `Result` types, logging | `lib/core/database/database_opener.dart` |
| `features/*/domain` | Plain Dart: entities, value rules, repository interfaces. No Flutter widgets, no SQL | `lib/features/budgets/domain/budget.dart` |
| `features/*/data` | Repository implementations on Drift. The only code that uses `AppDatabase` | `lib/features/transactions/data/drift_transaction_repository.dart` |
| `features/*/application` | Riverpod providers and controllers that expose repositories and live data to the UI | `lib/features/auth/application/auth_providers.dart` |
| `lib/presentation` | Screens. Read providers, render `AsyncValue`, call repository methods, show failures | `lib/presentation/lock_screen/lock_screen.dart` |
| `lib/widget` | Widgets used by more than one screen | `lib/widget/transaction_tile.dart` |
| `lib/routes` | Route table and the redirect rules | `lib/routes/app_gate.dart` |
| `lib/theme` | Light & dark themes, semantic tokens (`AppColors`), motion (`AppMotion`), font helper (`AppFonts`) | `lib/theme/app_colors.dart` |

The `backup` feature has no repository. Its `data` layer is `BackupService`, which works on database files, and its `application` layer is `BackupController`.

## Provider graph

All dependencies are wired with hand-written Riverpod providers. Tests replace the leaves (`secureStoreProvider`, `passwordHasherProvider`, `biometricAuthProvider`, `fileGatewayProvider`, `notificationGatewayProvider`, `imageGatewayProvider`, `deviceIntegrityProvider`, `hapticsProvider`, `databaseProvider`).

```mermaid
flowchart TD
    SS["secureStoreProvider"] --> DO["databaseOpenerProvider"]
    DO --> DBF["databaseProvider (FutureProvider)"]
    DBF --> DB["appDatabaseProvider"]
    PH["passwordHasherProvider"] --> AR["authRepositoryProvider"]
    DB --> AR
    DB --> TR["transactionRepositoryProvider"]
    DB --> ACR["accountRepositoryProvider"]
    DB --> CR["categoryRepositoryProvider"]
    DB --> BR["budgetRepositoryProvider"]
    DB --> RR["reportsRepositoryProvider"]
    DB --> SR["settingsRepositoryProvider"]

    DBF --> ST["appStartupProvider"]
    TR --> ST
    ST --> AC["authControllerProvider"]
    AR --> AC
    SR --> SP["settingsProvider"]
    SP --> MF["moneyFormatterProvider"]
    SPL["splashFinishedProvider"] --> GATE["appGateProvider"]
    ST --> GATE
    SP --> GATE
    AC --> GATE
    GATE --> ROUTER["routerProvider"]

    TODAY["todayProvider"] --> CM["currentMonthProvider"]
    TR --> S1["recentTransactionsProvider, transactionListProvider, transactionByIdProvider"]
    ACR --> S2["accountsProvider, allAccountsProvider"]
    CR --> S3["categoriesProvider, allCategoriesProvider"]
    BR --> S4["budgetStatusProvider"]
    RR --> S5["balanceTrendProvider, weeklySpendProvider, cashflowProvider, assetsProvider, profileStatsProvider"]
    TODAY --> S5
    AR --> S6["userProvider"]

    DO --> BS["backupServiceProvider"]
    PH --> BS
    BS --> BC["backupControllerProvider"]
```

| Provider | File | Kind | Purpose |
|---|---|---|---|
| `secureStoreProvider` | `lib/core/providers.dart` | `Provider` | Platform keystore |
| `passwordHasherProvider` | `lib/core/providers.dart` | `Provider` | Argon2id parameters |
| `biometricAuthProvider` | `lib/core/providers.dart` | `Provider` | Biometric prompt |
| `databaseOpenerProvider` | `lib/core/providers.dart` | `Provider` | Opens, locates and erases the database file |
| `databaseProvider` | `lib/core/providers.dart` | `FutureProvider` | The opened database; an error is a `StorageFailure`. Invalidate it to reopen after restore or erase |
| `appDatabaseProvider` | `lib/core/providers.dart` | `Provider` | Synchronous access for repositories once startup has finished |
| `todayProvider`, `currentMonthProvider` | `lib/core/providers.dart` | `NotifierProvider`, `Provider` | Today's date and month, refreshed when the app resumes |
| `fileGatewayProvider` | `lib/core/platform/file_gateway.dart` | `Provider` | Share sheet and file picker |
| `appStartupProvider` | `lib/features/auth/application/auth_providers.dart` | `FutureProvider` | Database open plus purge of old soft-deleted transactions |
| `authControllerProvider` | same | `AsyncNotifierProvider` | The `AuthStatus` state machine |
| `appGateProvider` | `lib/routes/app_gate.dart` | `Provider` | The single value the router redirects on |
| `routerProvider` | `lib/routes/app_routes.dart` | `Provider` | The `GoRouter` |

The feature providers are listed with the queries they run in [../database/queries.md](../database/queries.md).

## Startup sequence

```mermaid
sequenceDiagram
    participant M as main.dart
    participant App as App widget
    participant R as routerProvider
    participant G as appGateProvider
    participant S as appStartupProvider
    participant O as DatabaseOpener
    participant K as Keystore
    participant AC as AuthController

    M->>M: set ErrorWidget.builder, lock portrait
    M->>App: runApp inside ProviderScope with retry disabled
    App->>R: watch router
    R->>G: read gate for the first redirect
    G-->>R: loading, stay on splash
    G->>S: watch
    S->>O: open
    O->>K: read db_key_v1
    K-->>O: key or nothing
    O->>O: create key if needed, apply and verify key, create or migrate schema
    O-->>S: AppDatabase
    S->>S: purge transactions soft-deleted over 30 days ago
    G->>AC: watch
    AC->>AC: read auth_session and settings
    AC-->>G: noAccount, signedOut, locked or unlocked
    G-->>R: new gate value, router refreshes
    R->>R: redirectFor decides the route
```

The splash screen sets `splashFinishedProvider` when its animation ends. The gate stays `loading` until both the animation and the startup work are done. Details and the failure branches are in [../flows/startup-and-auth.md](../flows/startup-and-auth.md).

`ProviderScope` is created with `retry: (retryCount, error) => null`. Riverpod's automatic retry is switched off so that a database that cannot be opened fails once and shows the recovery screen instead of being retried in the background.

## Error handling

Expected errors are values, not exceptions.

`lib/core/error/failure.dart` defines a sealed class `Failure` with a `message` that is safe to show and to log (it never contains user data):

| Failure | When | Extra field |
|---|---|---|
| `ValidationFailure` | User input rejected | `field` |
| `ConflictFailure` | Duplicate name, item still in use | |
| `NotFoundFailure` | The record no longer exists | |
| `AuthFailure` | Sign-in, registration or unlock refused | `reason` (`invalidCredentials`, `lockedOut`, `accountExists`, `noAccount`, `biometricUnavailable`), `lockedUntil` |
| `StorageFailure` | The encrypted database cannot be opened | `reason` (`keyMissing`, `openFailed`, `cipherUnavailable`, `newerSchema`) |
| `BackupFailure` | Backup, restore or export failed | `reason` (`wrongPassphrase`, `newerSchema`, `corruptFile`, `io`) |
| `UnexpectedFailure` | Anything else. The original error text is dropped on purpose | |

`lib/core/error/result.dart` defines `Result<T>` with two cases, `Ok<T>(value)` and `Err<T>(failure)`, and the helpers `isOk`, `valueOrNull` and `failureOrNull`.

Every write method of a repository returns `Future<Result<T>>` and wraps its body in `guard(...)`:

- a thrown `Failure` becomes `Err(failure)`;
- a `SqliteException` (also when Drift wraps it from its background isolate) is mapped by its message: the `category_kind_mismatch` trigger and `CHECK` errors become `ValidationFailure`, `UNIQUE` and `FOREIGN KEY` errors become `ConflictFailure`;
- anything else is logged by type only and becomes `UnexpectedFailure`.

Screens check `result.failureOrNull` and show `failure.message`. They never catch exceptions from repositories.

Two cases are not `Result`s: read streams (errors surface as `AsyncValue.error`) and `databaseProvider`, whose error is the `StorageFailure` shown by the startup-error screen.

## Reactive updates

Screens never refresh data by hand.

1. Repositories return Drift `watch()` streams. Drift re-runs a watched query whenever a table it reads is written.
2. The `application` layer exposes each stream as a `StreamProvider`.
3. A screen calls `ref.watch(provider)` and renders the `AsyncValue` with `.when(...)`.

When a transaction is saved, every query that reads the `transactions` table emits again: the recent list on Home, the balance trend, the budget status, the reports. No screen calls another screen and nothing is invalidated manually. The flow is drawn in [../flows/transactions-and-budgets.md](../flows/transactions-and-budgets.md).

The exceptions are deliberate:

- `transactionByIdProvider` is a one-shot `FutureProvider` for the edit form.
- `databaseProvider` is invalidated after a restore or an erase, which reopens the database and rebuilds every provider that depends on it.
- `todayProvider` is refreshed by `lib/app.dart` when the app returns to the foreground, so "today" and "this month" roll over without a restart.
