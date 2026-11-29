import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/presentation/accounts_screen/accounts_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

Future<void> reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> openAccounts(WidgetTester tester) async {
  await act(tester, () => tester.tap(find.text('Profile')));
  await reveal(tester, find.text('Accounts'));
  await act(tester, () => tester.tap(find.text('Accounts')));
  expect(find.byType(AccountsScreen), findsOneWidget);
}

/// Opens the row menu of [accountId] and taps the entry called [label].
Future<void> menu(WidgetTester tester, String accountId, String label) async {
  await act(
    tester,
    () => tester.tap(find.byKey(Key('account_menu_$accountId'))),
  );
  await act(tester, () => tester.tap(find.text(label)));
}

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

/// What the database holds for one account.
typedef SavedAccount = ({
  String id,
  String name,
  AccountType type,
  int openingBalanceMinor,
  bool isDefault,
  bool isArchived,
});

/// Reads the accounts with a plain select. `stream.first` on a repository
/// would need timers, which only advance while the test pumps.
Future<List<SavedAccount>> accountsIn(AppDatabase db) async => [
  for (final row in await db.select(db.accounts).get())
    (
      id: row.id,
      name: row.name,
      type: AccountType.parse(row.type),
      openingBalanceMinor: row.openingBalanceMinor,
      isDefault: row.isDefault,
      isArchived: row.archivedAt != null,
    ),
];

Future<SavedAccount> accountIn(AppDatabase db, String id) async =>
    (await accountsIn(db)).firstWhere((a) => a.id == id);

void main() {
  testWidgets('lists the seeded accounts with balances and a total', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await withClock(testClock, () async {
      final repo = DriftTransactionRepository(db);
      await repo.create(expense(7342));
      await repo.create(income(320000, accountId: 'acc_savings'));
    });
    await pumpApp(tester, db);
    await openAccounts(tester);

    expect(textOf(tester, 'account_name_acc_cash'), 'Cash');
    expect(textOf(tester, 'account_type_acc_cash'), 'Cash');
    expect(textOf(tester, 'account_balance_acc_cash'), r'-$73.42');
    expect(textOf(tester, 'account_name_acc_savings'), 'Savings');
    expect(textOf(tester, 'account_balance_acc_savings'), r'$3,200.00');
    expect(textOf(tester, 'account_name_acc_invest'), 'Investments');
    expect(textOf(tester, 'account_balance_acc_invest'), r'$0.00');
    expect(textOf(tester, 'accounts_total'), r'$3,126.58');
    expect(find.text('Across 3 accounts'), findsOneWidget);

    expect(find.byKey(const Key('account_default_acc_cash')), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
    expect(find.text('Archived'), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('add an account; a duplicate name is refused', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAccounts(tester);

    await act(tester, () => tester.tap(find.byTooltip('Add account')));
    expect(find.text('Add Account'), findsWidgets);
    final save = find.byKey(const Key('account_save_button'));

    await act(tester, () => tester.tap(save));
    expect(find.text('Enter a name'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('account_name_field')), 'Cash');
    await act(tester, () => tester.tap(save));
    expect(find.text('An item with this name already exists.'), findsOneWidget);
    expect(await accountsIn(db), hasLength(3));

    await tester.enterText(
      find.byKey(const Key('account_name_field')),
      'Wallet',
    );
    await tester.enterText(
      find.byKey(const Key('account_balance_field')),
      'abc',
    );
    await act(tester, () => tester.tap(save));
    expect(find.text('Enter a valid amount'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('account_balance_field')),
      '150.5',
    );
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('account_type_chip_savings'))),
    );
    await act(tester, () => tester.tap(save));

    expect(find.byKey(const Key('account_save_button')), findsNothing);
    expect(find.text('Wallet'), findsOneWidget);
    expect(find.text(r'$150.50'), findsNWidgets(2), reason: 'row and total');
    final wallet = (await accountsIn(db)).firstWhere((a) => a.name == 'Wallet');
    expect(wallet.type, AccountType.savings);
    expect(wallet.openingBalanceMinor, 15050);
    expect(wallet.isDefault, isFalse);

    await disposeApp(tester, db);
  });

  testWidgets('rename, set default, archive and restore', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openAccounts(tester);

    // Rename by tapping the row; the form is prefilled.
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('account_row_acc_savings'))),
    );
    final name = find.byKey(const Key('account_name_field'));
    expect(tester.widget<TextFormField>(name).controller!.text, 'Savings');
    await tester.enterText(name, 'Rainy Day');
    await tester.enterText(find.byKey(const Key('account_balance_field')), '');
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('account_save_button'))),
    );
    expect(textOf(tester, 'account_name_acc_savings'), 'Rainy Day');
    final renamed = await accountIn(db, 'acc_savings');
    expect(renamed.name, 'Rainy Day');
    expect(renamed.type, AccountType.savings);
    expect(renamed.openingBalanceMinor, 0, reason: 'empty balance means 0');

    // The default account cannot be archived.
    await menu(tester, 'acc_cash', 'Archive');
    expect(
      find.text('Choose another default account before archiving this one.'),
      findsOneWidget,
    );
    expect((await accountIn(db, 'acc_cash')).isArchived, isFalse);

    await menu(tester, 'acc_savings', 'Set as default');
    expect(
      find.byKey(const Key('account_default_acc_savings')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('account_default_acc_cash')), findsNothing);
    expect((await accountIn(db, 'acc_savings')).isDefault, isTrue);
    expect((await accountIn(db, 'acc_cash')).isDefault, isFalse);

    await menu(tester, 'acc_invest', 'Archive');
    expect(find.text('Archived'), findsOneWidget);
    expect((await accountIn(db, 'acc_invest')).isArchived, isTrue);

    await menu(tester, 'acc_invest', 'Restore');
    expect(find.text('Archived'), findsNothing);
    expect((await accountIn(db, 'acc_invest')).isArchived, isFalse);

    await disposeApp(tester, db);
  });

  testWidgets('delete: refused with transactions, works without', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await withClock(
      testClock,
      () => DriftTransactionRepository(
        db,
      ).create(expense(500, accountId: 'acc_savings')),
    );
    await pumpApp(tester, db);
    await openAccounts(tester);

    await menu(tester, 'acc_savings', 'Delete');
    expect(find.text('Delete account?'), findsOneWidget);
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('confirm_delete_account'))),
    );
    expect(
      find.text('This account has transactions. Archive it instead.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('account_row_acc_savings')), findsOneWidget);
    expect(await accountsIn(db), hasLength(3));

    // Cancelling keeps the account.
    await menu(tester, 'acc_invest', 'Delete');
    await act(tester, () => tester.tap(find.text('Cancel')));
    expect(await accountsIn(db), hasLength(3));

    await menu(tester, 'acc_invest', 'Delete');
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('confirm_delete_account'))),
    );
    expect(find.byKey(const Key('account_row_acc_invest')), findsNothing);
    expect(find.text('Account deleted'), findsOneWidget);
    expect(
      (await accountsIn(db)).map((a) => a.id),
      unorderedEquals(['acc_cash', 'acc_savings']),
    );

    await disposeApp(tester, db);
  });
}
