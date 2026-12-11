// Guards the database schema against accidental changes.
//
// `drift_schemas/drift_schema_vN.json` is the frozen schema of version N.
// This test fails when `schema.drift` no longer matches the snapshot of the
// current `schemaVersion`: either the change was unintended, or it needs a
// version bump, a migration step and a new snapshot
// (see docs/database/migrations.md).
import 'package:drift/drift.dart' show Variable;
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

  test('schema created by the app matches the v2 snapshot', () async {
    final connection = await verifier.startAt(2);
    final db = AppDatabase(connection);
    await verifier.migrateAndValidate(db, 2);
    await db.close();
  });

  test('upgrade from v1 keeps every row and enables the new tables', () async {
    final schema = await verifier.schemaAt(1);
    final raw = schema.rawDatabase
      ..execute('PRAGMA foreign_keys = ON;')
      ..execute(
        "INSERT INTO app_meta (id, install_id, created_at, created_schema_version) "
        "VALUES (1, 'install', 100, 1);",
      )
      ..execute(
        'INSERT INTO app_settings (id, currency_code, onboarding_seen, '
        'biometric_enabled, auto_lock_seconds, updated_at) '
        "VALUES (1, 'EUR', 1, 1, 30, 100);",
      )
      ..execute(
        'INSERT INTO user_account (id, display_name, email, password_hash, '
        'password_changed_at, created_at, updated_at) '
        "VALUES (1, 'Alex', 'alex@example.com', 'hash', 100, 100, 100);",
      )
      ..execute('INSERT INTO auth_session (id, is_signed_in) VALUES (1, 1);')
      ..execute(
        'INSERT INTO accounts (id, name, type, opening_balance_minor, '
        'opening_date, is_default, created_at, updated_at) '
        "VALUES ('acc_cash', 'Cash', 'cash', 5000, '2026-07-01', 1, 100, 100);",
      )
      ..execute(
        'INSERT INTO categories (id, kind, name, icon_key, color_argb, '
        'created_at, updated_at) '
        "VALUES ('cat_food', 'expense', 'Food', 'restaurant', 1, 100, 100);",
      )
      ..execute(
        'INSERT INTO transactions (id, type, amount_minor, account_id, '
        'category_id, local_date, occurred_at, created_at, updated_at) '
        "VALUES ('t1', 'expense', 1250, 'acc_cash', 'cat_food', '2026-07-20', "
        '100, 100, 100);',
      )
      ..execute(
        'INSERT INTO budgets (id, category_id, effective_from, limit_minor, '
        'created_at, updated_at) '
        "VALUES ('b1', 'cat_food', '2026-07', 40000, 100, 100);",
      );
    expect(raw, isNotNull);

    final db = AppDatabase(schema.newConnection());
    await verifier.migrateAndValidate(db, 2);

    final settings = await db.select(db.appSettings).getSingle();
    expect(settings.currencyCode, 'EUR');
    expect(settings.autoLockSeconds, 30);
    expect(settings.appLockEnabled, isTrue, reason: 'copied from biometric');
    expect(settings.themeMode, 'system');
    expect(settings.hideAmounts, isFalse);
    expect(settings.quickBallEnabled, isTrue);
    expect(settings.backupReminderDays, 30);

    final user = await db.select(db.userAccount).getSingle();
    expect(user.email, 'alex@example.com');
    expect(user.pinHash, isNull);

    final tx = await db.select(db.transactions).getSingle();
    expect(tx.amountMinor, 1250);
    expect(tx.recurringId, isNull);
    expect(await db.select(db.budgets).get(), hasLength(1));

    final balance = await db.accountBalances().getSingle();
    expect(balance.balanceMinor, 5000 - 1250);

    // The new tables accept rows and keep their constraints.
    await db.customStatement(
      'INSERT INTO tags (id, name, color_argb, created_at) '
      "VALUES ('tag1', 'Work', 1, 100)",
    );
    await db.customStatement(
      "INSERT INTO transaction_tags (transaction_id, tag_id) VALUES ('t1', 'tag1')",
    );
    final tagged = await db
        .customSelect(
          'SELECT COUNT(*) AS c FROM transaction_tags WHERE tag_id = ?',
          variables: [Variable.withString('tag1')],
        )
        .getSingle();
    expect(tagged.read<int>('c'), 1);
    await db.close();
  });
}
