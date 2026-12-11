import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/common.dart' show SqliteException;

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = newTestDatabase());
  tearDown(() => db.close());

  Future<void> insertTx({
    String id = 't1',
    String type = 'expense',
    int amount = 100,
    String account = 'acc_cash',
    String? transferTo,
    String? category = 'cat_food',
    String date = '2026-07-26',
  }) {
    return db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            id: id,
            type: type,
            amountMinor: amount,
            accountId: account,
            transferAccountId: Value(transferTo),
            categoryId: Value(category),
            localDate: date,
            occurredAt: 0,
            createdAt: 0,
            updatedAt: 0,
          ),
        );
  }

  final throwsSqlite = throwsA(isA<SqliteException>());

  group('seed', () {
    test('creates single-row tables, accounts and categories', () async {
      await withClock(testClock, () async {
        final settings = await db.select(db.appSettings).getSingle();
        expect(settings.currencyCode, 'USD');
        expect(settings.onboardingSeen, isFalse);

        final meta = await db.select(db.appMeta).getSingle();
        expect(meta.createdSchemaVersion, db.schemaVersion);
        expect(meta.installId, isNotEmpty);

        expect((await db.select(db.authSession).getSingle()).isSignedIn, false);
        expect(await db.select(db.userAccount).get(), isEmpty);

        final accounts = await db.select(db.accounts).get();
        expect(accounts.map((a) => a.id), [
          'acc_cash',
          'acc_savings',
          'acc_invest',
        ]);
        expect(accounts.where((a) => a.isDefault).single.id, 'acc_cash');
        expect(accounts.first.openingDate, '2026-07-26');

        final categories = await db.select(db.categories).get();
        expect(categories.where((c) => c.kind == 'expense'), hasLength(8));
        expect(categories.where((c) => c.kind == 'income'), hasLength(5));
        expect(categories.where((c) => c.isSystem).map((c) => c.id), [
          'cat_other',
          'cat_other_income',
        ]);
        expect(await db.select(db.transactions).get(), isEmpty);
        expect(await db.select(db.budgets).get(), isEmpty);
      });
    });
  });

  group('constraints', () {
    test('single-row tables reject a second row', () async {
      await expectLater(
        db
            .into(db.appSettings)
            .insert(
              AppSettingsCompanion.insert(id: const Value(2), updatedAt: 0),
            ),
        throwsSqlite,
      );
    });

    test('amount must be positive', () async {
      await expectLater(insertTx(amount: 0), throwsSqlite);
      await expectLater(insertTx(amount: -5), throwsSqlite);
    });

    test('date must look like YYYY-MM-DD', () async {
      await expectLater(insertTx(date: '26/07/2026'), throwsSqlite);
    });

    test('expense and income need a category', () async {
      await expectLater(insertTx(category: null), throwsSqlite);
    });

    test('transfer needs a different target account and no category', () async {
      await expectLater(
        insertTx(type: 'transfer', category: null),
        throwsSqlite,
      );
      await expectLater(
        insertTx(type: 'transfer', category: null, transferTo: 'acc_cash'),
        throwsSqlite,
      );
      await expectLater(
        insertTx(type: 'transfer', transferTo: 'acc_savings'),
        throwsSqlite,
      );
      await insertTx(
        type: 'transfer',
        category: null,
        transferTo: 'acc_savings',
      );
    });

    test('category kind must match transaction type', () async {
      await expectLater(insertTx(category: 'cat_salary'), throwsSqlite);
      await expectLater(insertTx(type: 'income'), throwsSqlite);
      await insertTx();
      await expectLater(
        (db.update(db.transactions)..where((t) => t.id.equals('t1'))).write(
          const TransactionsCompanion(categoryId: Value('cat_salary')),
        ),
        throwsSqlite,
      );
    });

    test('foreign keys reject unknown and protect used rows', () async {
      await expectLater(insertTx(account: 'nope'), throwsSqlite);
      await expectLater(insertTx(category: 'nope'), throwsSqlite);
      await insertTx();
      await expectLater(
        (db.delete(db.categories)..where((c) => c.id.equals('cat_food'))).go(),
        throwsSqlite,
      );
      await expectLater(
        (db.delete(db.accounts)..where((a) => a.id.equals('acc_cash'))).go(),
        throwsSqlite,
      );
    });

    test('only one default account and unique names', () async {
      await expectLater(
        (db.update(db.accounts)..where((a) => a.id.equals('acc_savings')))
            .write(const AccountsCompanion(isDefault: Value(true))),
        throwsSqlite,
      );
      await expectLater(
        db
            .into(db.accounts)
            .insert(
              AccountsCompanion.insert(
                id: 'x',
                name: 'cash',
                type: 'cash',
                openingDate: '2026-07-26',
                createdAt: 0,
                updatedAt: 0,
              ),
            ),
        throwsSqlite,
        reason: 'names are unique ignoring case',
      );
    });

    test('one budget row per category and month', () async {
      Future<void> budget(String id) => db
          .into(db.budgets)
          .insert(
            BudgetsCompanion.insert(
              id: id,
              categoryId: 'cat_food',
              effectiveFrom: '2026-07',
              limitMinor: 100,
              createdAt: 0,
              updatedAt: 0,
            ),
          );
      await budget('b1');
      await expectLater(budget('b2'), throwsSqlite);
    });
  });

  group('account_movements view', () {
    test('signs income, expense and both sides of a transfer', () async {
      await insertTx(id: 'e', amount: 300);
      await insertTx(
        id: 'i',
        type: 'income',
        amount: 1000,
        category: 'cat_salary',
      );
      await insertTx(
        id: 'x',
        type: 'transfer',
        amount: 200,
        category: null,
        transferTo: 'acc_savings',
      );

      final balances = {
        for (final row in await db.accountBalances().get())
          row.a.id: row.balanceMinor,
      };
      expect(balances['acc_cash'], 1000 - 300 - 200);
      expect(balances['acc_savings'], 200);
      expect(balances['acc_invest'], 0);
    });

    test('ignores soft-deleted transactions', () async {
      await insertTx(amount: 300);
      await (db.update(db.transactions)..where((t) => t.id.equals('t1'))).write(
        const TransactionsCompanion(deletedAt: Value(1)),
      );
      final cash = (await db.accountBalances().get()).first;
      expect(cash.balanceMinor, 0);
    });
  });

  test('date-ordered listing uses the partial index', () async {
    final plan = await db
        .customSelect(
          'EXPLAIN QUERY PLAN SELECT id FROM transactions '
          'WHERE deleted_at IS NULL '
          'ORDER BY local_date DESC, occurred_at DESC, id DESC LIMIT 50',
        )
        .get();
    final detail = plan.map((row) => row.read<String>('detail')).join(' ');
    expect(detail, contains('tx_by_date'));
  });
}
