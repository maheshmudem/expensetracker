# Contributing

Thanks for working on ExpenseTracker. This page covers setup, conventions and what "done" means. The technical rules are in [docs/coding-standards.md](docs/coding-standards.md).

## Setup

1. Install Flutter **3.44.6** (stable). CI uses exactly this version.
2. Get dependencies and generate the Drift code:

   ```sh
   flutter pub get
   dart run build_runner build
   ```

3. Install the git hooks (once per clone):

   ```sh
   git config core.hooksPath .githooks
   ```

4. Optional: install [gitleaks](https://github.com/gitleaks/gitleaks). The pre-commit hook uses it when it is on the `PATH`.
5. Check that everything works:

   ```sh
   flutter analyze --fatal-infos
   flutter test
   ```

On Windows, run the `sh` scripts and the hooks in Git Bash (the hooks do this automatically).

## What the hooks do

| Hook | Checks |
|---|---|
| pre-commit | Format of staged Dart files, `tool/forbidden_patterns.sh`, `flutter analyze --fatal-infos`, gitleaks on staged changes (if installed) |
| pre-push | `flutter test` |

Details: [docs/ci.md](docs/ci.md).

## Branches and commits

- Branch from the main branch; one topic per branch.
- Small, focused commits. A commit should do one thing and leave the tests passing.
- Subject line in the imperative mood, about 50 characters, no trailing period: `Add weekly spend query`, not `Added` or `Adds`.
- Use the body to explain *why* when the reason is not obvious from the diff.
- Never commit secrets, signing material, database files or backups. `.gitignore` covers `env.json`, `.env*`, `key.properties`, `*.jks`, `*.keystore`, `*.sqlite*` and `*.etbak`.
- Commit generated files (`*.g.dart`, `test/generated_migrations/`, `drift_schemas/`) together with the change that produced them.

## Pull requests

Fill in the template (`.github/pull_request_template.md`): what and why, how it was tested, and the checklist.

### Definition of done

A change is done when all of this is true:

- [ ] `dart format .`, `flutter analyze --fatal-infos` and `flutter test` pass locally.
- [ ] New logic has tests; a bug fix has a test that failed before the fix.
- [ ] Money is `int` minor units and formatted through `MoneyFormatter`.
- [ ] No user data in logs, error messages or analytics.
- [ ] Schema changed? `schemaVersion` bumped, migration step added, new snapshot in `drift_schemas/`, migration test added, `docs/database/` updated. Follow [docs/database/migrations.md](docs/database/migrations.md).
- [ ] New dependency or permission? Reason noted in [docs/security/security.md](docs/security/security.md).
- [ ] Docs and `CHANGELOG.md` updated when behaviour changed.

Also run before asking for review:

```sh
sh tool/forbidden_patterns.sh
flutter test --coverage
dart run tool/check_coverage.dart
```

For UI changes, say in the pull request what you checked on a device or emulator. Automated tests do not cover real devices (see [docs/testing.md](docs/testing.md)).

## Where code goes

See the "where does new code go?" table in [docs/architecture/folder-structure.md](docs/architecture/folder-structure.md). The short version:

- business rules → `lib/features/<feature>/domain`
- database access → `lib/features/<feature>/data`
- providers → `lib/features/<feature>/application`
- screens → `lib/presentation/<name>_screen`

`test/architecture/import_rules_test.dart` fails when an import crosses a layer the wrong way.

## Adding a dependency

The app is offline and handles financial data, so every dependency is reviewed.

1. Check that it is needed and maintained, and what it pulls in.
2. Add it to `pubspec.yaml`, run `flutter pub get`, commit `pubspec.lock`.
3. It must not need network access. `tool/forbidden_patterns.sh` blocks `http`, `dio` and `shared_preferences` outright.
4. Build a release APK and run the permission gate to see what the plugin adds to the merged manifest:

   ```sh
   ALLOW_DEBUG_SIGNING=true flutter build apk --release
   sh tool/check_apk_permissions.sh
   ```

   The environment variable sets the Gradle property `allowDebugSigning`, the same way CI does. Without it (and without `android/key.properties`) the release build fails on purpose. This build is signed with the debug key and must not be distributed.
5. Hide platform plugins behind an interface with a provider (like `FileGateway`, `BiometricAuth`, `SecureStore`) so tests can replace them.
6. Note the reason in [docs/security/security.md](docs/security/security.md) and in the pull request.

## Adding a permission

1. Explain in the pull request why the app needs it.
2. Add it to `android/app/src/main/AndroidManifest.xml` (and the matching usage description in `ios/Runner/Info.plist` if iOS needs one).
3. Add it to the allow list in `tool/check_apk_permissions.sh`.
4. Record it in the permissions table in [docs/security/security.md](docs/security/security.md) and review [docs/security/threat-model.md](docs/security/threat-model.md).

`INTERNET` is not an ordinary permission request: it reverses [ADR 0009](docs/adr/0009-bundled-fonts-offline-app.md) and needs a new decision record.

## Decisions

Significant design choices are recorded in [docs/adr/](docs/adr/README.md). If your change overturns one, add a new record instead of editing the old one.

## Security issues

Do not open a public issue for a vulnerability. See [SECURITY.md](SECURITY.md).
