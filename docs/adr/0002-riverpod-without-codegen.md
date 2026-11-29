# 0002. Riverpod without code generation

- Status: Accepted
- Date: 2026-11-29

## Context

The generated UI kept all state in `setState` with hard-coded data, marked with comments asking for "Riverpod/Bloc". The real data layer needs dependency injection (database, keystore, hasher, biometrics, file dialogs), live data from database streams, and a way to replace platform services in tests.

The project already runs one code generator (`drift_dev`). Riverpod offers a second one (`riverpod_generator` with `@riverpod` annotations).

## Decision

- Use `flutter_riverpod` 3 for state and dependency injection.
- Write providers **by hand**: `Provider`, `StreamProvider`, `FutureProvider`, `NotifierProvider`, `AsyncNotifierProvider`, with `.family` and `.autoDispose` where needed.
- Do not add `riverpod_generator`, `riverpod_annotation` or `riverpod_lint`.
- Keep one `<feature>_providers.dart` per feature in `application/`, and the root providers in `lib/core/providers.dart`.
- Disable Riverpod's automatic retry at the `ProviderScope` (`retry: (count, error) => null`), so a database that cannot be opened fails once and is shown to the user.

## Consequences

- `build_runner` only generates Drift code. Generated output is limited to `app_database.g.dart`, and the "generated code is up to date" CI check stays simple.
- Provider types are visible in the source, which helps a reader new to the project.
- More boilerplate per provider, and naming is a convention instead of being generated ([coding standards](../coding-standards.md)).
- Family parameters must implement `==` and `hashCode` by hand (`YearMonth` does).
- Tests override the leaf providers (`secureStoreProvider`, `biometricAuthProvider`, `fileGatewayProvider`, `passwordHasherProvider`, `databaseProvider`) and run the real app above them.
- Moving to code generation later is possible provider by provider.
