import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

const _amountField = Key('amount_field');
const _merchantField = Key('merchant_field');
const _noteField = Key('note_field');

/// Every transaction that is saved and not deleted, read through the
/// repository.
///
/// `watch().first` is avoided on purpose: cancelling a Drift stream starts a
/// timer, and under the fake clock of a widget test the next `pump` then
/// never completes.
Future<List<TransactionEntry>> saved(AppDatabase db) async {
  final repository = DriftTransactionRepository(db);
  final rows = await db.select(db.transactions).get();
  return [
    for (final row in rows) await repository.getById(row.id),
  ].nonNulls.toList();
}

Future<String> seedOne(AppDatabase db, TransactionDraft draft) {
  return withClock(testClock, () async {
    final result = await DriftTransactionRepository(db).create(draft);
    expect(result.isOk, isTrue, reason: '${result.failureOrNull}');
    return result.valueOrNull!;
  });
}

Future<void> openAddTab(WidgetTester tester) async {
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Add'),
      ),
    ),
  );
  expect(find.byType(AddExpenseScreen), findsOneWidget);
}

/// Scrolls [finder] into view and taps it.
///
/// Settles before and after scrolling: a text field that just received text
/// animates itself into view, and a scroll view ignores taps while it moves.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await settle(tester, frames: 4);
  await tester.ensureVisible(finder);
  await settle(tester, frames: 4);
  await act(tester, () => tester.tap(finder));
}

Future<void> submit(WidgetTester tester, String label) async {
  // A floating SnackBar from an earlier attempt covers the button for 4 s.
  if (find.byType(SnackBar).evaluate().isNotEmpty) {
    await settle(tester, frames: 60);
  }
  await tapVisible(tester, find.widgetWithText(FilledButton, label));
}

String fieldText(WidgetTester tester, Key key) =>
    tester.widget<TextFormField>(find.byKey(key)).controller!.text;

String homeBalance(WidgetTester tester) => tester
    .widget<RichText>(find.byKey(const Key('home_balance')))
    .text
    .toPlainText();

void main() {
  testWidgets('an empty form is blocked and nothing is saved', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAddTab(tester);

    await submit(tester, 'Add Expense');
    expect(find.text('Enter an amount'), findsOneWidget);
    expect(find.text('Enter a merchant name'), findsOneWidget);
    expect(find.text('Expense Added!'), findsNothing);
    expect(await saved(db), isEmpty);

    // Amount and merchant alone are not enough: a category is required.
    await tester.enterText(find.byKey(_amountField), '12.50');
    await tester.enterText(find.byKey(_merchantField), 'Corner shop');
    await submit(tester, 'Add Expense');
    expect(find.text('Please select a category'), findsOneWidget);
    expect(await saved(db), isEmpty);

    await tester.enterText(find.byKey(_amountField), '0');
    await submit(tester, 'Add Expense');
    expect(find.text('Enter a valid amount'), findsOneWidget);
    expect(await saved(db), isEmpty);

    // The close button clears the fields and the validation messages.
    await tapVisible(tester, find.byTooltip('Clear'));
    expect(find.text('Enter a valid amount'), findsNothing);
    expect(fieldText(tester, _amountField), isEmpty);
    expect(fieldText(tester, _merchantField), isEmpty);

    await disposeApp(tester, db);
  });

  testWidgets('saving an expense writes one row and changes the balance', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    expect(homeBalance(tester), r'$0.00');
    await openAddTab(tester);

    await tester.enterText(find.byKey(_amountField), '73.42');
    await tapVisible(tester, find.text('Food'));
    await tester.enterText(find.byKey(_merchantField), 'Whole Foods');
    await tester.enterText(find.byKey(_noteField), 'Weekly shop');
    // The default account is preselected.
    expect(
      find.descendant(
        of: find.byKey(const Key('account_picker')),
        matching: find.text('Cash'),
      ),
      findsOneWidget,
    );
    await submit(tester, 'Add Expense');

    expect(find.text('Expense Added!'), findsOneWidget);
    expect(find.text(r'$73.42 in Food has been logged.'), findsOneWidget);

    final rows = await saved(db);
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.type, TransactionType.expense);
    expect(row.amountMinor, 7342);
    expect(row.categoryId, 'cat_food');
    expect(row.accountId, 'acc_cash');
    expect(row.transferAccountId, isNull);
    expect(row.merchant, 'Whole Foods');
    expect(row.note, 'Weekly shop');
    expect(row.localDate, '2026-07-26');
    expect(row.occurredAt, testNow, reason: 'today uses the current time');

    await act(tester, () => tester.tap(find.text('Done')));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(homeBalance(tester), r'-$73.42');
    expect(find.text('Whole Foods'), findsOneWidget);

    // "Done" left a clean form behind.
    await openAddTab(tester);
    expect(fieldText(tester, _amountField), isEmpty);
    expect(fieldText(tester, _merchantField), isEmpty);
    expect(fieldText(tester, _noteField), isEmpty);

    await disposeApp(tester, db);
  });

  testWidgets('"Add Another" resets the form and keeps saving', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAddTab(tester);

    await tapVisible(tester, find.text(r'$20'));
    expect(fieldText(tester, _amountField), '20.00');
    await tapVisible(tester, find.text('Transport'));
    await tester.enterText(find.byKey(_merchantField), 'Uber');
    await submit(tester, 'Add Expense');
    await act(tester, () => tester.tap(find.text('Add Another')));

    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(find.text('Expense Added!'), findsNothing);
    expect(fieldText(tester, _amountField), isEmpty);
    expect(fieldText(tester, _merchantField), isEmpty);

    // The category was cleared too.
    await tester.enterText(find.byKey(_amountField), '5');
    await tester.enterText(find.byKey(_merchantField), 'Bus');
    await submit(tester, 'Add Expense');
    expect(find.text('Please select a category'), findsOneWidget);
    expect(await saved(db), hasLength(1));

    await disposeApp(tester, db);
  });

  testWidgets('saving an income uses income categories and "Source"', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAddTab(tester);

    // A chosen expense category must not leak into the income.
    await tapVisible(tester, find.text('Food'));
    await tapVisible(tester, find.byKey(const Key('type_income')));
    expect(find.text('Food'), findsNothing);
    expect(find.text('Source'), findsOneWidget);
    expect(find.text('Merchant'), findsNothing);

    await tester.enterText(find.byKey(_amountField), '2500');
    await tester.enterText(find.byKey(_merchantField), 'Acme Corp');
    await submit(tester, 'Add Income');
    expect(find.text('Please select a category'), findsOneWidget);
    expect(await saved(db), isEmpty);

    await tapVisible(tester, find.text('Salary'));
    await submit(tester, 'Add Income');
    expect(find.text('Income Added!'), findsOneWidget);
    expect(find.text(r'$2,500.00 in Salary has been logged.'), findsOneWidget);

    final row = (await saved(db)).single;
    expect(row.type, TransactionType.income);
    expect(row.amountMinor, 250000);
    expect(row.categoryId, 'cat_salary');
    expect(row.accountId, 'acc_cash');
    expect(row.merchant, 'Acme Corp');

    await act(tester, () => tester.tap(find.text('Done')));
    expect(homeBalance(tester), r'$2,500.00');

    await disposeApp(tester, db);
  });

  testWidgets('saving a transfer between two accounts', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    // Home's swap button opens the Add tab preset to a transfer.
    await tapVisible(tester, find.byTooltip('Transfer'));
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(find.text('Add Transfer'), findsWidgets);
    expect(find.text('From account'), findsOneWidget);
    expect(find.text('To account'), findsOneWidget);
    expect(find.byKey(_merchantField), findsNothing);
    expect(find.text('Category'), findsNothing);

    await tester.enterText(find.byKey(_amountField), '100');
    await submit(tester, 'Add Transfer');
    expect(
      find.text('Please select the account to transfer to'),
      findsOneWidget,
    );
    expect(await saved(db), isEmpty);

    await tapVisible(tester, find.byKey(const Key('to_account_picker')));
    final sheet = find.byType(BottomSheet);
    expect(
      find.descendant(of: sheet, matching: find.text('Cash')),
      findsNothing,
      reason: 'the source account cannot be the destination',
    );
    await act(
      tester,
      () => tester.tap(
        find.descendant(of: sheet, matching: find.text('Savings')),
      ),
    );
    await tester.enterText(find.byKey(_noteField), 'Rainy day');
    await submit(tester, 'Add Transfer');
    expect(find.text('Transfer Added!'), findsOneWidget);
    expect(
      find.text(r'$100.00 from Cash to Savings has been logged.'),
      findsOneWidget,
    );

    final row = (await saved(db)).single;
    expect(row.type, TransactionType.transfer);
    expect(row.amountMinor, 10000);
    expect(row.accountId, 'acc_cash');
    expect(row.transferAccountId, 'acc_savings');
    expect(row.categoryId, isNull);
    expect(row.merchant, isNull);
    expect(row.note, 'Rainy day');

    // The money left Cash and arrived in Savings.
    await act(tester, () => tester.tap(find.text('Add Another')));
    await tapVisible(tester, find.byKey(const Key('account_picker')));
    expect(find.text('Cash · -\$100.00'), findsOneWidget);
    expect(find.text('Savings · \$100.00'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('a transfer does not change the total balance', (tester) async {
    final db = await signedInDatabase();
    await seedOne(db, income(50000, merchant: 'Acme Corp'));
    await seedOne(db, transfer(10000));
    await pumpApp(tester, db);

    expect(homeBalance(tester), r'$500.00');

    await disposeApp(tester, db);
  });

  testWidgets('the transfer preset also reaches an Add tab that is alive', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAddTab(tester);
    expect(find.text('To account'), findsNothing);

    await act(
      tester,
      () => tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Home'),
        ),
      ),
    );
    await tapVisible(tester, find.byTooltip('Transfer'));
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(find.text('To account'), findsOneWidget);

    // The preset is one-shot: choosing another type sticks.
    await tapVisible(tester, find.byKey(const Key('type_expense')));
    expect(find.text('To account'), findsNothing);
    expect(find.text('Merchant'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('the account picker changes the account that is charged', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAddTab(tester);

    await tester.enterText(find.byKey(_amountField), '40');
    await tapVisible(tester, find.text('Shopping'));
    await tester.enterText(find.byKey(_merchantField), 'Bookshop');
    await tapVisible(tester, find.byKey(const Key('account_picker')));
    await act(
      tester,
      () => tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Savings'),
        ),
      ),
    );
    await submit(tester, 'Add Expense');

    final row = (await saved(db)).single;
    expect(row.accountId, 'acc_savings');
    expect(row.categoryId, 'cat_shopping');
    expect(row.amountMinor, 4000);

    await disposeApp(tester, db);
  });

  testWidgets('edit mode prefills, saves changes, deletes and undoes', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final id = await seedOne(
      db,
      expense(
        7342,
        at: DateTime(2026, 7, 24, 18, 15),
        merchant: 'Whole Foods',
        note: 'Weekly shop',
      ),
    );
    await pumpApp(tester, db);

    await tapVisible(tester, find.text('Whole Foods'));
    expect(find.text('Edit Transaction'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing, reason: 'full screen');
    expect(fieldText(tester, _amountField), '73.42');
    expect(fieldText(tester, _merchantField), 'Whole Foods');
    expect(fieldText(tester, _noteField), 'Weekly shop');
    expect(find.text('July 24, 2026'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('account_picker')),
        matching: find.text('Cash'),
      ),
      findsOneWidget,
    );

    await tester.enterText(find.byKey(_amountField), '80.00');
    await tester.enterText(find.byKey(_merchantField), 'Trader Joes');
    await tapVisible(tester, find.text('Shopping'));
    await submit(tester, 'Save Changes');

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Transaction updated'), findsOneWidget);
    var row = (await saved(db)).single;
    expect(row.id, id);
    expect(row.amountMinor, 8000);
    expect(row.merchant, 'Trader Joes');
    expect(row.categoryId, 'cat_shopping');
    expect(row.note, 'Weekly shop');
    expect(
      row.occurredAt,
      DateTime(2026, 7, 24, 18, 15),
      reason: 'an unchanged day keeps its time',
    );
    expect(homeBalance(tester), r'-$80.00');

    // Reopening shows the saved values, not the stale ones.
    await tapVisible(tester, find.text('Trader Joes'));
    expect(fieldText(tester, _amountField), '80.00');

    await act(tester, () => tester.tap(find.byTooltip('Delete')));
    expect(find.text('Delete transaction?'), findsOneWidget);
    await act(
      tester,
      () => tester.tap(find.widgetWithText(FilledButton, 'Delete')),
    );

    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Transaction deleted'), findsOneWidget);
    expect(await saved(db), isEmpty);
    expect(homeBalance(tester), r'$0.00');

    await act(tester, () => tester.tap(find.text('Undo')));
    row = (await saved(db)).single;
    expect(row.id, id);
    expect(row.amountMinor, 8000);
    expect(homeBalance(tester), r'-$80.00');

    await disposeApp(tester, db);
  });

  testWidgets('edit mode: cancelling the delete keeps the transaction', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seedOne(db, income(250000, merchant: 'Acme Corp'));
    await pumpApp(tester, db);

    await tapVisible(tester, find.text('Acme Corp'));
    // An income opens with the income fields.
    expect(find.text('Source'), findsOneWidget);
    expect(fieldText(tester, _amountField), '2500.00');

    await act(tester, () => tester.tap(find.byTooltip('Delete')));
    await act(tester, () => tester.tap(find.text('Cancel')));
    expect(find.text('Edit Transaction'), findsOneWidget);
    expect(await saved(db), hasLength(1));

    // Back pops to Home without touching the row.
    await act(tester, () => tester.tap(find.byTooltip('Back')));
    expect(find.byType(HomeScreen), findsOneWidget);
    expect((await saved(db)).single.amountMinor, 250000);

    await disposeApp(tester, db);
  });

  testWidgets('edit mode: an unknown id shows "Transaction not found"', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final id = await seedOne(db, expense(7342, merchant: 'Whole Foods'));
    await pumpApp(tester, db);

    // Delete the row behind the app's back, then open it from the stale list.
    final tile = find.text('Whole Foods');
    await tester.ensureVisible(tile);
    final deleted = await DriftTransactionRepository(db).delete(id);
    expect(deleted.isOk, isTrue);
    await act(tester, () => tester.tap(tile));

    expect(find.text('Transaction not found'), findsOneWidget);
    expect(find.byTooltip('Delete'), findsNothing);

    await disposeApp(tester, db);
  });
}
