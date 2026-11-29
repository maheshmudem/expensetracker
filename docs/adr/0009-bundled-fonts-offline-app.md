# 0009. Bundled fonts, offline app

- Status: Accepted
- Date: 2026-11-29

## Context

The generated project depended on `google_fonts`, which fetches font files over the network at run time, and on `dio`, `cached_network_image` and `connectivity_plus`. It also shipped an `env.json` with entries for cloud service keys.

The app's purpose needs none of this. Every network capability is a way for financial data to leave the device, and an `INTERNET` permission makes the promise "your data stays on your phone" unverifiable.

## Decision

- The app makes **no network requests**.
- IBM Plex Sans (Light, Regular, Medium, SemiBold, Bold) is bundled in `assets/fonts` with its licence (`OFL.txt`) and declared in `pubspec.yaml`. `AppFonts` (`lib/theme/app_fonts.dart`) replaces the `google_fonts` API with the same call shape.
- `google_fonts`, `dio`, `cached_network_image`, `connectivity_plus`, `shared_preferences`, `fluttertoast` and `web` are removed, and `env.json` is deleted and git-ignored.
- The Android release manifest requests no `INTERNET` permission.
- Automated gates keep it that way: `tool/forbidden_patterns.sh` (network client code, `shared_preferences`, `env.json`), `tool/check_apk_permissions.sh` (permissions of the built APK) and gitleaks (committed secrets).

## Consequences

- Text renders identically with or without connectivity, from the first frame.
- Tests can load the real font (`test/flutter_test_config.dart`), so layout tests use real metrics.
- The app size grows by the five font files.
- Features that need a network (sync, exchange rates, remote backup, crash reporting) are out of scope. Adding one means revisiting this record and the [threat model](../security/threat-model.md).
- Debug and profile builds still have `INTERNET` in their own manifests; the Flutter tooling needs it. Only release builds are offline by construction.
- A plugin can add a permission through manifest merging; the APK gate exists for exactly that case, but it runs in CI, which has not been executed yet.
