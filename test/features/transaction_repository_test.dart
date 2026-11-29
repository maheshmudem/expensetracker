import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late DriftTransactionRepository repo;

  setUp(() {
    db = newTestDatabase();
    repo = DriftTransactionRepository(db);
  });
  tearDown(() => db.close());

  Future<T> atTestNow<T>(Future<T> Function() body) =>
      withClock(testClock, body);

  test('create stores the entry and returns joined names', () async {
    await atTestNow(() async {
      final result = await repo.create(
        expense(7342, merchant: '  Whole Foods  ', note: ''),
      );
      final entry = (await repo.getById(result.valueOrNull!))!;

      expect(entry.type, TransactionType.expense);
      expect(entry.amountMinor, 7342);
      expect(entry.signedMinor, -7342);
      expect(entry.merchant, 'Whole Foods', reason: 'trimmed');
      expect(entry.note, isNull, reason: 'empty text is stored as null');
      expect(entry.categoryName, 'Food & Dining');
      expect(entry.accountName, 'Cash');
      expect(entry.localDate, '2026-07-26');
      expect(entry.occurredAt, testNow);
      expect(entry.title, 'Whole Foods');
    });
  });

  test('validation failures are returned, not thrown', () async {
    await atTestNow(() async {
      Future<Failure?> failureOf(TransactionDraft draft) async =>
          (await repo.create(draft)).failureOrNull;

      expect(await failureOf(expense(0)), isA<ValidationFailure>());
      expect(
        await failureOf(expense(100, at: testNow.add(const Duration(days: 1)))),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'date'),
      );
      expect(
        await failureOf(transfer(100, to: 'acc_cash')),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'account'),
      );
      expect(
        await failureOf(expense(100, merchant: 'x' * 81)),
        isA<ValidationFailure>(),
      );
      // Income category on an expense is caught by the database trigger.
      expect(
        await failureOf(expense(100, categoryId: 'cat_salary')),
        isA<ValidationFailure>().having((f) => f.field, 'field', 'category'),
      );
      expect(await db.select(db.transactions).get(), isEmpty);
    });
  });

  test('later today is allowed, tomorrow is not', () async {
    await atTestNow(() async {
      final lateToday = DateTime(2026, 7, 26, 23, 59);
      expect((await repo.create(expense(100, at: lateToday))).isOk, isTrue);
      final tomorrow = DateTime(2026, 7, 27);
      expect((await repo.create(expense(100, at: tomorrow))).isOk, isFalse);
    });
  });

  test(
    'update changes fields and can turn an expense into a transfer',
    () async {
      await atTestNow(() async {
        final id = (await repo.create(expense(500))).valueOrNull!;
        expect((await repo.update(id, transfer(900))).isOk, isTrue);

        final entry = (await repo.getById(id))!;
        expect(entry.type, TransactionType.transfer);
        expect(entry.amountMinor, 900);
        expect(entry.categoryId, isNull);
        expect(entry.transferAccountName, 'Savings');
        expect(entry.title, 'Cash → Savings');

        expect(
          (await repo.update('missing', expense(1))).failureOrNull,
          isA<NotFoundFailure>(),
        );
      });
    },
  );

  test('delete hides, restore brings back, purge removes old ones', () async {
    await atTestNow(() async {
      final id = (await repo.create(expense(500))).valueOrNull!;

      expect((await repo.delete(id)).isOk, isTrue);
      expect(await repo.getById(id), isNull);
      expect(await repo.watch().first, isEmpty);

      expect((await repo.restore(id)).isOk, isTrue);
      expect(await repo.watch().first, hasLength(1));

      await repo.delete(id);
      expect(await repo.purgeDeleted(const Duration(days: 30)), 0);
    });
    // 31 days later the soft-deleted row is purged for good.
    await withClock(
      Clock.fixed(testNow.add(const Duration(days: 31))),
      () async {
        expect(await repo.purgeDeleted(const Duration(days: 30)), 1);
        expect(await db.select(db.transactions).get(), isEmpty);
      },
    );
  });

  group('watch', () {
    setUp(() async {
      await atTestNow(() async {
        await repo.create(
          expense(100, merchant: 'Corner Cafe', at: DateTime(2026, 7, 26, 9)),
        );
        await repo.create(
          expense(
            200,
            categoryId: 'cat_transport',
            merchant: 'Uber',
            note: '50% off promo',
            at: DateTime(2026, 7, 25, 18),
          ),
        );
        await repo.create(
          income(300000, merchant: 'Salary', at: DateTime(2026, 7, 24, 8)),
        );
        await repo.create(transfer(5000, at: DateTime(2026, 6, 30, 12)));
      });
    });

    Future<List<String>> titles(
      TransactionFilter filter, {
      int limit = 50,
    }) async => (await repo.watch(filter: filter, limit: limit).first)
        .map((e) => e.title)
        .toList();

    test('orders newest first and honours the limit', () async {
      expect(await titles(const TransactionFilter()), [
        'Corner Cafe',
        'Uber',
        'Salary',
        'Cash → Savings',
      ]);
      expect(await titles(const TransactionFilter(), limit: 2), [
        'Corner Cafe',
        'Uber',
      ]);
    });

    test('filters by type, category, account and date range', () async {
      expect(
        await titles(const TransactionFilter(type: TransactionType.income)),
        ['Salary'],
      );
      expect(
        await titles(const TransactionFilter(categoryId: 'cat_transport')),
        ['Uber'],
      );
      expect(
        await titles(const TransactionFilter(accountId: 'acc_savings')),
        ['Cash → Savings'],
        reason: 'matches the receiving side of a transfer',
      );
      expect(
        await titles(
          const TransactionFilter(fromDate: '2026-07-25', toDate: '2026-07-25'),
        ),
        ['Uber'],
      );
    });

    test('searches merchant, note and category, case-insensitively', () async {
      expect(await titles(const TransactionFilter(query: 'cafe')), [
        'Corner Cafe',
      ]);
      expect(await titles(const TransactionFilter(query: 'promo')), ['Uber']);
      expect(await titles(const TransactionFilter(query: 'dining')), [
        'Corner Cafe',
      ]);
    });

    test('treats % and _ in the query as literal characters', () async {
      expect(await titles(const TransactionFilter(query: '50%')), ['Uber']);
      expect(await titles(const TransactionFilter(query: '%')), ['Uber']);
      expect(await titles(const TransactionFilter(query: '_')), isEmpty);
    });

    test('emits again when data changes', () async {
      final stream = repo.watch();
      final expectation = expectLater(
        stream.map((list) => list.length),
        emitsInOrder([4, 5]),
      );
      await pumpEventQueue();
      await atTestNow(() => repo.create(expense(1)));
      await expectation;
    });
  });

  test('TransactionFilter copyWith and equality', () {
    const filter = TransactionFilter(query: 'a', type: TransactionType.expense);
    expect(filter.hasFilters, isTrue);
    expect(filter.copyWith(clearType: true).hasFilters, isFalse);
    expect(filter.copyWith(query: 'a'), filter);
    expect(filter.copyWith(query: 'b'), isNot(filter));
    expect(filter.copyWith(query: 'a').hashCode, filter.hashCode);
  });
}
