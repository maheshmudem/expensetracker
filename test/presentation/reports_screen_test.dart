import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/reports_screen/reports_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

Future<void> _openReports(WidgetTester tester, AppDatabase db) async {
  await pumpApp(tester, db);
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text('Reports'),
      ),
    ),
  );
  expect(find.byType(ReportsScreen), findsOneWidget);
}

Future<void> _create(AppDatabase db, TransactionDraft draft) async {
  final result = await withClock(
    testClock,
    () => DriftTransactionRepository(db).create(draft),
  );
  expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
}

/// July 2026: $3,000.00 income, $138.42 spent over three weeks and two
/// categories, $500.00 moved to savings. June 2026: $100.00 spent.
Future<void> _seed(AppDatabase db) async {
  await _create(db, income(300000, at: DateTime(2026, 7, 1, 9)));
  await _create(db, expense(7342, at: DateTime(2026, 7, 3, 12)));
  await _create(
    db,
    expense(4500, categoryId: 'cat_transport', at: DateTime(2026, 7, 10, 8)),
  );
  await _create(db, expense(2000, at: DateTime(2026, 7, 24, 19)));
  await _create(
    db,
    expense(10000, categoryId: 'cat_shopping', at: DateTime(2026, 6, 15, 10)),
  );
  await _create(db, transfer(50000, at: DateTime(2026, 7, 5, 10)));
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

Finder _inRow(String categoryId, String text) => find.descendant(
  of: find.byKey(ValueKey('report_category_$categoryId')),
  matching: find.text(text),
);

void main() {
  testWidgets('current month shows the seeded totals', (tester) async {
    final db = await signedInDatabase();
    await _seed(db);
    final budget = await DriftBudgetRepository(db).setLimit(
      categoryId: 'cat_food',
      month: const YearMonth(2026, 7),
      limitMinor: 5000,
    );
    expect(budget.isOk, isTrue);
    await _openReports(tester, db);

    expect(find.text('Analytics'), findsOneWidget);
    expect(_textOf(tester, 'report_month_label'), 'Jul');

    // Spent: W1 $73.42, W2 $45.00, W4 $20.00; today (the 26th) is in W4.
    expect(_textOf(tester, 'report_spent_total'), r'$138.42');
    expect(_textOf(tester, 'report_spent_secondary'), r'$20.00 this week');
    expect(_textOf(tester, 'report_spent_change'), '38.4% vs last month');
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('Last month'), findsOneWidget);

    // The transfer is neither income nor spending.
    expect(_textOf(tester, 'report_income'), r'$3,000.00');
    expect(_textOf(tester, 'report_net_cashflow'), r'+$2,861.58');

    // Cash 3000.00 - 138.42 - 100.00 - 500.00; savings got the transfer.
    expect(_textOf(tester, 'report_assets_total'), r'$2,761.58');
    expect(_textOf(tester, 'report_assets_Cash'), r'$2,262');
    expect(_textOf(tester, 'report_assets_Savings'), r'$500');
    expect(_textOf(tester, 'report_assets_Invest'), r'$0');

    expect(_inRow('cat_food', 'Food & Dining'), findsOneWidget);
    expect(_inRow('cat_food', r'$93.42'), findsOneWidget);
    expect(_inRow('cat_food', r' / $50'), findsOneWidget);
    expect(_inRow('cat_food', r'Over by $43.42'), findsOneWidget);
    expect(_inRow('cat_transport', r'$45.00'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('report_category_cat_shopping')),
      findsNothing,
      reason: 'no spending and no budget in July',
    );
    // Sorted by spending: Food above Transport.
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('report_category_cat_food')))
          .dy,
      lessThan(
        tester
            .getTopLeft(
              find.byKey(const ValueKey('report_category_cat_transport')),
            )
            .dy,
      ),
    );

    await disposeApp(tester, db);
  });

  testWidgets('choosing June in the month picker changes the totals', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _seed(db);
    await _openReports(tester, db);
    expect(_textOf(tester, 'report_spent_total'), r'$138.42');

    await act(
      tester,
      () => tester.tap(find.byKey(const Key('report_month_chip'))),
    );
    expect(find.text('Select Month'), findsOneWidget);
    expect(find.text('July 2026'), findsOneWidget);
    expect(find.text('August 2025'), findsOneWidget, reason: '12 months back');
    expect(find.text('July 2025'), findsNothing);
    expect(find.text('August 2026'), findsNothing);
    expect(
      tester.getTopLeft(find.text('July 2026')).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.text('August 2025')).dy),
      reason: 'newest first',
    );

    await act(tester, () => tester.tap(find.text('June 2026')));
    expect(find.text('Select Month'), findsNothing);
    expect(_textOf(tester, 'report_month_label'), 'Jun');

    expect(_textOf(tester, 'report_spent_total'), r'$100.00');
    expect(_textOf(tester, 'report_spent_secondary'), r'$25.00 avg / week');
    expect(_textOf(tester, 'report_spent_change'), '— vs last month');
    expect(_textOf(tester, 'report_income'), r'$0.00');
    expect(_textOf(tester, 'report_net_cashflow'), r'-$100.00');
    // Assets are today's balances, whatever month is selected.
    expect(_textOf(tester, 'report_assets_total'), r'$2,761.58');
    expect(_inRow('cat_shopping', r'$100.00'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('report_category_cat_food')),
      findsNothing,
    );

    await disposeApp(tester, db);
  });

  testWidgets('a month in another year shows the year in the header', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _openReports(tester, db);

    await act(
      tester,
      () => tester.tap(find.byKey(const Key('report_month_chip'))),
    );
    await act(tester, () => tester.tap(find.text('December 2025')));
    expect(_textOf(tester, 'report_month_label'), 'Dec 2025');

    await disposeApp(tester, db);
  });

  testWidgets('an empty database renders every section', (tester) async {
    final db = await signedInDatabase();
    await _openReports(tester, db);

    expect(tester.takeException(), isNull);
    expect(_textOf(tester, 'report_spent_total'), r'$0.00');
    expect(_textOf(tester, 'report_spent_secondary'), r'$0.00 this week');
    expect(_textOf(tester, 'report_spent_change'), '— vs last month');
    expect(_textOf(tester, 'report_income'), r'$0.00');
    expect(_textOf(tester, 'report_net_cashflow'), r'$0.00');
    expect(_textOf(tester, 'report_assets_total'), r'$0.00');
    expect(find.text('Nothing to show yet'), findsOneWidget);
    expect(find.text('No spending or budgets in July 2026.'), findsOneWidget);

    await disposeApp(tester, db);
  });
}
