# 0008. Backup file format

- Status: Accepted
- Date: 2026-11-29

## Context

The database key never leaves the device, and platform cloud backup of the app is disabled, so a lost phone, a lost key or a reinstall would mean lost data. Users need a way to take their data out and bring it back, also on another phone, without weakening the at-rest protection.

Options considered: copying the raw database file (useless without the device key), a plaintext JSON or CSV dump (unprotected), or the database re-encrypted for transport.

## Decision

- A backup is a single `.etbak` file: the magic `ETBK1`, a 4-byte big-endian header length, a small JSON header, then a **complete encrypted SQLite database**.
- The payload is made with `VACUUM INTO` (a consistent snapshot) and then re-keyed with `PRAGMA rekey` from the device key to a **backup key**.
- The backup key is derived from a user passphrase with Argon2id and a random 16-byte salt. Parameters and salt are in the header; the passphrase (minimum 10 characters) is not stored.
- The header also carries the format version and the database `schemaVersion`. It is readable and not authenticated.
- Restore verifies before it replaces anything: header shape, KDF bounds (memory at most 262144 KiB, iterations at most 10), schema version not newer than the app, key check, `PRAGMA integrity_check`, presence of `app_meta`. Then it re-keys to the device key, swaps the files and rolls back if the new file does not open.
- A separate **plaintext CSV export** exists for use in spreadsheets, with a formula-injection guard.

## Consequences

- A backup is exactly the database: no second serialisation format to keep in step with the schema. Older backups are upgraded by the normal migrations after restore.
- The device key is never exposed, and a restore works on a device with a different key or no key.
- The backup includes the account, password hash, session and settings.
- Security of a shared backup rests on the passphrase alone. A forgotten passphrase cannot be recovered.
- Backups from a newer schema are rejected; users must update the app first.
- The schema version is duplicated as `_schemaVersion` in `backup_service.dart`; a test keeps it equal to `AppDatabase.schemaVersion`.
- The whole backup file is read into memory during restore, which is acceptable for a personal ledger.
- The CSV is unprotected once exported.
