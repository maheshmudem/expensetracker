# Coding standards

The rules the code follows today. Each rule has a reason and, where one exists, the tool or test that enforces it. Rules marked "convention" are not checked automatically; reviewers check them.

Analyzer configuration: `analysis_options.yaml` includes `package:flutter_lints/flutter.yaml` with no additions. CI and the pre-commit hook run `flutter analyze --fatal-infos`, so infos fail the build too.

## Money

| Rule | Reason | Enforced by |
|---|---|---|
| Money is an `int` in minor units (cents). Names end in `Minor` / `_minor` | Doubles cannot represent decimal amounts exactly | `import_rules_test.dart` ("money is never a double"), schema types |
| Never parse money with `double.parse` in `lib/features` or `lib/core/money`; use `MoneyParser.tryParse(text, decimalDigits: ...)` | Parsing through a double loses cents | `tool/forbidden_patterns.sh` |
| Format every amount with the `MoneyFormatter` from `moneyFormatterProvider` (`format`, `formatWhole`, `formatSigned`, `formatPlain`). Never write a currency symbol by hand | One place decides symbol, grouping and decimals for the selected currency | convention, PR checklist |
| A `double` amount is allowed only at the chart boundary, through `money.toMajor(minor)` | `fl_chart` needs doubles; nothing is calculated with them | convention |
| Do arithmetic and comparisons on integers (see `CategoryBudgetStatus.state`) | Thresholds such as 80% must not depend on rounding | unit tests |
| `amount_minor` is always positive; the direction comes from the transaction type | One sign convention, enforced by a `CHECK` | schema |

## Dates and the clock

| Rule | Reason | Enforced by |
|---|---|---|
| Use `clock.now()` from `package:clock`, never `DateTime.now()` | Tests freeze time with `withClock` | `tool/forbidden_patterns.sh` |
| "Today" is `ref.watch(todayProvider)`, the current month `ref.watch(currentMonthProvider)` | They refresh when the app resumes | convention |
| Period maths uses `local_date` strings and `YearMonth`, with half-open ranges `[startDate, endDateExclusive)` | Timezone changes must not move a transaction to another month; no end-of-month special cases | `test/core/local_date_test.dart`, report tests |
| Timestamps are unix seconds UTC; convert with `nowSeconds()` and `fromSeconds()` | One representation in the database | convention |

## Error handling

| Rule | Reason | Enforced by |
|---|---|---|
| Repository write methods return `Future<Result<T>>` and wrap their body in `guard(...)` | Expected errors are values the UI must handle | convention; repository tests assert "returned, not thrown" |
| Signal an expected error by throwing a `Failure` subclass inside `guard` | `guard` converts it to `Err` | convention |
| Never ignore a `Result`. On failure show `failure.message` | Silent failures lose user data | convention |
| A `Failure.message` never contains user data | Messages are shown and may be logged | convention |
| Do not catch exceptions from repositories in screens | There is nothing to catch; unknown errors are already mapped to `UnexpectedFailure` | convention |
| Put rules in the database as well (`CHECK`, foreign keys, triggers) | The database rejects invalid rows even when Dart validation is skipped | `test/core/database/schema_test.dart` |

## Logging

| Rule | Reason | Enforced by |
|---|---|---|
| Log only through `AppLogger` | It is a no-op in release builds | `tool/forbidden_patterns.sh` blocks `print(` and `debugPrint(` in `lib` |
| Never log keys, passwords, hashes, emails, amounts, merchants, notes or SQL arguments. Log error *types* and codes | Logs are the easiest way to leak financial data | convention |
| Drift statement logging stays off | It would write amounts and notes to the system log | `tool/forbidden_patterns.sh` (`logStatements: true`) |

## Imports and layering

| Rule | Reason | Enforced by |
|---|---|---|
| presentation → application → domain ← data | See [architecture/overview.md](architecture/overview.md) | `test/architecture/import_rules_test.dart` |
| UI code never imports Drift, `sqlite3`, `core/database/`, `features/*/data/`, `core/security/`, `flutter_secure_storage`, `hashlib` or `local_auth` | The UI goes through providers and interfaces | same test |
| `domain` imports no Flutter widgets, no Riverpod, no Drift | Business rules stay testable as plain Dart | same test |
| Inside `lib/core` and `lib/features`, use `package:expensetracker/...` imports only | Relative imports would hide layer violations from the test | same test |
| New code in `lib/presentation` also uses package imports | Consistency. Some older shared widgets in `lib/widget` still use relative imports | convention |
| No network code: no `package:http`, `package:dio`, `HttpClient(`, `Image.network(`, `NetworkImage(` | The app is offline by design | `tool/forbidden_patterns.sh`, APK permission gate |
| No `shared_preferences` | It stores plain text; use the encrypted database or `SecureStore` | `tool/forbidden_patterns.sh` |
| No hard-coded database key | The key only comes from `DbKeyStore` | `tool/forbidden_patterns.sh` |
| No `env.json` or `.env` in the repository | Secrets do not belong in source control | `tool/forbidden_patterns.sh`, `.gitignore`, gitleaks |

## Riverpod

Providers are written by hand. There is no `riverpod_generator` and no `@riverpod` annotation ([ADR 0002](adr/0002-riverpod-without-codegen.md)).

| Rule | Reason |
|---|---|
| Name providers `<thing>Provider`; repositories `<feature>RepositoryProvider` | Predictable names |
| One `<feature>_providers.dart` per feature, in `application/` | One place to look |
| Type a repository provider as the **interface** (`Provider<TransactionRepository>`) and build the Drift class inside | The UI depends on the interface only |
| Live data from the database: `StreamProvider` over a repository `watch...()` stream | Screens update without manual refresh |
| A parameterised query: `.family` (`budgetStatusProvider(YearMonth)`, `categoriesProvider(CategoryKind)`). The parameter type must implement `==` and `hashCode` | Each parameter value is cached separately |
| A one-shot read: `FutureProvider` (`transactionByIdProvider`) | No stream needed |
| State that the UI changes: a `Notifier` or `AsyncNotifier` with intention-revealing methods (`TransactionFilterNotifier.setQuery`, `AuthController.signIn`) | State changes go through named methods |
| A stateless collection of use cases: a plain class behind a `Provider` (`BackupController`) | No state to hold |
| Screen-scoped state uses `.autoDispose` (history filter, page size, list) | It resets when the screen is left |
| `ref.watch` in `build` methods and provider bodies | Rebuild when the value changes |
| `ref.read` in callbacks and inside notifier methods | A one-time read must not create a dependency |
| `ref.listen` for side effects | Navigation and messages are not build output |
| Local UI state (form fields, selected tab) stays in `setState` | It concerns one widget only |
| Never navigate after login, logout or unlock | The router reacts to `appGateProvider` |
| Leaf providers for platform services exist so tests can override them (`secureStoreProvider`, `biometricAuthProvider`, `fileGatewayProvider`, `passwordHasherProvider`) | No platform channel in tests |

## Widgets

| Rule | Reason |
|---|---|
| Preserve the visual design: layout, spacing, colours, card style, animations. Wiring a screen changes where data comes from, not how it looks | The design is a given |
| Text styles through `AppFonts.ibmPlexSans(...)`; colours from `AppTheme` | One bundled font, one palette; no `google_fonts` |
| Icons for categories through `CategoryIcons.of(iconKey)`; never a `switch` on names | One registry maps stored keys to icons |
| Render an `AsyncValue` with `.when(...)`: loading → `LoadingSkeletonWidget` or a small progress indicator, error → a short text, empty → `EmptyStateWidget` | Every state is visible |
| Transaction rows use `TransactionTile` | One row widget |
| Navigate with `AppRoutes` constants: `context.go` for tabs, `context.push` for full-screen pages | No string literals for routes |
| Dispose every controller you create | No leaks |
| Screens are `ConsumerWidget` or `ConsumerStatefulWidget` | Access to `ref` |
| No mock data and no model classes declared inside screen files; use the domain types | One source of truth |

## Naming

| Thing | Pattern | Example |
|---|---|---|
| Files | `snake_case.dart` | `drift_budget_repository.dart` |
| Repository interface | `<Feature>Repository` in `domain/` | `BudgetRepository` |
| Drift implementation | `Drift<Feature>Repository` in `data/` | `DriftBudgetRepository` |
| Drift row classes | `<Name>Row` (set with `AS` in `schema.drift`) | `TransactionRow` |
| Domain entity | no suffix | `Account`, `TransactionEntry` |
| Input for a write | `<Name>Draft` | `TransactionDraft` |
| Rules holder | `abstract final class <Name>Rules` | `AuthRules`, `BackupRules` |
| Streams | `watch...` | `watchStatus` |
| Screen folder and class | `<name>_screen/`, `<Name>Screen` | `lock_screen/`, `LockScreen` |
| Enum values stored in the database | the Dart enum `name` | `TransactionType.expense` ↔ `'expense'` |
| SQL | `snake_case`; indexes `tx_by_<columns>` | `tx_by_date` |

## Documentation comments

- Public classes, members and providers in `lib/core`, `lib/features` and `lib/routes` carry a `///` comment that says what the thing is for, not how it is written. This is a convention (the `public_member_api_docs` lint is not enabled).
- Explain *why* in normal `//` comments where the code would otherwise look wrong (see `signIn`: "Always run the hash so a wrong email takes as long as a wrong password").
- Remove the template's `// TODO: Replace with [Riverpod/Bloc] for production` comments when a screen is wired.

## Tests

| Rule | Enforced by |
|---|---|
| New logic has tests; a bug fix has a test that failed before the fix | PR checklist |
| Coverage stays at or above 80% overall and 95% for `lib/core/money/`, `lib/core/time/` and every `domain/` folder | `tool/check_coverage.dart` in CI |
| One widget test file per screen under `test/presentation/` | convention |
| A schema change comes with a snapshot and a migration test | `test/core/database/migration_test.dart` |
| Tests use the frozen clock and the helpers in `test/helpers/` | See [testing.md](testing.md) |

## Formatting

`dart format .` with the default settings. The pre-commit hook checks staged Dart files and CI checks `lib`, `test` and `tool`. Generated files (`*.g.dart`, `test/generated_migrations/`) are never edited by hand.
