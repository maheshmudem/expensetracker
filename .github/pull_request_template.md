## What and why

<!-- One or two sentences. Link the issue if there is one. -->

## How it was tested

<!-- Commands you ran and, for UI changes, what you checked on a device. -->

## Checklist

- [ ] `dart format .`, `flutter analyze --fatal-infos` and `flutter test` pass locally
- [ ] New logic has tests; a bug fix has a test that failed before the fix
- [ ] Money is `int` minor units and formatted through `MoneyFormatter`
- [ ] No user data in logs, error messages or analytics
- [ ] Schema changed? `schemaVersion` bumped, migration step added, new snapshot in `drift_schemas/`, migration test added, `docs/database/` updated
- [ ] New dependency or permission? Reason noted in `docs/security/security.md`
- [ ] Docs and `CHANGELOG.md` updated when behaviour changed
