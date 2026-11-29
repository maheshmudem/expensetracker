import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/budget_screen/budget_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/home_screen/widgets/budget_progress_widget.dart';
import 'package:expensetracker/presentation/transactions_screen/transactions_screen.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

const _july = YearMonth(2026, 7);

/// Saves [drafts] with the clock frozen at the test time.
Future<void> seed(AppDatabase db, List<TransactionDraft> drafts) {
  return withClock(testClock, () async {
    final repo = DriftTransactionRepository(db);
    for (final draft in drafts) {
      final result = await repo.create(draft);
      expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
    }
  });
}

Future<void> setBudget(AppDatabase db, String categoryId, int limitMinor) {
  return withClock(testClock, () async {
    final result = await DriftBudgetRepository(
      db,
    ).setLimit(categoryId: categoryId, month: _july, limitMinor: limitMinor);
    expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
  });
}

String balanceText(WidgetTester tester) => tester
    .widget<RichText>(find.byKey(const Key('home_balance')))
    .text
    .toPlainText();

String changeText(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('home_balance_change'))).data!;

void main() {
  testWidgets('empty database: zero balance and both empty states', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('ExpenseTracker'), findsOneWidget);
    expect(find.text('All accounts'), findsOneWidget);
    expect(balanceText(tester), r'$0.00');
    expect(changeText(tester), r'$0.00', reason: 'no percentage from zero');
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);

    expect(find.byType(TransactionTile), findsNothing);
    expect(find.text('No transactions yet'), findsOneWidget);
    expect(find.text('No budgets yet'), findsOneWidget);
    expect(find.byType(BudgetProgressWidget), findsNothing);
    expect(find.byKey(const Key('alerts_badge')), findsNothing);

    await act(tester, () => tester.tap(find.byTooltip('Budget alerts')));
    expect(find.text('Budget alerts'), findsOneWidget);
    expect(find.text("You're within all budgets"), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('empty states lead to the Add and Budget tabs', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    await tester.ensureVisible(find.text('Set a budget'));
    await tester.pump();
    await act(tester, () => tester.tap(find.text('Set a budget')));
    expect(find.byType(BudgetScreen), findsOneWidget);

    await act(
      tester,
      () => tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Home'),
        ),
      ),
    );
    await tester.ensureVisible(find.text('Add transaction'));
    await tester.pump();
    await act(tester, () => tester.tap(find.text('Add transaction')));
    expect(find.byType(AddExpenseScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('seeded data: balance, change, recent rows and budget card', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, [
      // Before the 14-day window: the balance the change is measured from.
      income(100000, at: DateTime(2026, 7, 1, 9), merchant: 'Acme Corp'),
      income(
        50000,
        categoryId: 'cat_freelance',
        at: DateTime(2026, 7, 25, 10),
        merchant: 'Design gig',
      ),
      expense(7342, merchant: 'Whole Foods'),
      expense(
        1875,
        categoryId: 'cat_transport',
        at: DateTime(2026, 7, 26, 9, 5),
        merchant: 'Uber',
      ),
    ]);
    await setBudget(db, 'cat_food', 40000);
    await pumpApp(tester, db);

    // 1,000.00 + 500.00 - 73.42 - 18.75
    expect(balanceText(tester), r'$1,407.83');
    // +407.83 on a base of 1,000.00
    expect(changeText(tester), '+\$407.83  ▲40.78%');
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward_rounded), findsNothing);

    expect(find.byType(TransactionTile), findsNWidgets(4));
    expect(find.text('No transactions yet'), findsNothing);
    expect(find.text('Whole Foods'), findsOneWidget);
    expect(find.text(r'-$73.42'), findsOneWidget);
    expect(find.text('Uber'), findsOneWidget);
    expect(find.text(r'-$18.75'), findsOneWidget);
    expect(find.text('Design gig'), findsOneWidget);
    expect(find.text(r'+$500.00'), findsOneWidget);
    expect(find.text('Acme Corp'), findsOneWidget);
    expect(find.text(r'+$1,000.00'), findsOneWidget);

    // Only the category with a limit is listed.
    final card = find.byType(BudgetProgressWidget);
    expect(card, findsOneWidget);
    expect(find.text('No budgets yet'), findsNothing);
    expect(
      find.descendant(of: card, matching: find.text('Food & Dining')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('Transport')),
      findsNothing,
    );
    expect(find.text(r'$73 / $400', findRichText: true), findsOneWidget);
    expect(find.text(r'$326.58 left'), findsOneWidget);
    expect(find.byKey(const Key('alerts_badge')), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('a falling balance shows a down arrow and a negative amount', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, [
      income(100000, at: DateTime(2026, 7, 1, 9), merchant: 'Acme Corp'),
      expense(25000, merchant: 'Rent share'),
    ]);
    await pumpApp(tester, db);

    expect(balanceText(tester), r'$750.00');
    expect(changeText(tester), '-\$250.00  ▼25.00%');
    expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('budgets: most used first, at most five', (tester) async {
    final db = await signedInDatabase();
    await seed(db, [
      expense(1000, merchant: 'Lunch'),
      expense(9000, categoryId: 'cat_health', merchant: 'Pharmacy'),
      expense(5000, categoryId: 'cat_travel', merchant: 'Train'),
    ]);
    for (final id in [
      'cat_food',
      'cat_transport',
      'cat_shopping',
      'cat_health',
      'cat_entertainment',
      'cat_travel',
    ]) {
      await setBudget(db, id, 10000);
    }
    await pumpApp(tester, db);

    final card = find.byType(BudgetProgressWidget);
    final names = tester
        .widgetList<Text>(
          find.descendant(of: card, matching: find.byType(Text)),
        )
        .map((text) => text.data)
        .where((name) => name != null && !name.contains(r'$'))
        .toList();
    expect(names, hasLength(5));
    expect(names.take(3), ['Health', 'Travel', 'Food & Dining']);

    await disposeApp(tester, db);
  });

  testWidgets('"See all" opens the transactions route', (tester) async {
    final db = await signedInDatabase();
    await seed(db, [expense(7342, merchant: 'Whole Foods')]);
    await pumpApp(tester, db);

    final seeAll = find.text('See all').first;
    await tester.ensureVisible(seeAll);
    await tester.pump();
    await act(tester, () => tester.tap(seeAll));
    expect(find.byType(TransactionsScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('the search icon opens the transactions route', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    await act(tester, () => tester.tap(find.byTooltip('Search transactions')));
    expect(find.byType(TransactionsScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('"See all" on budgets opens the Budget tab', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    final seeAll = find.text('See all').last;
    await tester.ensureVisible(seeAll);
    await tester.pump();
    await act(tester, () => tester.tap(seeAll));
    expect(find.byType(BudgetScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('tapping a recent row opens its edit form', (tester) async {
    final db = await signedInDatabase();
    await seed(db, [expense(7342, merchant: 'Whole Foods')]);
    await pumpApp(tester, db);

    await tester.ensureVisible(find.text('Whole Foods'));
    await tester.pump();
    await act(tester, () => tester.tap(find.text('Whole Foods')));
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(find.text('Edit Transaction'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('alerts sheet lists over-budget and near-limit categories', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, [
      expense(1875, categoryId: 'cat_transport', merchant: 'Uber'),
      expense(9000, merchant: 'Whole Foods'),
      expense(1000, categoryId: 'cat_health', merchant: 'Pharmacy'),
    ]);
    await setBudget(db, 'cat_transport', 1000);
    await setBudget(db, 'cat_food', 10000);
    await setBudget(db, 'cat_health', 10000);
    await pumpApp(tester, db);

    expect(find.byKey(const Key('alerts_badge')), findsOneWidget);
    expect(find.text(r'$8.75 over budget'), findsOneWidget);

    await act(tester, () => tester.tap(find.byTooltip('Budget alerts')));
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('Budget alerts')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Transport')),
      findsOneWidget,
    );
    expect(find.text(r'Over budget by $8.75'), findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Food & Dining')),
      findsOneWidget,
    );
    expect(find.text('90% used · \$10.00 left'), findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.text('Health')),
      findsNothing,
      reason: 'on track',
    );
    expect(find.text("You're within all budgets"), findsNothing);

    await disposeApp(tester, db);
  });
}
