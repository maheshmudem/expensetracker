// Guards the database schema against accidental changes.
//
// `drift_schemas/drift_schema_vN.json` is the frozen schema of version N.
// This test fails when `schema.drift` no longer matches the snapshot of the
// current `schemaVersion`: either the change was unintended, or it needs a
// version bump, a migration step and a new snapshot
// (see docs/database/migrations.md).
import 'package:drift_dev/api/migrations_native.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../generated_migrations/schema.dart';
import '../../helpers/test_database.dart';

void main() {
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('the snapshot for the current schema version exists', () async {
    final db = newTestDatabase();
    expect(GeneratedHelper.versions, contains(db.schemaVersion));
    await db.close();
  });

  test('schema created by the app matches the v1 snapshot', () async {
    final connection = await verifier.startAt(1);
    final db = AppDatabase(connection);
    await verifier.migrateAndValidate(db, 1);
    await db.close();
  });

  // When schemaVersion becomes 2, add for every older version N:
  //
  //   test('upgrade from vN', () async {
  //     final schema = await verifier.schemaAt(N);
  //     // insert rows with schema.rawDatabase to prove data survives
  //     final db = AppDatabase(schema.newConnection());
  //     await verifier.migrateAndValidate(db, 2);
  //     await db.close();
  //   });
}
