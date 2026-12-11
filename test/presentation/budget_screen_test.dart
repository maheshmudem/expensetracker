import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/budget_screen/budget_screen.dart';
import 'package:expensetracker/presentation/categories_screen/categories_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

const _july = YearMonth(2026, 7);

const _expenseCategories = [
  'Food & Dining',
  'Transport',
  'Shopping',
  'Health',
  'Entertainment',
  'Bills & Utilities',
  'Travel',
  'Other',
];

/// Starts the app on a surface tall enough to build every category card and
/// opens the Budget tab.
Future<void> _openBudget(WidgetTester tester, AppDatabase db) async {
  await pumpApp(tester, db);
  tester.view.physicalSize = const Size(1170, 6000);
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text('Budget'),
      ),
    ),
  );
  expect(find.byType(BudgetScreen), findsOneWidget);
}

Future<void> _create(AppDatabase db, TransactionDraft draft) async {
  final result = await withClock(
    testClock,
    () => DriftTransactionRepository(db).create(draft),
  );
  expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
}

Future<void> _setLimit(
  AppDatabase db,
  String categoryId,
  int limitMinor,
) async {
  final result = await withClock(
    testClock,
    () => DriftBudgetRepository(
      db,
    ).setLimit(categoryId: categoryId, month: _july, limitMinor: limitMinor),
  );
  expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
}

/// Reads what is stored for [categoryId] in July 2026.
///
/// Runs outside the fake-async zone: a Drift stream never emits there
/// without further pumps.
Future<CategoryBudgetStatus> _status(
  WidgetTester tester,
  AppDatabase db,
  String categoryId,
) async {
  final all = await tester.runAsync(
    () => DriftBudgetRepository(db).watchStatus(_july).first,
  );
  return all!.singleWhere((s) => s.category.id == categoryId);
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

Finder _inCard(String categoryId, String text) => find.descendant(
  of: find.byKey(ValueKey('budget_card_$categoryId')),
  matching: find.text(text),
);

void main() {
  testWidgets('fresh database: every category without a limit, zero totals', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _openBudget(tester, db);

    expect(find.text('Budget Manager'), findsOneWidget);
    expect(find.text('Monthly Budget · July 2026'), findsOneWidget);
    for (final name in _expenseCategories) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('No limit set'), findsNWidgets(8));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    expect(_textOf(tester, 'budget_total_limit'), r'$0');
    expect(_textOf(tester, 'budget_total_spent'), r'$0');
    expect(_textOf(tester, 'budget_total_remaining'), r'$0');
    expect(_textOf(tester, 'budget_ok_count'), '8 OK');
    expect(find.text('0% used'), findsOneWidget);
    expect(find.textContaining('exceeded the budget limit'), findsNothing);
    expect(find.textContaining('approaching the limit'), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('saving a limit in the sheet stores a budget for this month', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _create(db, expense(7342, merchant: 'Whole Foods'));
    await _openBudget(tester, db);
    expect(_inCard('cat_food', r'$73.42'), findsOneWidget);
    expect(_inCard('cat_food', 'No limit set'), findsOneWidget);

    await act(tester, () => tester.tap(find.text('Food & Dining')));
    expect(find.text('Monthly Limit'), findsOneWidget);
    expect(find.text(r'Current spend: $73.42'), findsOneWidget);
    expect(find.textContaining('Enter 0 to remove the limit'), findsOneWidget);
    expect(find.text(r'$500'), findsOneWidget, reason: 'quick chip');

    await tester.enterText(find.byKey(const Key('budget_limit_field')), '250');
    await act(tester, () => tester.tap(find.text('Save Limit')));
    expect(find.text('Monthly Limit'), findsNothing, reason: 'sheet closed');

    final saved = await _status(tester, db, 'cat_food');
    expect(saved.limitMinor, 25000);
    expect(saved.spentMinor, 7342);

    expect(_inCard('cat_food', r' / $250'), findsOneWidget);
    expect(_inCard('cat_food', 'On track'), findsOneWidget);
    expect(_inCard('cat_food', r'$176.58 left'), findsOneWidget);
    expect(_inCard('cat_food', '29% of budget used'), findsOneWidget);
    expect(find.text('No limit set'), findsNWidgets(7));
    expect(_textOf(tester, 'budget_total_limit'), r'$250');
    expect(_textOf(tester, 'budget_total_spent'), r'$73.42');
    expect(_textOf(tester, 'budget_total_remaining'), r'$176.58');

    await disposeApp(tester, db);
  });

  testWidgets('an amount that is not money is rejected and nothing is saved', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _openBudget(tester, db);

    await act(tester, () => tester.tap(find.text('Transport')));
    await tester.enterText(find.byKey(const Key('budget_limit_field')), '.');
    await act(tester, () => tester.tap(find.text('Save Limit')));
    expect(find.text('Enter a valid amount'), findsOneWidget);
    expect(find.text('Monthly Limit'), findsOneWidget, reason: 'still open');
    expect((await _status(tester, db, 'cat_transport')).limitMinor, isNull);

    await disposeApp(tester, db);
  });

  testWidgets('spending over a limit shows the banner and the OK count', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _setLimit(db, 'cat_food', 5000);
    await _setLimit(db, 'cat_transport', 10000);
    await _create(db, expense(7342));
    await _create(db, expense(8500, categoryId: 'cat_transport'));
    await _create(db, expense(1000, categoryId: 'cat_health'));
    await _openBudget(tester, db);

    expect(
      find.text('1 category has exceeded the budget limit.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('approaching the limit'),
      findsNothing,
      reason: 'the over-limit banner takes precedence',
    );
    expect(_textOf(tester, 'budget_ok_count'), '7 OK');
    expect(_textOf(tester, 'budget_total_limit'), r'$150');
    // Only spending in budgeted categories counts against the total limit.
    expect(_textOf(tester, 'budget_total_spent'), r'$158.42');
    expect(_textOf(tester, 'budget_total_remaining'), r'$0');
    expect(find.text('100% used'), findsOneWidget);

    expect(_inCard('cat_food', 'Over budget'), findsOneWidget);
    expect(_inCard('cat_food', r'-$23.42 over'), findsOneWidget);
    expect(_inCard('cat_food', '146% of budget used'), findsOneWidget);
    expect(_inCard('cat_transport', 'Near limit'), findsOneWidget);
    expect(_inCard('cat_transport', r'$15 left'), findsOneWidget);
    expect(_inCard('cat_health', 'No limit set'), findsOneWidget);
    expect(_inCard('cat_health', r'$10'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('spending at 80% of a limit shows the near-limit banner', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _setLimit(db, 'cat_transport', 10000);
    await _setLimit(db, 'cat_food', 10000);
    await _create(db, expense(8000, categoryId: 'cat_transport'));
    await _create(db, expense(7999));
    await _openBudget(tester, db);

    expect(find.text('1 category is approaching the limit.'), findsOneWidget);
    expect(find.textContaining('exceeded the budget limit'), findsNothing);
    expect(_inCard('cat_transport', 'Near limit'), findsOneWidget);
    expect(_inCard('cat_food', 'On track'), findsOneWidget);
    expect(_textOf(tester, 'budget_ok_count'), '8 OK');

    await disposeApp(tester, db);
  });

  testWidgets('entering 0 removes the budget', (tester) async {
    final db = await signedInDatabase();
    await _setLimit(db, 'cat_food', 30000);
    await _openBudget(tester, db);
    expect(_inCard('cat_food', r' / $300'), findsOneWidget);
    expect(find.text('No limit set'), findsNWidgets(7));

    await act(tester, () => tester.tap(find.text('Food & Dining')));
    final field = find.byKey(const Key('budget_limit_field'));
    expect(
      tester.widget<TextField>(field).controller!.text,
      '300.00',
      reason: 'prefilled with the current limit',
    );
    await tester.enterText(field, '0');
    await act(tester, () => tester.tap(find.text('Save Limit')));

    final saved = await _status(tester, db, 'cat_food');
    expect(saved.hasBudget, isFalse);
    expect(saved.state, BudgetState.noBudget);
    expect(find.text('No limit set'), findsNWidgets(8));
    expect(_inCard('cat_food', r' / $300'), findsNothing);
    expect(_textOf(tester, 'budget_total_limit'), r'$0');

    await disposeApp(tester, db);
  });

  testWidgets('app bar actions open the tips and category management', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await _openBudget(tester, db);

    await act(tester, () => tester.tap(find.byTooltip('Budget tips')));
    expect(find.text('Budget Tips'), findsOneWidget);
    await act(tester, () => tester.tap(find.text('Got it')));
    expect(find.text('Budget Tips'), findsNothing);

    await act(tester, () => tester.tap(find.byTooltip('Manage categories')));
    expect(find.byType(CategoriesScreen), findsOneWidget);

    await disposeApp(tester, db);
  });
}
