# Backup, restore, export, erase and recovery

Code: `lib/features/backup/data/backup_service.dart` (file work), `lib/features/backup/application/backup_providers.dart` (`BackupController`), `lib/features/backup/domain/` (rules, CSV encoder), `lib/core/database/database_opener.dart`, `lib/presentation/startup_error_screen/`.

Status: `BackupService` and `BackupController` are implemented and covered by `test/features/backup_service_test.dart`. The Backup screen (`/backup`) and the startup-error screen both use them; the screen is covered by `test/presentation/backup_screen_test.dart`, except for a completed restore and a completed erase, which are only tested at the service level.

Security reasoning: [../security/security.md](../security/security.md), [ADR 0008](../adr/0008-backup-file-format.md).

## Why a backup is not a copy of the database file

The live database is encrypted with a random key that exists only in this device's Keystore or Keychain. A plain copy of the file is useless on another phone, and Android cloud backup of the app is disabled for the same reason. A backup is therefore the database **re-encrypted with a key derived from a passphrase** the user chooses.

## Backup file format (`.etbak`)

| Part | Size | Content |
|---|---|---|
| Magic | 5 bytes | ASCII `ETBK1` (format marker and version) |
| Header length | 4 bytes | unsigned, big endian |
| Header | as given, at most 4096 bytes | UTF-8 JSON, not secret |
| Payload | rest of the file | a complete SQLite database, encrypted with the backup key |

Header fields:

```json
{
  "format": 1,
  "schemaVersion": 1,
  "createdAt": "2026-07-26T09:00:00.000Z",
  "kdf": { "name": "argon2id", "m": 19456, "t": 2, "p": 1, "salt": "<base64, 16 bytes>" }
}
```

| Field | Meaning |
|---|---|
| `format` | File format version; must equal 1 |
| `schemaVersion` | Database schema version of the payload |
| `createdAt` | UTC time of the backup, ISO 8601 |
| `kdf.m`, `kdf.t`, `kdf.p` | Argon2id memory in KiB, iterations, parallelism used for this file |
| `kdf.salt` | Random 16-byte salt, base64 |

The backup key is `Argon2id(passphrase, salt, m, t, p)` with a 32-byte output. Neither the passphrase nor the device key is in the file.

The payload contains everything in the database: transactions, accounts, categories, budgets, settings, and also the account row with its password hash and the session row. After a restore, the app uses the account, password and settings from the backup.

File name: `expensetracker-<yyyyMMdd-HHmmss>.etbak`.

## Create a backup

```mermaid
sequenceDiagram
    actor U as User
    participant C as BackupController
    participant S as BackupService
    participant DB as Live database
    participant I as Background isolate
    participant FS as Export folder

    U->>C: createBackup with passphrase
    C->>S: createBackup
    S->>S: passphrase at least 10 characters, device key available
    S->>DB: VACUUM INTO temp file
    Note over FS: temp file is a consistent snapshot, still encrypted with the device key
    S->>S: random salt, derive backup key with Argon2id
    S->>I: open temp with device key, PRAGMA rekey to backup key
    S->>FS: write magic, header length, header, then the temp file
    S->>DB: app_meta.last_backup_at = now
    S->>FS: delete temp file
    S-->>C: Ok with the .etbak file
    C-->>U: caller shares the file, then calls cleanExports
```

- The export folder is `<temporary directory>/export` (`exportDirectoryProvider`).
- The file is handed to the system share sheet through `FileGateway.shareFile`. Where it ends up is the user's choice.
- `cleanExports` deletes everything in the export folder afterwards.
- Failures: a passphrase shorter than 10 characters gives a `ValidationFailure`; a missing device key or a write error gives `BackupFailure(io)`. The temp file is removed in every case.

## Restore

Restore **replaces all data** on the device with the content of the backup.

```mermaid
sequenceDiagram
    actor U as User
    participant C as BackupController
    participant S as BackupService
    participant I as Background isolate
    participant FS as Database folder
    participant O as DatabaseOpener

    U->>C: restore file with passphrase
    C->>S: restore
    S->>S: parse header, reject bad magic, bad JSON, oversized KDF parameters
    S->>S: reject schemaVersion newer than this build
    S->>S: derive backup key from passphrase and header parameters
    S->>FS: write payload to expensetracker.sqlite.restore
    S->>S: read device key, or create one if none exists
    S->>I: open with backup key, integrity_check, app_meta present, rekey to device key
    alt wrong passphrase, damaged file or not our database
        I-->>S: wrongKey or corrupt
        S-->>C: Err, live data untouched
    else verified
        S->>C: closeLive
        S->>FS: delete WAL sidecars, rename live to .bak, rename .restore to live
        S->>O: open, runs migrations if the backup is older
        alt open succeeds
            S->>FS: set last_restore_at, close, delete .bak
            S-->>C: Ok
        else open fails
            S->>FS: delete the new file, rename .bak back to live
            S-->>C: Err, previous data is back
        end
    end
    C->>C: invalidate databaseProvider in every case
```

Order of checks, and what each failure means:

| Step | Failure | Live data |
|---|---|---|
| Header: magic, length, JSON shape, `format` | `corruptFile` ("This is not an ExpenseTracker backup file.") | untouched |
| KDF bounds: `m` over 262144 KiB or `t` over 10 | `corruptFile`. A hostile file cannot make the phone spend unbounded memory or time | untouched |
| `schemaVersion` greater than this build's | `newerSchema` | untouched |
| Open the payload with the derived key | `wrongPassphrase` | untouched |
| `PRAGMA integrity_check`, `app_meta` exists | `corruptFile` | untouched |
| File swap and first open | the original error; the previous file is renamed back | rolled back |
| Reading the backup file | `io` | untouched |

Everything up to the swap works on a separate file (`.restore`), which is always deleted at the end. The swap is the only point where the old data is at risk, and the old file is kept as `.bak` until the new one has opened successfully.

After the swap, `BackupController.restore` invalidates `databaseProvider`. The database reopens, `appStartupProvider` and `AuthController` rebuild, and the router follows the restored state. The session row travels with the backup, and a backup is made while signed in, so the app normally continues on Home, or on the lock screen when the backup has the biometric lock enabled.

The backup key is replaced by the device key during verification (`PRAGMA rekey`), so the restored database is again protected by a key that never leaves the device.

## CSV export

`BackupController.exportCsv` writes **every live transaction** to `expensetracker-transactions.csv` in the export folder and returns the file for sharing.

| Column | Content |
|---|---|
| Date | `yyyy-MM-dd` |
| Time | `HH:mm` |
| Type | `Expense`, `Income` or `Transfer` |
| Amount | plain number without symbol or grouping; negative for expenses |
| Currency | ISO code of the display currency |
| Category | name, empty for transfers |
| Account | source account |
| To account | destination of a transfer, otherwise empty |
| Merchant | |
| Note | |

Format: comma separated, CRLF line endings, cells quoted when they contain a comma, a quote or a line break (RFC 4180).

**The CSV is not encrypted.** Once shared it is outside the app's protection. `cleanExports` removes the app's own copy after sharing.

Formula-injection guard (`CsvEncoder.cell`): a cell that starts with `=`, `+`, `-`, `@`, a tab or a carriage return is prefixed with an apostrophe, so a merchant named `=HYPERLINK(...)` is shown as text by a spreadsheet instead of being run. Plain numbers such as `-12.50` are left alone so the Amount column stays numeric.

## Erase everything

`BackupController.eraseEverything`:

1. closes the live database;
2. `DatabaseOpener.erase` deletes `expensetracker.sqlite` and its `-wal`, `-shm` and `-journal` files, then deletes the key from the keystore;
3. invalidates `databaseProvider`.

The next open finds no key and no file, which is the first-launch case: a new key, a new seeded database, and the app shows onboarding again. Erase cannot be undone. It does not touch backup files the user saved elsewhere.

## Startup-error screen

`DatabaseOpener.open` decides from two facts, "is there a key" and "is there a file":

| Key | File | Result |
|---|---|---|
| yes | yes | Open |
| no | no | First launch: new key, new database |
| yes | no | Stale key (for example after a reinstall where the keystore entry survived): new key, new database |
| no | yes | `StorageFailure(keyMissing)`. Nothing is deleted |

Other failures while opening:

| Reason | Cause |
|---|---|
| `openFailed` | The file cannot be decrypted or read (wrong key, damaged file) |
| `cipherUnavailable` | The app was built without the encrypted SQLite library |
| `newerSchema` | The file was written by a newer version of the app |

In all these cases `databaseProvider` holds the `StorageFailure`, the gate is `startupError` and the router shows `StartupErrorScreen` with the failure's message and up to three actions:

| Action | Shown | Effect |
|---|---|---|
| Try again | for every reason except `keyMissing` | Invalidates `databaseProvider`: opens again |
| Restore from backup | always | File picker, passphrase dialog, then `BackupController.restore` |
| Erase data and start over | always, after a confirmation dialog | `BackupController.eraseEverything` |

The app never deletes data on its own. The user chooses.

### The key-lost path

The key can be missing while the file exists, for example when the keystore entry was removed but the app data was not. The data in that file cannot be decrypted by anyone any more. The way back is a backup:

```mermaid
flowchart TD
    A["App start"] --> B{"Key present?"}
    B -- "no, but file exists" --> C["StorageFailure keyMissing"]
    C --> D["Startup-error screen"]
    D --> E["Restore from backup"]
    D --> F["Erase data and start over"]
    E --> G["Pick .etbak file, enter passphrase"]
    G --> H["New device key is created"]
    H --> I{"Backup verifies?"}
    I -- yes --> J["Backup re-keyed to the new key, replaces the unreadable file"]
    J --> K["Database reopens, app continues with the backup's data"]
    I -- no --> L["Error message, old file left in place"]
    L --> D
    F --> M["File and key deleted, fresh database, onboarding"]
```

One detail of the current code: on this path the new device key is created *before* the backup is verified. If the restore then fails (wrong passphrase, damaged file), the key stays. The old file is still there and still unreadable, but the next open now reports `openFailed` instead of `keyMissing`, and "Try again" appears although it cannot succeed. Restoring a valid backup or erasing still works as described.

Without a backup, the data is lost. This is stated in the [threat model](../security/threat-model.md).

## Passphrase rules

| Rule | Where |
|---|---|
| At least 10 characters when creating a backup | `BackupRules.validatePassphrase`, enforced again in `BackupService.createBackup` |
| Typed twice when creating | `showPassphraseDialog(confirm: true)` |
| Any non-empty text accepted when restoring | the backup itself decides whether it is right |
| Not stored anywhere | a forgotten passphrase makes the backup unrecoverable |
