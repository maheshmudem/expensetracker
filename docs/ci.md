# Continuous integration and local hooks

> **Status: the workflow has not been run yet.** `.github/workflows/ci.yml` is written but has never executed on GitHub. Expect to fix details on the first run; the known ones are listed under [Before the first run](#before-the-first-run).

## Workflow overview

File: `.github/workflows/ci.yml`.

| Setting | Value |
|---|---|
| Triggers | push to `main` or `v1`; every pull request; nightly at 03:00 UTC |
| Permissions | `contents: read` only |
| Concurrency | one run per ref; a newer push cancels the running one |
| Flutter version | `FLUTTER_VERSION: "3.44.6"` (stable), set once in `env` |
| Runner | `ubuntu-latest` for every job |

```mermaid
flowchart LR
    Q["quality"] --> B["build-android"]
    S["security"]
```

`quality` and `security` start in parallel. `build-android` waits for `quality`.

## Job: `quality` (Format, analyze, test)

| Step | Command | A failure means |
|---|---|---|
| Checkout, set up Flutter | `actions/checkout`, `subosito/flutter-action` with cache | Infrastructure problem or the pinned Flutter version is unavailable |
| Install dependencies (locked) | `flutter pub get --enforce-lockfile` | `pubspec.lock` does not match `pubspec.yaml`. Run `flutter pub get` locally and commit the lockfile |
| Generated code is up to date | `dart run build_runner build`, then `git diff --exit-code -- '*.g.dart'` | `schema.drift` or `app_database.dart` changed without committing the regenerated `app_database.g.dart` |
| Format | `dart format --output=none --set-exit-if-changed lib test tool` | A file is not formatted. Run `dart format .` |
| Analyze | `flutter analyze --fatal-infos` | An error, warning or info from the analyzer |
| Forbidden patterns | `sh tool/forbidden_patterns.sh` | A banned pattern is in `lib` (table below) |
| Test with coverage | `flutter test --coverage` | A test failed |
| Coverage thresholds | `dart run tool/check_coverage.dart` | Coverage is under 80% overall or under 95% for money, time and domain code |
| Upload coverage | `actions/upload-artifact` (`coverage/lcov.info`, always) | Never fails the job |

Patterns blocked by `tool/forbidden_patterns.sh`:

| Pattern | Scope | Why |
|---|---|---|
| `print(` / `debugPrint(` | `lib` | Use `AppLogger`; logging user data leaks it |
| `logStatements: true` | `lib` | SQL logging would write amounts and notes to the system log |
| `PRAGMA key` / `PRAGMA rekey` with a literal hex key | `lib` | The key must only come from `DbKeyStore` |
| `double.parse(` / `double.tryParse(` | `lib/features`, `lib/core/money` | Money is integer minor units; use `MoneyParser` |
| `DateTime.now()` | `lib` | Use `clock.now()` so tests can freeze time |
| `package:http`, `package:dio`, `HttpClient(`, `Image.network(`, `NetworkImage(` | `lib` | The app is offline by design |
| `package:shared_preferences` | `lib` | Plain-text storage |
| A file named `env.json` or `.env` in the repository root | | Secrets do not belong in the repository |

Generated `*.g.dart` files are skipped.

## Job: `security` (Secrets and dependency audit)

| Step | Command | A failure means |
|---|---|---|
| Checkout with full history | `fetch-depth: 0` | |
| Secret scan | gitleaks 8.21.2, `gitleaks detect --source . --redact --no-banner` | Something that looks like a secret is in the working tree **or anywhere in the git history** |
| Known vulnerabilities | OSV-Scanner 1.9.2, `osv-scanner --lockfile=pubspec.lock` | A locked dependency has a published vulnerability. Upgrade it or assess and document the finding |

Both tools are downloaded from their GitHub release pages by version number. The downloads are not checksum-verified.

## Job: `build-android` (Release APK and permission gate)

Runs after `quality`.

| Step | Command | A failure means |
|---|---|---|
| Set up Java 17 (Temurin) and Flutter | | |
| Dependencies | `flutter pub get --enforce-lockfile` | As above |
| Build obfuscated release APK | `flutter build apk --release --obfuscate --split-debug-info=build/symbols` with `ALLOW_DEBUG_SIGNING=true` | The Android release build is broken (Gradle, native SQLite build, R8) |
| Permission gate | `sh tool/check_apk_permissions.sh` | The merged manifest of the APK requests a permission that is not on the allow list. Most likely a plugin added one |
| Upload | APK and `build/symbols`, kept 7 days | |

The APK is a **smoke build signed with the debug key**. It proves that a release build works; it must never be distributed. `allowDebugSigning` exists only for this job and for local test builds; without it and without `android/key.properties` the Gradle build fails on purpose.

The permission allow list is `android.permission.USE_BIOMETRIC` and `android.permission.USE_FINGERPRINT`. The app-private `*.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` that AndroidX adds is ignored. `INTERNET` is not allowed. The script needs `aapt2` or `aapt` on the `PATH`, or `ANDROID_HOME` / `ANDROID_SDK_ROOT` set, and exits with 2 when the APK or the tool is missing.


## Before the first run

Known points to resolve when the workflow runs for the first time:

| Point | Detail |
|---|---|
| Secrets in the git history | The initial commit contains `env.json` with entries named like API keys. The file is deleted now, but gitleaks scans the full history and may report it. If any value was real, rotate it; then either rewrite the history or add a gitleaks baseline |
| `pubspec.lock` must be committed | `--enforce-lockfile` needs it |
| Native library on Linux | The encrypted SQLite library is provided by the `sqlite3` package's build hook. This has only been exercised on the development machine (Windows) so far |
| Coverage numbers | The thresholds have only been checked locally |
| Default branch | Pushes trigger CI on `main` and `v1` only |

## Action versions

Actions are pinned by **tag**, not by commit SHA:

| Action | Pin |
|---|---|
| `actions/checkout` | `v4` |
| `actions/setup-java` | `v4` |
| `actions/upload-artifact` | `v4` |
| `subosito/flutter-action` | `v2` |
| `reactivecircus/android-emulator-runner` | `v2` |

A tag can be moved by the action's owner. Pinning by SHA would be stricter and is a possible later hardening step. Dependabot keeps the tags current.

## Dependabot

File: `.github/dependabot.yml`.

| Ecosystem | Schedule | Notes |
|---|---|---|
| `pub` | weekly | At most 5 open PRs. Minor and patch updates are grouped into one PR; major updates come separately |
| `github-actions` | weekly | |

Dependabot PRs go through the same CI. Review major updates by hand, in particular `sqlite3`, `drift` and `flutter_secure_storage` (see [ADR 0001](adr/0001-drift-with-sqlite3mc-encryption.md)).

## Local hooks

Enable once per clone:

```sh
git config core.hooksPath .githooks
```

| Hook | Runs | Notes |
|---|---|---|
| `.githooks/pre-commit` | 1. `dart format --set-exit-if-changed` on staged Dart files (generated files excluded) 2. `sh tool/forbidden_patterns.sh` 3. `flutter analyze --fatal-infos` 4. `gitleaks protect --staged` if gitleaks is installed | Without gitleaks the secret scan is skipped with a message; CI still runs it |
| `.githooks/pre-push` | `flutter test` | A failing test aborts the push |

The hooks are plain `sh` scripts and run in the shell bundled with Git for Windows. They can be bypassed with `--no-verify`; CI is the gate that counts.

## Updating the pinned Flutter version

1. Install the new version locally and run `flutter pub get`, `dart run build_runner build`, `flutter analyze --fatal-infos` and `flutter test`.
2. Change `FLUTTER_VERSION` in `.github/workflows/ci.yml`.
3. Change the version in `README.md` (tech stack and prerequisites) and in this file.
4. If the minimum changes, update `environment: flutter:` and `sdk:` in `pubspec.yaml`.
5. Commit the updated `pubspec.lock` if dependencies moved.
6. Re-check the note about the `sqlite3` version in [ADR 0001](adr/0001-drift-with-sqlite3mc-encryption.md): a newer Flutter may allow a newer `sqlite3`.
7. Build a release APK and run `sh tool/check_apk_permissions.sh`; a new Flutter or plugin version can change the merged manifest.
