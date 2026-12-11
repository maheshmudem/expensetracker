import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/transactions_screen/transactions_screen.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

Finder _inScreen(Finder matching) =>
    find.descendant(of: find.byType(TransactionsScreen), matching: matching);

Future<void> _openTransactions(WidgetTester tester) async {
  expect(find.byType(HomeScreen), findsOneWidget);
  await act(tester, () => tester.tap(find.byTooltip('Search transactions')));
  expect(find.byType(TransactionsScreen), findsOneWidget);
}

Future<List<String>> _seed(AppDatabase db, List<TransactionDraft> drafts) {
  return withClock(testClock, () async {
    final repo = DriftTransactionRepository(db);
    final ids = <String>[];
    for (final draft in drafts) {
      final res = await repo.create(draft);
      expect(res.isOk, isTrue, reason: '${res.failureOrNull}');
      ids.add(res.valueOrNull!);
    }
    return ids;
  });
}

void main() {
  testWidgets(
    'calendar view toggles, navigates months, highlights heat map and shows day list',
    (tester) async {
      final db = await signedInDatabase();
      await _seed(db, [
        expense(9000, merchant: 'Today Dinner'),
        expense(3000, at: DateTime(2026, 7, 24, 11), merchant: 'Friday Coffee'),
        income(
          150000,
          at: DateTime(2026, 7, 24, 9),
          merchant: 'Client Invoice',
        ),
        expense(4500, at: DateTime(2026, 6, 15, 14), merchant: 'June Bookshop'),
      ]);
      await pumpApp(tester, db);
      await _openTransactions(tester);

      // Toggle to Calendar view.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('transactions_view_calendar'))),
      );
      expect(
        find.byKey(const Key('transactions_calendar_view')),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('calendar_month_label'))).data,
        'July 2026',
      );

      // Today (2026-07-26) is initially selected and displays Today Dinner.
      expect(_inScreen(find.text('Today Dinner')), findsOneWidget);

      // Expense days carry a heat-map fill; zero-expense days do not.
      final highSpendCell = tester.widget<Container>(
        find.byKey(const Key('calendar_day_2026-07-26')),
      );
      final highDecoration = highSpendCell.decoration! as BoxDecoration;
      expect(highDecoration.color, isNotNull);

      final zeroSpendCell = tester.widget<Container>(
        find.byKey(const Key('calendar_day_2026-07-10')),
      );
      final zeroDecoration = zeroSpendCell.decoration! as BoxDecoration;
      expect(zeroDecoration.color, isNull);

      // Income day displays the green income dot.
      expect(
        find.byKey(const Key('calendar_income_dot_2026-07-24')),
        findsOneWidget,
      );

      // Tapping Jul 24 displays its transactions and totals.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('calendar_day_2026-07-24'))),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('calendar_selected_day_label')))
            .data,
        'Fri, Jul 24',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('calendar_selected_day_totals')))
            .data,
        r'+$1,500.00 · -$30.00',
      );
      expect(_inScreen(find.text('Friday Coffee')), findsOneWidget);
      expect(_inScreen(find.text('Client Invoice')), findsOneWidget);
      expect(_inScreen(find.text('Today Dinner')), findsNothing);

      // Tapping a day transaction opens the edit screen.
      await tester.ensureVisible(_inScreen(find.text('Friday Coffee')));
      await tester.pump();
      await act(
        tester,
        () => tester.tap(_inScreen(find.text('Friday Coffee'))),
      );
      expect(find.byType(AddExpenseScreen), findsOneWidget);
      expect(find.text('Edit Transaction'), findsOneWidget);
      await act(tester, () => tester.tap(find.byTooltip('Back')));
      expect(find.byType(TransactionsScreen), findsOneWidget);

      // Navigate to previous month (June 2026) and tap June 15.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('calendar_prev_month'))),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('calendar_month_label'))).data,
        'June 2026',
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('calendar_day_2026-06-15'))),
      );
      expect(_inScreen(find.text('June Bookshop')), findsOneWidget);

      // Navigate forward back to July 2026 and switch back to List view.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('calendar_next_month'))),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('calendar_month_label'))).data,
        'July 2026',
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('transactions_view_list'))),
      );
      expect(find.byKey(const Key('transactions_list')), findsOneWidget);

      await disposeApp(tester, db);
    },
  );

  testWidgets('tag filter in list view filters transactions and clears', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final ids = await _seed(db, [
      expense(4500, merchant: 'Airport Taxi'),
      expense(1200, merchant: 'Local Cafe'),
    ]);
    late String workTagId;
    await withClock(testClock, () async {
      final tagRepo = DriftTagRepository(db);
      workTagId = (await tagRepo.create(
        name: 'Work',
        colorArgb: 0xFF1565C0,
      )).valueOrNull!;
      await tagRepo.setTagsFor(ids.first, [workTagId]);
    });
    await pumpApp(tester, db);
    await _openTransactions(tester);

    expect(_inScreen(find.byType(TransactionTile)), findsNWidgets(2));

    final tagChip = find.byKey(const Key('tag_chip'));
    await tester.ensureVisible(tagChip);
    await tester.pump();
    await act(tester, () => tester.tap(tagChip));
    await act(
      tester,
      () => tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Work'),
        ),
      ),
    );

    expect(_inScreen(find.byType(TransactionTile)), findsOneWidget);
    expect(_inScreen(find.text('Airport Taxi')), findsOneWidget);
    expect(_inScreen(find.text('Local Cafe')), findsNothing);
    expect(find.byKey(const Key('clear_filters')), findsOneWidget);
    expect(
      ProviderScope.containerOf(
        tester.element(find.byType(TransactionsScreen)),
      ).read(transactionFilterProvider).tagId,
      workTagId,
    );

    await act(tester, () => tester.tap(find.byKey(const Key('clear_filters'))));
    expect(_inScreen(find.byType(TransactionTile)), findsNWidgets(2));

    await disposeApp(tester, db);
  });
}
