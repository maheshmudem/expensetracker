import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Variable;
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/features/attachments/data/drift_attachment_repository.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/transactions_screen/transactions_screen.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

/// Finds [matching] inside the history screen only (Home stays mounted
/// underneath and may show the same merchants).
Finder inScreen(Finder matching) =>
    find.descendant(of: find.byType(TransactionsScreen), matching: matching);

/// A transaction row with this title.
Finder row(String title) => inScreen(
  find.ancestor(of: find.text(title), matching: find.byType(TransactionTile)),
);

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// Taps a keyed control, scrolling the filter bar to it when needed.
Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
}

ProviderContainer containerOf(WidgetTester tester, Type screen) =>
    ProviderScope.containerOf(tester.element(find.byType(screen)));

/// Saves [drafts] with the test clock and returns their ids in order.
Future<List<String>> seed(AppDatabase db, List<TransactionDraft> drafts) {
  return withClock(testClock, () async {
    final repository = DriftTransactionRepository(db);
    final ids = <String>[];
    for (final draft in drafts) {
      final result = await repository.create(draft);
      expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
      ids.add(result.valueOrNull!);
    }
    return ids;
  });
}

/// Opens the history from Home: through the search icon when Home already
/// wires it, otherwise through the router.
Future<void> openTransactions(WidgetTester tester) async {
  expect(find.byType(HomeScreen), findsOneWidget);
  final search = find.byIcon(Icons.search_rounded);
  if (search.evaluate().isNotEmpty) {
    await act(tester, () => tester.tap(search.first));
  }
  if (find.byType(TransactionsScreen).evaluate().isEmpty) {
    final router = containerOf(tester, HomeScreen).read(routerProvider);
    await act(tester, () async {
      // Completes only when the page is popped again.
      // ignore: unawaited_futures
      router.push(AppRoutes.transactionsScreen);
    });
  }
  expect(find.byType(TransactionsScreen), findsOneWidget);
}

/// Six transactions over four days, see the expectations in the tests.
List<TransactionDraft> sampleData() => [
  expense(7342, merchant: 'Whole Foods', note: 'weekly groceries'),
  expense(
    1875,
    merchant: 'Uber',
    categoryId: 'cat_transport',
    at: DateTime(2026, 7, 26, 9, 5),
  ),
  expense(
    1599,
    merchant: 'Netflix',
    categoryId: 'cat_entertainment',
    at: DateTime(2026, 7, 25, 18, 30),
  ),
  income(320000, merchant: 'Acme Corp', at: DateTime(2026, 7, 25, 9)),
  transfer(5000, at: DateTime(2026, 7, 24, 12)),
  expense(1000, merchant: 'Old Shop', at: DateTime(2025, 12, 31, 10)),
];

void main() {
  testWidgets('empty database shows the empty state', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openTransactions(tester);

    expect(inScreen(find.text('Transactions')), findsOneWidget);
    expect(find.text('No transactions yet'), findsOneWidget);
    expect(textOf(tester, 'transactions_summary'), '0 transactions');
    expect(inScreen(find.byType(TransactionTile)), findsNothing);

    await act(tester, () => tester.tap(find.text('Add transaction')));
    expect(find.byType(TransactionsScreen), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('rows are grouped by day, newest first, with day totals', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, sampleData());
    await pumpApp(tester, db);
    await openTransactions(tester);

    expect(textOf(tester, 'transactions_summary'), '6 transactions');
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));

    // Formatted amounts.
    expect(
      find.descendant(of: row('Whole Foods'), matching: find.text(r'-$73.42')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row('Uber'), matching: find.text(r'-$18.75')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row('Acme Corp'), matching: find.text(r'+$3,200.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: inScreen(find.byType(TransactionTile)),
        matching: find.text(r'$50.00'),
      ),
      findsOneWidget,
      reason: 'transfers carry no sign',
    );

    // Date headers with the net of each day.
    expect(inScreen(find.text('Today')), findsOneWidget);
    expect(inScreen(find.text('Yesterday')), findsOneWidget);
    expect(inScreen(find.text('Fri, Jul 24')), findsOneWidget);
    expect(inScreen(find.text('Wed, Dec 31, 2025')), findsOneWidget);
    expect(textOf(tester, 'day_total_2026-07-26'), r'-$92.17');
    expect(textOf(tester, 'day_total_2026-07-25'), r'+$3,184.01');
    expect(textOf(tester, 'day_total_2026-07-24'), r'$0.00');
    expect(textOf(tester, 'day_total_2025-12-31'), r'-$10.00');

    // Newest first, each row under its own header.
    double y(Finder finder) => tester.getTopLeft(finder).dy;
    final order = [
      y(inScreen(find.text('Today'))),
      y(row('Whole Foods')),
      y(row('Uber')),
      y(inScreen(find.text('Yesterday'))),
      y(row('Netflix')),
      y(row('Acme Corp')),
      y(inScreen(find.text('Fri, Jul 24'))),
      y(inScreen(find.text('Wed, Dec 31, 2025'))),
      y(row('Old Shop')),
    ];
    expect(order, [...order]..sort(), reason: 'top to bottom');

    await disposeApp(tester, db);
  });

  testWidgets('search narrows the list after the debounce', (tester) async {
    final db = await signedInDatabase();
    await seed(db, sampleData());
    await pumpApp(tester, db);
    await openTransactions(tester);
    final field = inScreen(find.byType(TextField));

    // Merchant match; nothing happens before the debounce has elapsed.
    await tester.enterText(field, 'whole');
    await tester.pump(const Duration(milliseconds: 100));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));
    await settle(tester);
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(row('Whole Foods'), findsOneWidget);
    expect(
      textOf(tester, 'transactions_summary'),
      r'1 transaction · Income $0.00 · Expenses $73.42',
    );

    // Category-name match ("Transport" is not in any merchant or note).
    await tester.enterText(field, 'transp');
    await settle(tester);
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(row('Uber'), findsOneWidget);

    // Note match.
    await tester.enterText(field, 'groceries');
    await settle(tester);
    expect(row('Whole Foods'), findsOneWidget);

    // No match, then "Clear filters" restores everything.
    await tester.enterText(field, 'zzz');
    await settle(tester);
    expect(find.text('No transactions match'), findsOneWidget);
    expect(inScreen(find.byType(TransactionTile)), findsNothing);
    await act(tester, () => tester.tap(find.text('Clear filters')));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);

    // The x button clears the search as well.
    await tester.enterText(field, 'netflix');
    await settle(tester);
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    await act(tester, () => tester.tap(find.byTooltip('Clear search')));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));
    expect(textOf(tester, 'transactions_summary'), '6 transactions');

    await disposeApp(tester, db);
  });

  testWidgets('type chips filter and Clear restores the full list', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, sampleData());
    await pumpApp(tester, db);
    await openTransactions(tester);
    expect(find.byKey(const Key('clear_filters')), findsNothing);

    await act(tester, () => tapKey(tester, 'type_chip_income'));
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(row('Acme Corp'), findsOneWidget);
    expect(
      textOf(tester, 'transactions_summary'),
      r'1 transaction · Income $3,200.00 · Expenses $0.00',
    );

    await act(tester, () => tapKey(tester, 'type_chip_expense'));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(4));
    expect(row('Acme Corp'), findsNothing);
    expect(
      textOf(tester, 'transactions_summary'),
      r'4 transactions · Income $0.00 · Expenses $118.16',
    );

    await act(tester, () => tapKey(tester, 'type_chip_transfer'));
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(inScreen(find.text('Fri, Jul 24')), findsOneWidget);

    await act(tester, () => tapKey(tester, 'clear_filters'));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));
    expect(find.byKey(const Key('clear_filters')), findsNothing);
    expect(
      containerOf(tester, TransactionsScreen).read(transactionFilterProvider),
      const TransactionFilter(),
    );

    await disposeApp(tester, db);
  });

  testWidgets('category, account and date sheets filter the list', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, sampleData());
    await pumpApp(tester, db);
    await openTransactions(tester);

    await act(tester, () => tapKey(tester, 'category_chip'));
    await act(tester, () => tester.tap(find.text('Transport').last));
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(row('Uber'), findsOneWidget);
    await act(tester, () => tapKey(tester, 'clear_filters'));

    await act(tester, () => tapKey(tester, 'date_chip'));
    await act(tester, () => tester.tap(find.text('This month')));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(5));
    expect(row('Old Shop'), findsNothing);
    expect(
      containerOf(tester, TransactionsScreen).read(transactionFilterProvider),
      const TransactionFilter(fromDate: '2026-07-01', toDate: '2026-07-31'),
    );

    await act(tester, () => tapKey(tester, 'date_chip'));
    await act(tester, () => tester.tap(find.text('Last 30 days')));
    expect(
      containerOf(tester, TransactionsScreen).read(transactionFilterProvider),
      const TransactionFilter(fromDate: '2026-06-27', toDate: '2026-07-26'),
    );

    await act(tester, () => tapKey(tester, 'date_chip'));
    await act(tester, () => tester.tap(find.text('Last month')));
    expect(find.text('No transactions match'), findsOneWidget);
    expect(
      containerOf(tester, TransactionsScreen).read(transactionFilterProvider),
      const TransactionFilter(fromDate: '2026-06-01', toDate: '2026-06-30'),
    );
    await act(tester, () => tapKey(tester, 'clear_filters'));

    // Only the transfer touches the savings account.
    await act(tester, () => tapKey(tester, 'account_chip'));
    await act(tester, () => tester.tap(find.text('All accounts')));
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));
    await act(tester, () => tapKey(tester, 'account_chip'));
    await act(tester, () => tester.tap(find.text('Savings').last));
    expect(inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(row('Cash → Savings'), findsOneWidget);
    expect(
      containerOf(tester, TransactionsScreen).read(transactionFilterProvider),
      const TransactionFilter(accountId: 'acc_savings'),
    );
    expect(find.byKey(const Key('clear_filters')), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('swipe deletes softly and Undo restores', (tester) async {
    final db = await signedInDatabase();
    final ids = await seed(db, sampleData());
    final repository = DriftTransactionRepository(db);
    await pumpApp(tester, db);
    await openTransactions(tester);

    await act(
      tester,
      () => tester.drag(row('Whole Foods'), const Offset(-600, 0)),
    );
    expect(row('Whole Foods'), findsNothing);
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(5));
    expect(find.text('Transaction deleted'), findsOneWidget);
    expect(await repository.getById(ids.first), isNull);
    expect(textOf(tester, 'day_total_2026-07-26'), r'-$18.75');
    expect(textOf(tester, 'transactions_summary'), '5 transactions');
    final deletedAt = await db
        .customSelect(
          'SELECT deleted_at FROM transactions WHERE id = ?',
          variables: [Variable<String>(ids.first)],
        )
        .getSingle();
    expect(deletedAt.data['deleted_at'], isNotNull, reason: 'soft delete');

    await act(tester, () => tester.tap(find.text('Undo')));
    expect(row('Whole Foods'), findsOneWidget);
    expect(inScreen(find.byType(TransactionTile)), findsNWidgets(6));
    expect(await repository.getById(ids.first), isNotNull);
    expect(textOf(tester, 'day_total_2026-07-26'), r'-$92.17');

    await disposeApp(tester, db);
  });

  testWidgets('loads 50 rows first and the rest when scrolled to the end', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, [
      for (var i = 0; i < 60; i++)
        expense(
          100 + i,
          merchant: 'Shop ${i.toString().padLeft(2, '0')}',
          at: testNow.subtract(Duration(days: i)),
        ),
    ]);
    await pumpApp(tester, db);
    await openTransactions(tester);
    final container = containerOf(tester, TransactionsScreen);

    expect(container.read(transactionPageSizeProvider), 50);
    expect(container.read(transactionListProvider).value, hasLength(50));
    expect(textOf(tester, 'transactions_summary'), '50+ transactions');
    expect(row('Shop 00'), findsOneWidget);

    final list = find.descendant(
      of: find.byKey(const Key('transactions_list')),
      matching: find.byType(Scrollable),
    );
    await act(
      tester,
      () => tester.scrollUntilVisible(
        find.text('Shop 59'),
        600,
        scrollable: list,
        maxScrolls: 200,
      ),
    );

    expect(row('Shop 59'), findsOneWidget);
    expect(container.read(transactionPageSizeProvider), 100);
    expect(container.read(transactionListProvider).value, hasLength(60));
    expect(textOf(tester, 'transactions_summary'), '60 transactions');

    await disposeApp(tester, db);
  });

  testWidgets('swipe right opens edit without deleting the transaction', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final ids = await seed(db, [expense(7342, merchant: 'Whole Foods')]);
    final repository = DriftTransactionRepository(db);
    await pumpApp(tester, db);
    await openTransactions(tester);

    await act(
      tester,
      () => tester.drag(row('Whole Foods'), const Offset(600, 0)),
    );
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(find.text('Edit Transaction'), findsOneWidget);

    await act(tester, () => tester.tap(find.byTooltip('Back')));
    expect(find.byType(TransactionsScreen), findsOneWidget);
    expect(row('Whole Foods'), findsOneWidget);
    expect(await repository.getById(ids.first), isNotNull);

    await disposeApp(tester, db);
  });

  testWidgets(
    'tile displays tag pills (+N overflow), receipt and recurring badges',
    (tester) async {
      final db = await signedInDatabase();
      await withClock(testClock, () async {
        final recurringRepo = DriftRecurringRepository(db);
        await recurringRepo.create(
          recurringExpense(
            1599,
            startDate: '2026-07-26',
            merchant: 'Cloud Suite',
            categoryId: 'cat_bills',
          ),
        );
        await recurringRepo.materializeDue('2026-07-26');
        final tx = (await db.select(db.transactions).get()).single;

        final tagRepo = DriftTagRepository(db);
        final tagIds = <String>[];
        for (final name in ['Alpha', 'Beta', 'Gamma', 'Delta']) {
          tagIds.add(
            (await tagRepo.create(
              name: name,
              colorArgb: 0xFF1565C0,
            )).valueOrNull!,
          );
        }
        await tagRepo.setTagsFor(tx.id, tagIds);
        await DriftAttachmentRepository(db).add(
          tx.id,
          Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]),
          'image/png',
        );
      });
      await pumpApp(tester, db);
      await openTransactions(tester);

      final tile = row('Cloud Suite');
      expect(tile, findsOneWidget);
      expect(
        find.descendant(
          of: tile,
          matching: find.byIcon(Icons.attach_file_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.byIcon(Icons.repeat_rounded)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('Alpha')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('Beta')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('Delta')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text('+1')),
        findsOneWidget,
      );

      await disposeApp(tester, db);
    },
  );
}
