# Security implementation reference

How each protection is built, with the file to read for the details. The reasoning and the limits are in [threat-model.md](threat-model.md).

Nothing here has been verified on a real Android or iOS device yet; the behaviour is covered by tests on the development machine only.

## Database key lifecycle

Code: `lib/core/security/db_key_store.dart`, `lib/core/security/secure_store.dart`, `lib/core/database/database_opener.dart`.

| Property | Value |
|---|---|
| Key | 32 bytes from `Random.secure()`, stored as 64 lowercase hex characters |
| Storage | `flutter_secure_storage` (Android Keystore, iOS Keychain), entry name `db_key_v1` |
| iOS accessibility | `KeychainAccessibility.first_unlock_this_device`: readable after the first unlock since boot, never leaves the device |
| Validation on read | Must match `^[0-9a-f]{64}$`; anything else is treated as "no key" |
| Where else it appears | Nowhere: not in the database, not in logs, not in backups |
| Rotation | Not implemented. A new key is created only on first launch, after an erase, when a stale key is found without a file, or during a restore on a device without a key |
| Deletion | Only by "erase everything" (`DatabaseOpener.erase`) |

### Open-state table

`DatabaseOpener.open` looks at two facts and never deletes anything by itself:

| Key in keystore | Database file | Result |
|---|---|---|
| yes | yes | Open the file with the key |
| no | no | First launch: create a key, create and seed the database |
| yes | no | Stale key (for example a reinstall where the keystore entry survived): create a **new** key and a new database |
| no | yes | Throw `StorageFailure(keyMissing)`. The file is kept |

After constructing the connection, `open` runs `SELECT 1` so that decryption and migration happen immediately. Any error closes the connection and becomes one of:

| `StorageFailureReason` | Cause |
|---|---|
| `keyMissing` | Row 4 of the table |
| `cipherUnavailable` | The encrypted SQLite build is not linked |
| `newerSchema` | The file's schema version is higher than the app's (`onUpgrade`) |
| `openFailed` | Everything else: wrong key, damaged file |

The user-facing recovery is described in [../flows/backup-and-recovery.md](../flows/backup-and-recovery.md#startup-error-screen).

## Cipher selection and verification

The encrypted build of SQLite is chosen at build time in `pubspec.yaml`:

```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc
```

Removing this block would silently link plain SQLite. `applyKey` in `database_opener.dart` makes that impossible to miss. It runs on every new connection, in debug and release builds:

| Step | Statement | Purpose |
|---|---|---|
| 1 | `PRAGMA cipher;` | Returns a row only in the SQLite3MultipleCiphers build. An empty result throws, and `open` reports `cipherUnavailable` |
| 2 | `PRAGMA key = 'raw:<64 hex>';` | Sets the raw key (no key derivation inside SQLite) |
| 3 | `SELECT count(*) FROM sqlite_master;` | `PRAGMA key` always succeeds; only a read proves that the key is right |
| 4 | `PRAGMA foreign_keys = ON;` | |
| 5 | `PRAGMA journal_mode = WAL;` | Skipped for the temporary files of backup and restore |

The live connection runs in a background isolate (`NativeDatabase.createInBackground`). The cipher algorithm is the library's default; the code does not select one.

Tests: `test/core/database/encryption_spike_test.dart` (cipher linked, file not plaintext, wrong key fails, WAL, rekey) and `test/core/database/database_opener_test.dart` (the state table).

## Password hashing

Code: `lib/core/security/password_hasher.dart`.

| Property | Value |
|---|---|
| Algorithm | Argon2id (`hashlib`) |
| Memory | 19456 KiB (19 MiB) |
| Iterations | 2 |
| Parallelism | 1 |
| Salt | 16 random bytes per hash |
| Output | 32 bytes |
| Execution | In a background isolate (`Isolate.run`) |
| Comparison | Constant time (`constantTimeEquals`) |

Stored format, in `user_account.password_hash`:

```text
argon2id$m=19456,t=2,p=1$<salt, base64>$<hash, base64>
```

The parameters travel with the hash. `verify` uses the stored parameters; a malformed value never verifies. `needsRehash` reports hashes made with less memory, fewer iterations or a different parallelism, and a successful sign-in then replaces the hash using the current parameters.

Password rules (`AuthRules`): 8 to 128 characters, no composition rules. The password itself is never stored or logged.

The hash lives inside the encrypted database, so it has the same at-rest protection as the data and is part of every backup.

## Lockout

Code: `AuthRules.lockoutFor` in `lib/features/auth/domain/auth.dart`; `_checkLockout`, `_recordFailure`, `_recordSuccess` in `drift_auth_repository.dart`.

| Consecutive failures | Lockout |
|---|---|
| 1 to 4 | none |
| 5 | 30 s |
| 6 | 60 s |
| 7 | 120 s |
| 8 | 240 s |
| 9 | 480 s |
| 10 and more | 900 s (cap) |

- State: `user_account.failed_attempts` and `lockout_until` (unix seconds). It survives restarts.
- Applies to `signIn`, `verifyPassword` (lock screen fallback), `verifyPin` (lock screen PIN), `setPin` and `changePassword`. PIN and password share the same counter.
- During a lockout the attempt is refused before any hashing; the correct password is refused too.
- A success resets both columns.
- `signIn` always computes the hash, also for a wrong email, and returns the same failure for both mistakes.
- The comparison uses the device clock (`clock.now()`). This is a known limit.

## App lock, PIN and biometrics

Code: `lib/core/security/biometric_auth.dart`, `AuthController` and `setBiometricLock` in `auth_providers.dart`, `lib/app.dart`, `lib/presentation/lock_screen/`, `lib/presentation/security_settings_screen/`. Decision: [ADR 0012](../adr/0012-app-lock-pin.md).

| Aspect | Behaviour |
|---|---|
| What it protects | The user interface only. No key is bound to the PIN or the biometric check; the database is already open when the lock screen shows |
| Switch | `app_settings.app_lock_enabled`, independent of biometrics. Enabling biometrics enables the lock; disabling the lock disables biometrics |
| PIN | Optional, 4–6 digits, no repeated or sequential digits. Argon2id in `user_account.pin_hash`; setting it requires the account password |
| Biometric prompt | `local_auth` with `biometricOnly: true` and `persistAcrossBackgrounding: true`; enabling requires one successful prompt |
| Cold start | A remembered session starts as `locked` when the lock is enabled |
| Auto-lock | On resume, if the app was paused or hidden for at least `auto_lock_seconds` (Immediately, 30 s, 1, 5 or 15 min) |
| Fallback | Account password through `verifyPassword`, with the lockout above |
| Errors | Any plugin error counts as "not passed" and is logged by type only |

## Privacy mode

`app_settings.hide_amounts` makes `moneyFormatterProvider` return a formatter that masks every displayed amount (`$••••`). `formatPlain`, used by input fields and the CSV export, is never masked. Toggle: the eye on the Home balance card and Settings › Security.

## Device integrity warning

`lib/core/security/device_integrity.dart` calls native heuristics (method channel `expensetracker/device_integrity`): known `su` paths, `test-keys` builds and root-manager packages on Android; jailbreak paths and a write outside the sandbox on iOS. The result only shows a dismissible warning. It never blocks the app, because such checks can be bypassed and can misfire.

## Local notifications

Decision: [ADR 0013](../adr/0013-local-notifications.md). Reminders are planned on the device and scheduled inexactly. Texts never contain amounts, and notifications are `private` (the lock screen hides their content).

## Receipt photos

Decision: [ADR 0014](../adr/0014-attachments-in-db.md). Photos are BLOBs in the encrypted database (max 2 MiB, JPEG/PNG), so they are encrypted at rest and included in backups. No copies are kept in the file system.

## Backups

Code: `lib/features/backup/data/backup_service.dart`. Format and flows: [../flows/backup-and-recovery.md](../flows/backup-and-recovery.md).

| Aspect | Value |
|---|---|
| Layout | `ETBK1` magic, 4-byte big-endian header length, JSON header, encrypted SQLite payload |
| Payload | `VACUUM INTO` snapshot of the live database, re-keyed from the device key to the backup key with `PRAGMA rekey` |
| Backup key | `Argon2id(passphrase, salt)`, 32 bytes, with the app's current parameters; salt 16 random bytes per file |
| Passphrase | At least 10 characters; not stored |
| KDF bounds on restore | Header rejected if memory is over 262144 KiB or iterations over 10 |
| Header size bound | 1 to 4096 bytes |
| Verification before replacing data | Key check, `PRAGMA integrity_check`, presence of `app_meta` |
| Schema guard | A backup with a `schemaVersion` above the build's `_schemaVersion` is rejected |
| Rollback | The previous database is kept as `.bak` until the restored one has opened |
| Header integrity | The header is not authenticated. Tampering leads to a failed restore, not to a wrong one |

The CSV export is plaintext by design. Its only protection is the formula-injection guard in `lib/features/backup/domain/csv_encoder.dart`.

## Logging rules

Code: `lib/core/logging/app_logger.dart`.

- `AppLogger.info` and `AppLogger.error` return immediately when `kReleaseMode` is true. Release builds log nothing.
- Never pass keys, passwords, hashes, emails, amounts, merchants, notes or SQL arguments.
- Log error **types** and codes, not error text: `'Database open failed: ${error.runtimeType}'`.
- `guard` drops the original exception when it creates an `UnexpectedFailure`, so exception text with user data cannot reach the UI or a log.
- `Failure.message` is written to be safe to display.
- `print`, `debugPrint` and Drift's `logStatements: true` are blocked by `tool/forbidden_patterns.sh`.

## Platform settings

### Android

| File | Setting | Effect |
|---|---|---|
| `android/app/src/main/AndroidManifest.xml` | `USE_BIOMETRIC`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED` are requested | No `INTERNET` permission in release builds. (The debug and profile manifests add `INTERNET` for the Flutter tooling) |
| same | `android:allowBackup="false"` | No Auto Backup, no `adb backup` |
| same | `android:fullBackupContent="@xml/backup_rules"` | Android 11 and older: every domain excluded |
| same | `android:dataExtractionRules="@xml/data_extraction_rules"` | Android 12+: every domain excluded from cloud backup and device transfer |
| `MainActivity.kt` | `FLAG_SECURE` set before `super.onCreate` | Blocks screenshots, screen recording and the recent-apps preview |
| same | Extends `FlutterFragmentActivity` | Required by `local_auth` for the biometric prompt |
| `android/app/build.gradle.kts` | `minSdk = maxOf(flutter.minSdkVersion, 24)` | API 24+ needed by `local_auth` and `flutter_secure_storage` |
| same | Release signing from `android/key.properties`; build fails without it unless `-PallowDebugSigning=true` | A release cannot be signed with the debug key by accident |

### iOS

| File | Setting | Effect |
|---|---|---|
| `ios/Runner/Info.plist` | `NSFaceIDUsageDescription`, `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` | Required for Face ID and receipt photos |
| `lib/core/security/secure_store.dart` | Keychain accessibility `first_unlock_this_device` | Key stays on the device |
| `lib/app.dart` | `_PrivacyCover` while the app is inactive, paused or hidden | Content is not in the app-switcher snapshot |

No further iOS hardening (for example file protection classes or excluding the database from device backups) is configured. The iOS build is unverified.

### Both

- Portrait only (`main.dart`).
- No network code and no analytics or crash reporting SDK.
- Fonts are bundled; nothing is downloaded at run time.

## Automated gates

| Gate | Where it runs | What it catches |
|---|---|---|
| gitleaks | CI `security` job (full history); pre-commit hook on staged changes when installed | Committed secrets: API keys, tokens, private keys |
| OSV-Scanner | CI `security` job, on `pubspec.lock` | Dependencies with published vulnerabilities |
| `tool/forbidden_patterns.sh` | CI `quality` job; pre-commit hook | `print`/`debugPrint`, SQL statement logging, hard-coded database key, `double` parsing of money, `DateTime.now()`, network clients, `shared_preferences`, a committed `env.json` or `.env` |
| `tool/check_apk_permissions.sh` | CI `build-android` job, on the built release APK | Any permission outside the allow list (`USE_BIOMETRIC`, `USE_FINGERPRINT`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`, `VIBRATE`), in particular `INTERNET` added by a plugin through manifest merging |
| `test/architecture/import_rules_test.dart` | Every `flutter test` | UI code importing the database, secure storage, hashing or biometrics directly; domain code depending on Flutter or Drift; relative imports that would hide such violations; `double` money fields |
| Release-signing guard | Gradle, on every release build | A release signed with the debug key |
| `applyKey` cipher check | App start, every connection | A build without database encryption |
| `--enforce-lockfile` | CI | Dependencies drifting from the reviewed lockfile |
| Dependabot | Weekly | Outdated dependencies and actions |

CI has not been executed yet (see [../ci.md](../ci.md)); the local hooks and tests are what has actually run.

## Adding a dependency or a permission

Both change the attack surface. Before merging:

1. State the reason in the pull request.
2. For a permission: add it to the allow list in `tool/check_apk_permissions.sh` and record it in the table below.
3. For a dependency: check what it adds to the merged manifest (build a release APK and run the permission gate) and whether it stores or sends data.
4. Update [threat-model.md](threat-model.md) if an asset or an adversary is affected.

Permissions in use:

| Permission | Requested by | Why |
|---|---|---|
| `android.permission.USE_BIOMETRIC` | The app manifest | Biometric unlock through `local_auth` |
| `android.permission.USE_FINGERPRINT` | Allowed by the gate, not declared by the app | Legacy fingerprint permission that the biometric plugin may merge in |
| `android.permission.POST_NOTIFICATIONS` | The app manifest (and `flutter_local_notifications`) | Local reminders; asked at runtime on Android 13+ |
| `android.permission.RECEIVE_BOOT_COMPLETED` | The app manifest | Restore scheduled reminders after a reboot |
| `android.permission.VIBRATE` | Merged by `flutter_local_notifications` | Notification vibration |

## Release checklist

Nothing has been released yet. Before the first release:

- [ ] **Change the application id.** It is still `com.example.expensetracker`: `applicationId` and `namespace` in `android/app/build.gradle.kts`, the Kotlin package of `MainActivity.kt`, and `PRODUCT_BUNDLE_IDENTIFIER` in the iOS project.
- [ ] **Create a release keystore** and keep it and its passwords outside the repository, with a backup.
- [ ] **Create `android/key.properties`** (git-ignored) with these fields:

  ```properties
  storeFile=<path to the .jks file, relative to the android/ folder or absolute>
  storePassword=<keystore password>
  keyAlias=<key alias>
  keyPassword=<key password>
  ```

- [ ] Confirm `key.properties`, `*.jks` and `*.keystore` are ignored (`.gitignore` already lists them).
- [ ] Set the version in `pubspec.yaml` and move the `[Unreleased]` entries in `CHANGELOG.md` to that version.
- [ ] `flutter pub get --enforce-lockfile`, `dart run build_runner build`, `flutter analyze --fatal-infos`, `sh tool/forbidden_patterns.sh`, `flutter test --coverage`, `dart run tool/check_coverage.dart`.
- [ ] Build with obfuscation and keep the symbols for later stack-trace decoding:

  ```sh
  flutter build apk --release --obfuscate --split-debug-info=build/symbols
  ```

  (or `flutter build appbundle` with the same flags). Do **not** pass `-PallowDebugSigning=true`.
- [ ] `sh tool/check_apk_permissions.sh` on the result: no `INTERNET`.
- [ ] Manual test on a real device: first launch, register, add transactions, restart, biometric lock and auto-lock, backup, erase, restore, CSV export, app switcher shows no content, screenshots blocked.
- [ ] Verify on the device that a missing cipher is impossible: the app starts normally (a build without the cipher would show the startup-error screen).
- [ ] iOS: build, run and repeat the manual test; this has never been done.
- [ ] Check whether any value in the `env.json` of the initial commit was a real credential, and rotate it if so. The file is still in the git history.
- [ ] Re-read [threat-model.md](threat-model.md) and confirm it still matches the build.
