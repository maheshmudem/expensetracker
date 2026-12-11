# Schema migrations

How to change the database schema without losing anyone's data. The schema itself is described in [schema.md](schema.md).

Current state: schema version **2**. The `if (from < 2)` step in `lib/core/database/app_database.dart` creates the v2 tables and indexes, adds the new columns and copies `biometric_enabled` into `app_lock_enabled`. `test/core/database/migration_test.dart` upgrades a populated v1 database and checks every row survives.

## What counts as a schema change

| Change | Schema change? |
|---|---|
| New, removed or altered table, column, constraint, index, trigger or view | Yes. Follow the whole procedure |
| New or changed named query in `schema.drift` | No. Run `dart run build_runner build`, nothing else. Queries are not part of the snapshot |
| New seed row | No version bump for new installs, but existing installs only get the row through a migration step. Treat it as a schema change |

## Procedure

1. **Edit `lib/core/database/schema.drift`.** Update the "version N" comment at the top.

2. **Bump `schemaVersion`** in `lib/core/database/app_database.dart` (for example from 1 to 2).

3. **Add the `onUpgrade` step.** One `if (from < N)` block per version, in ascending order, so a user can jump several versions at once:

   ```dart
   onUpgrade: (m, from, to) async {
     if (from > to) { /* existing newer-schema check */ }
     if (from < 2) {
       await m.addColumn(transactions, transactions.someNewColumn);
     }
   },
   ```

   Use the Drift `Migrator` (`m.addColumn`, `m.createTable`, `m.createIndex`, `m.alterTable(TableMigration(...))` ...) or `customStatement` for data fixes.

4. **Regenerate the Drift code:**

   ```sh
   dart run build_runner build
   ```

5. **Dump the new schema snapshot.** This writes `drift_schemas/drift_schema_v2.json` and leaves the older snapshots untouched:

   ```sh
   dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/
   ```

6. **Regenerate the test helpers** in `test/generated_migrations/` from all snapshots:

   ```sh
   dart run drift_dev schema generate drift_schemas/ test/generated_migrations/
   ```

7. **Add a migration test** to `test/core/database/migration_test.dart`. The file contains the template. For every older version N:

   ```dart
   test('upgrade from vN', () async {
     final schema = await verifier.schemaAt(N);
     // insert rows with schema.rawDatabase to prove data survives
     final db = AppDatabase(schema.newConnection());
     await verifier.migrateAndValidate(db, 2);
     await db.close();
   });
   ```

   Also update the existing "matches the v1 snapshot" test so that it validates the current version.

8. **Update `_schemaVersion`** in `lib/features/backup/data/backup_service.dart` to the new number. The restore code uses it to reject backups made by a newer app. A test (`schema version constant matches the database` in `test/features/backup_service_test.dart`) fails if you forget.

9. **Update the docs:** [schema.md](schema.md), [erd.md](erd.md), [queries.md](queries.md) if queries changed, and `CHANGELOG.md`.

10. **Run everything:** `dart format .`, `flutter analyze --fatal-infos`, `flutter test`.

Commit the snapshot JSON, the generated files and the code together.

## Rules

- **Never edit a released migration step.** Users who already ran it would end up with a different schema than users who run the edited one. Fix mistakes with a new version.
- **Never edit an old snapshot** in `drift_schemas/`. A snapshot is the frozen truth of that version.
- **Never rename or remove an icon key** in `CategoryIcons`. Stored rows refer to them. Unknown keys fall back to a generic icon, so adding keys is safe.
- **Never rename seed ids** (`acc_cash`, `cat_other` ...). Existing databases and backups contain them.
- **Never reuse or lower a schema version.**
- **Backups from newer schemas are rejected.** `BackupService.restore` compares the `schemaVersion` in the backup header with `_schemaVersion` and fails with `BackupFailureReason.newerSchema` before touching any data. Backups from *older* schemas are accepted: after the file swap, `DatabaseOpener.open` runs the normal `onUpgrade` path.
- **A database from a newer app version is not opened.** `onUpgrade` throws `StorageFailure(newerSchema)` when `from > to`, which leads to the startup-error screen. Nothing is deleted.
- **Keep migrations data-preserving.** If a column must become `NOT NULL`, give existing rows a value in the same step.
- **Do not put app logic in migrations.** Use SQL or the migrator; repositories may have changed by the time an old migration runs.

## What the current tests guard

| Test | File | Protects against |
|---|---|---|
| The snapshot for the current schema version exists | `test/core/database/migration_test.dart` | Bumping `schemaVersion` without dumping a snapshot |
| Schema created by the app matches the current snapshot | same | Editing `schema.drift` without a version bump: the freshly created schema no longer matches the frozen one |
| Upgrade from v1 keeps every row | same | Losing data in the v1 → v2 step |
| Schema version constant matches the database | `test/features/backup_service_test.dart` | Forgetting step 8 |
| Rejects a backup from a newer schema before touching anything | same | Restoring data this build cannot read |
| Seed, constraints, view and index tests | `test/core/database/schema_test.dart` | Accidentally weakening a constraint, trigger, the view or the main index |
| Generated code is up to date | CI step in `.github/workflows/ci.yml` | Committing `schema.drift` without the regenerated `*.g.dart` |

Version 2 was the first real migration. It only adds tables, nullable or defaulted columns and indexes, so no existing row needed rewriting.
