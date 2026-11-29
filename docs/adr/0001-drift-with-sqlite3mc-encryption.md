# 0001. Drift with SQLite3MultipleCiphers encryption

- Status: Accepted
- Date: 2026-11-29

## Context

The app stores financial records on the phone and has no server. It needs a relational store with real constraints, aggregate queries and change notifications, and the file must be unreadable if it is copied off the device. The template the UI came from used `shared_preferences`, which stores plain text.

## Decision

- Use **Drift** over `package:sqlite3`. The schema, constraints, view and aggregate queries are written in SQL in `lib/core/database/schema.drift`; Drift generates typed Dart and provides `watch()` streams.
- Encrypt the whole file with **SQLite3MultipleCiphers**, selected at build time by the `hooks: user_defines: sqlite3: source: sqlite3mc` block in `pubspec.yaml`.
- Open the database ourselves (`DatabaseOpener`, `NativeDatabase.createInBackground`) and apply a raw 32-byte key from the platform keystore with `PRAGMA key = 'raw:...'`.
- Verify on every connection that the cipher is linked and that the key works (`applyKey`). A build without the cipher refuses to open the database.
- `sqlcipher_flutter_libs` and `drift_flutter` are deliberately not used. The encrypted build comes from `package:sqlite3`'s own build hook, and the app needs full control over how the connection is opened and keyed.

## Consequences

- One mechanism protects all data, including the password hash and settings.
- The build depends on the `hooks` block. Removing it would link plain SQLite; the `applyKey` check and `encryption_spike_test.dart` turn that mistake into an immediate failure instead of silent plaintext.
- `pubspec.lock` resolves `sqlite3` to 3.5.x (`pubspec.yaml` allows `^3.4.0`). It is held below 3.6 because newer versions need a newer Flutter than the pinned 3.44. Re-check this when Flutter is upgraded, and accept `sqlite3` or `drift` major updates only after running the database tests.
- Losing the key means losing the data. This forces the backup feature ([0008](0008-backup-file-format.md)) and the startup-error screen.
- Schema changes need discipline: version bump, migration step, snapshot, test ([migrations](../database/migrations.md)).
- Encryption has only been exercised by tests on the development machine, not on a phone.
