import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/platform/image_gateway.dart';
import 'package:expensetracker/features/attachments/data/drift_attachment_repository.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

/// Valid 1×1 PNG for receipt attachment tests.
final Uint8List _samplePng = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x02,
  0x00,
  0x00,
  0x00,
  0x90,
  0x77,
  0x53,
  0xDE,
  0x00,
  0x00,
  0x00,
  0x0C,
  0x49,
  0x44,
  0x41,
  0x54,
  0x08,
  0xD7,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0x00,
  0x00,
  0x03,
  0x01,
  0x01,
  0x00,
  0x18,
  0xDD,
  0x8D,
  0xB0,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

/// [ImageGateway] that throws [ImageTooLargeException].
class _OversizedImageGateway implements ImageGateway {
  @override
  Future<PickedImage?> pick(ImageOrigin origin) async {
    throw const ImageTooLargeException();
  }
}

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
        of: find.byType(AppNavigation),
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
          of: find.byType(AppNavigation),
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
    expect(find.byType(AppNavigation), findsNothing, reason: 'full screen');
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
    await tester.pump();
    final deleted = await DriftTransactionRepository(db).delete(id);
    expect(deleted.isOk, isTrue);
    await act(tester, () => tester.tap(tile));

    expect(find.text('Transaction not found'), findsOneWidget);
    expect(find.byTooltip('Delete'), findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets(
    'creating a transaction with inline tags and receipt saves both to DB',
    (tester) async {
      final db = await signedInDatabase();
      final images = FakeImageGateway()
        ..toPick = PickedImage(bytes: _samplePng, mimeType: 'image/png');
      late String existingTagId;
      await withClock(testClock, () async {
        existingTagId = (await DriftTagRepository(
          db,
        ).create(name: 'Work', colorArgb: 0xFF1565C0)).valueOrNull!;
      });
      await pumpApp(tester, db, images: images);
      await openAddTab(tester);

      await tester.enterText(find.byKey(_amountField), '42.50');
      await tapVisible(tester, find.text('Food'));
      await tester.enterText(find.byKey(_merchantField), 'Team Lunch');

      // Select existing tag and create a new tag inline.
      await tapVisible(tester, find.byKey(Key('tag_option_$existingTagId')));
      await tapVisible(tester, find.byKey(const Key('add_new_tag_chip')));
      await tester.enterText(
        find.byKey(const Key('new_tag_name_field')),
        'Reimburse',
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('new_tag_create_btn'))),
      );

      // Attach a receipt photo from Gallery and open/close full-screen preview.
      await tapVisible(tester, find.byKey(const Key('receipt_gallery_btn')));
      expect(images.requests, [ImageOrigin.gallery]);
      expect(find.byKey(const Key('pending_receipt_0')), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('pending_receipt_0')));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await act(tester, () => tester.tap(find.byTooltip('Close')));

      await submit(tester, 'Add Expense');
      expect(find.text('Expense Added!'), findsOneWidget);

      final row = (await saved(db)).single;
      expect(row.tags.map((t) => t.name).toSet(), {'Work', 'Reimburse'});
      expect(row.attachmentCount, 1);

      final attachmentRows = await db.select(db.attachments).get();
      expect(attachmentRows, hasLength(1));
      expect(attachmentRows.single.transactionId, row.id);
      expect(attachmentRows.single.mimeType, 'image/png');

      await disposeApp(tester, db);
    },
  );

  testWidgets('oversized receipt shows friendly error snackbar', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db, images: _OversizedImageGateway());
    await openAddTab(tester);

    await tapVisible(tester, find.byKey(const Key('receipt_camera_btn')));
    expect(find.text('Photo is too large (2 MB max).'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('saving a favourite creates a template in the database', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final haptics = FakeHaptics();
    await pumpApp(tester, db, haptics: haptics);
    await openAddTab(tester);

    await tester.enterText(find.byKey(_amountField), '5.50');
    await tapVisible(tester, find.text('Food'));
    await tester.enterText(find.byKey(_merchantField), 'Morning Coffee');

    await act(
      tester,
      () => tester.tap(find.byKey(const Key('add_save_favourite'))),
    );
    expect(find.text('Save as favourite'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('favourite_name_field')))
          .controller!
          .text,
      'Morning Coffee',
    );
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('favourite_save_btn'))),
    );

    expect(find.text('Saved to favourites'), findsOneWidget);
    expect(haptics.calls, contains('success'));

    final templates = await db.select(db.templates).get();
    expect(templates, hasLength(1));
    expect(templates.single.name, 'Morning Coffee');
    expect(templates.single.amountMinor, 550);
    expect(templates.single.categoryId, 'cat_food');
    expect(templates.single.merchant, 'Morning Coffee');

    await disposeApp(tester, db);
  });

  testWidgets('consumes AddExpensePrefill including staged receipt', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    container
        .read(addExpensePrefillProvider.notifier)
        .request(
          AddExpensePrefill(
            type: TransactionType.expense,
            amountMinor: 2999,
            categoryId: 'cat_shopping',
            accountId: 'acc_savings',
            merchant: 'Quick Shop',
            note: 'From quick add',
            initialReceipt: PickedImage(
              bytes: _samplePng,
              mimeType: 'image/png',
            ),
          ),
        );

    await openAddTab(tester);

    expect(fieldText(tester, _amountField), '29.99');
    expect(fieldText(tester, _merchantField), 'Quick Shop');
    expect(fieldText(tester, _noteField), 'From quick add');
    expect(
      find.descendant(
        of: find.byKey(const Key('account_picker')),
        matching: find.text('Savings'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('pending_receipt_0')), findsOneWidget);
    expect(container.read(addExpensePrefillProvider), isNull);

    await submit(tester, 'Add Expense');
    expect(find.text('Expense Added!'), findsOneWidget);

    final row = (await saved(db)).single;
    expect(row.amountMinor, 2999);
    expect(row.categoryId, 'cat_shopping');
    expect(row.accountId, 'acc_savings');
    expect(row.merchant, 'Quick Shop');
    expect(row.attachmentCount, 1);

    await disposeApp(tester, db);
  });

  testWidgets(
    'creating a recurring transaction via repeat switch saves rule and materializes',
    (tester) async {
      final db = await signedInDatabase();
      await pumpApp(tester, db);
      await openAddTab(tester);

      await tester.enterText(find.byKey(_amountField), '12.99');
      await tapVisible(tester, find.text('Bills'));
      await tester.enterText(find.byKey(_merchantField), 'Music Stream');

      // Enable recurring, switch to Weekly, interval 2, reminder 1 day before.
      await tapVisible(tester, find.byKey(const Key('add_repeat_switch')));
      await tapVisible(tester, find.byKey(const Key('repeat_freq_weekly')));
      await tapVisible(tester, find.byKey(const Key('repeat_interval_inc')));
      expect(
        tester
            .widget<Text>(find.byKey(const Key('repeat_interval_value')))
            .data,
        '2 weeks',
      );
      await tapVisible(
        tester,
        find.byKey(const Key('repeat_reminder_dropdown')),
      );
      await act(tester, () => tester.tap(find.text('1 day before').last));

      await submit(tester, 'Add Expense');
      expect(find.text('Expense Added!'), findsOneWidget);

      final rules = await DriftRecurringRepository(db).getAll();
      expect(rules, hasLength(1));
      final rule = rules.single;
      expect(rule.merchant, 'Music Stream');
      expect(rule.amountMinor, 1299);
      expect(rule.frequency, Frequency.weekly);
      expect(rule.interval, 2);
      expect(rule.remindDaysBefore, 1);
      expect(rule.startDate, '2026-07-26');
      expect(rule.nextDate, '2026-08-09');

      final rows = await saved(db);
      expect(rows, hasLength(1));
      expect(rows.single.recurringId, rule.id);
      expect(rows.single.merchant, 'Music Stream');

      await disposeApp(tester, db);
    },
  );

  testWidgets('edit mode loads existing tags and saved receipt', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final txId = await seedOne(db, expense(1999, merchant: 'Hardware Store'));
    late String homeTagId;
    late String attachmentId;
    await withClock(testClock, () async {
      final tagRepo = DriftTagRepository(db);
      homeTagId = (await tagRepo.create(
        name: 'Home',
        colorArgb: 0xFF2E7D32,
      )).valueOrNull!;
      await tagRepo.setTagsFor(txId, [homeTagId]);
      attachmentId = (await DriftAttachmentRepository(
        db,
      ).add(txId, _samplePng, 'image/png')).valueOrNull!;
    });
    await pumpApp(tester, db);

    await tapVisible(tester, find.text('Hardware Store'));
    expect(find.text('Edit Transaction'), findsOneWidget);
    expect(find.byKey(const Key('add_repeat_switch')), findsNothing);
    expect(find.byKey(Key('saved_receipt_$attachmentId')), findsOneWidget);

    // Unselect the tag and save changes.
    await tapVisible(tester, find.byKey(Key('tag_option_$homeTagId')));
    await submit(tester, 'Save Changes');

    final updated = (await saved(db)).single;
    expect(updated.tags, isEmpty);

    await disposeApp(tester, db);
  });
}
