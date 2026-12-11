import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:expensetracker/app.dart';
import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/platform/image_gateway.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/features/templates/data/drift_template_repository.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/quick_ball/quick_add_sheet.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

// Minimal valid 1x1 transparent PNG so Image.memory decodes cleanly in tests.
final Uint8List _testPng = Uint8List.fromList(const [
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
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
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

class _OversizedImageGateway extends FakeImageGateway {
  @override
  Future<PickedImage?> pick(ImageOrigin origin) async {
    requests.add(origin);
    throw const ImageTooLargeException();
  }
}

void main() {
  testWidgets(
    'Quick Ball appears on Home, hides on Add tab and when disabled',
    (tester) async {
      final db = await signedInDatabase();
      await pumpApp(tester, db);

      expect(find.byKey(const Key('quick_ball')), findsOneWidget);

      // Navigate to Add tab: Quick Ball hides.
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
      expect(find.byKey(const Key('quick_ball')), findsNothing);

      // Back to Home tab: Quick Ball reappears.
      await act(
        tester,
        () => tester.tap(
          find.descendant(
            of: find.byType(AppNavigation),
            matching: find.text('Home'),
          ),
        ),
      );
      expect(find.byKey(const Key('quick_ball')), findsOneWidget);

      // Disable Quick Ball in settings: hides cleanly.
      await act(
        tester,
        () => DriftSettingsRepository(db).setQuickBallEnabled(enabled: false),
      );
      expect(find.byKey(const Key('quick_ball')), findsNothing);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'tap Quick Ball opens Quick Add sheet, keypad enters 12.50 and saves',
    (tester) async {
      final db = await signedInDatabase();
      final haptics = FakeHaptics();
      // Enable privacy mode to confirm Quick Add never masks typed digits.
      await DriftSettingsRepository(db).setHideAmounts(hide: true);
      await pumpApp(tester, db, haptics: haptics);

      await act(tester, () => tester.tap(find.byKey(const Key('quick_ball'))));
      expect(find.byType(QuickAddSheet), findsOneWidget);

      // Tapping Save with zero shows validation feedback without saving.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('quick_add_save'))),
      );
      expect(find.text('Enter an amount greater than zero.'), findsOneWidget);

      // Enter 12.50 on the custom numeric keypad.
      for (final keyName in const [
        'qa_key_1',
        'qa_key_2',
        'qa_key_dot',
        'qa_key_5',
        'qa_key_0',
      ]) {
        await tester.tap(find.byKey(Key(keyName)));
        await tester.pump();
      }

      final readout = tester.widget<Text>(
        find.byKey(const Key('quick_add_amount')),
      );
      expect(readout.data, r'$12.50');

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('quick_add_save'))),
      );

      // Sheet closed and transaction stored with amountMinor == 1250.
      expect(find.byType(QuickAddSheet), findsNothing);
      expect(haptics.calls, contains('success'));

      final rows = await tester.runAsync(
        () => DriftTransactionRepository(db).watch().first,
      );
      expect(rows, hasLength(1));
      expect(rows!.single.amountMinor, 1250);
      expect(rows.single.type, TransactionType.expense);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    '"More details" stages AddExpensePrefill with entered amount and opens Add tab',
    (tester) async {
      final db = await signedInDatabase();
      await pumpApp(tester, db);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final staged = <AddExpensePrefill>[];
      final sub = container.listen<AddExpensePrefill?>(
        addExpensePrefillProvider,
        (_, next) {
          if (next != null) staged.add(next);
        },
      );
      addTearDown(sub.close);

      await act(tester, () => tester.tap(find.byKey(const Key('quick_ball'))));
      expect(find.byType(QuickAddSheet), findsOneWidget);

      for (final keyName in const [
        'qa_key_4',
        'qa_key_2',
        'qa_key_dot',
        'qa_key_7',
        'qa_key_5',
      ]) {
        await tester.tap(find.byKey(Key(keyName)));
        await tester.pump();
      }

      await act(tester, () => tester.tap(find.text('More details')));

      expect(find.byType(QuickAddSheet), findsNothing);
      expect(find.byType(AddExpenseScreen), findsOneWidget);
      expect(staged, isNotEmpty);
      expect(staged.last.amountMinor, 4275);
      expect(staged.last.type, TransactionType.expense);
      expect(staged.last.categoryId, isNotNull);
      expect(staged.last.accountId, isNotNull);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'long-press opens radial menu: Income presets Add screen, Receipt stages photo',
    (tester) async {
      final db = await signedInDatabase();
      final images = FakeImageGateway()
        ..toPick = PickedImage(bytes: _testPng, mimeType: 'image/png');
      await pumpApp(tester, db, images: images);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final stagedPrefills = <AddExpensePrefill>[];
      final sub = container.listen<AddExpensePrefill?>(
        addExpensePrefillProvider,
        (_, next) {
          if (next != null) stagedPrefills.add(next);
        },
      );
      addTearDown(sub.close);

      // Long-press Quick Ball and release at centre -> menu stays open.
      await act(
        tester,
        () => tester.longPress(find.byKey(const Key('quick_ball'))),
      );
      expect(find.byKey(const Key('radial_expense')), findsOneWidget);
      expect(find.byKey(const Key('radial_income')), findsOneWidget);
      expect(find.byKey(const Key('radial_transfer')), findsOneWidget);
      expect(find.byKey(const Key('radial_favourites')), findsOneWidget);
      expect(find.byKey(const Key('radial_receipt')), findsOneWidget);

      // Tap Income -> navigates to Add screen with Income preset.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('radial_income'))),
      );
      expect(find.byType(AddExpenseScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Add Income'),
        ),
        findsOneWidget,
      );

      // Return to Home, long-press again, tap Receipt -> picks via camera and stages prefill.
      await act(
        tester,
        () => tester.tap(
          find.descendant(
            of: find.byType(AppNavigation),
            matching: find.text('Home'),
          ),
        ),
      );
      await act(
        tester,
        () => tester.longPress(find.byKey(const Key('quick_ball'))),
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('radial_receipt'))),
      );

      expect(images.requests, [ImageOrigin.camera]);
      expect(find.byType(AddExpenseScreen), findsOneWidget);
      expect(stagedPrefills, isNotEmpty);
      expect(stagedPrefills.last.type, TransactionType.expense);
      expect(stagedPrefills.last.initialReceipt, isNotNull);
      expect(stagedPrefills.last.initialReceipt!.bytes, _testPng);

      await disposeApp(tester, db);
    },
  );

  testWidgets('long-press slide-to-select Transfer invokes it on release', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final haptics = FakeHaptics();
    await pumpApp(tester, db, haptics: haptics);

    await withClock(testClock, () async {
      final ballCenter = tester.getCenter(find.byKey(const Key('quick_ball')));
      final gesture = await tester.startGesture(ballCenter);
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 80));
      // Let radial menu animate into final positions.
      await settle(tester, frames: 6);

      final transferCenter = tester.getCenter(
        find.byKey(const Key('radial_transfer')),
      );
      await gesture.moveTo(transferCenter);
      await tester.pump();
      expect(haptics.calls, contains('selection'));

      await gesture.up();
      await settle(tester);
    });

    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Add Transfer'),
      ),
      findsOneWidget,
    );

    await disposeApp(tester, db);
  });

  testWidgets(
    'radial menu Favourites saves 1-tap template and prefills ask-amount',
    (tester) async {
      final db = await signedInDatabase();
      final haptics = FakeHaptics();
      await withClock(testClock, () async {
        final repo = DriftTemplateRepository(db);
        await repo.create(
          const TemplateDraft(
            name: 'Morning Coffee',
            type: TransactionType.expense,
            amountMinor: 550,
            categoryId: 'cat_food',
            accountId: 'acc_cash',
            merchant: 'Blue Bottle',
          ),
        );
        await repo.create(
          const TemplateDraft(
            name: 'Grocery Run',
            type: TransactionType.expense,
            categoryId: 'cat_food',
            accountId: 'acc_cash',
          ),
        );
      });
      await pumpApp(tester, db, haptics: haptics);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(App)),
      );
      final staged = <AddExpensePrefill>[];
      final sub = container.listen<AddExpensePrefill?>(
        addExpensePrefillProvider,
        (_, next) {
          if (next != null) staged.add(next);
        },
      );
      addTearDown(sub.close);

      // 1-tap save template with preset amount.
      await act(
        tester,
        () => tester.longPress(find.byKey(const Key('quick_ball'))),
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('radial_favourites'))),
      );
      expect(find.text('Morning Coffee'), findsOneWidget);
      expect(find.text('Grocery Run'), findsOneWidget);

      await act(tester, () => tester.tap(find.text('Morning Coffee')));
      expect(haptics.calls, contains('success'));
      expect(find.text('Morning Coffee added'), findsOneWidget);

      final txs = await tester.runAsync(
        () => DriftTransactionRepository(db).watch().first,
      );
      expect(txs, hasLength(1));
      expect(txs!.single.amountMinor, 550);
      expect(txs.single.merchant, 'Blue Bottle');

      // Ask-amount template stages AddExpensePrefill and opens Add screen.
      await act(
        tester,
        () => tester.longPress(find.byKey(const Key('quick_ball'))),
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('radial_favourites'))),
      );
      await act(tester, () => tester.tap(find.text('Grocery Run')));
      expect(find.byType(AddExpenseScreen), findsOneWidget);
      expect(staged, isNotEmpty);
      expect(staged.last.categoryId, 'cat_food');
      expect(staged.last.amountMinor, isNull);

      await disposeApp(tester, db);
    },
  );

  testWidgets('radial menu Receipt shows SnackBar when image exceeds 2 MB', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final images = _OversizedImageGateway();
    await pumpApp(tester, db, images: images);

    await act(
      tester,
      () => tester.longPress(find.byKey(const Key('quick_ball'))),
    );
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('radial_receipt'))),
    );

    expect(images.requests, [ImageOrigin.camera]);
    expect(find.text('Receipt photo is too large (2 MB max).'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets(
    'dragging Quick Ball to the left half snaps and persists QuickBallSide.left',
    (tester) async {
      final db = await signedInDatabase();
      final haptics = FakeHaptics();
      await pumpApp(tester, db, haptics: haptics);

      final ballFinder = find.byKey(const Key('quick_ball'));
      final initialCenter = tester.getCenter(ballFinder);
      expect(initialCenter.dx, greaterThan(200), reason: 'starts on right');

      await act(tester, () => tester.drag(ballFinder, const Offset(-300, -80)));

      final finalCenter = tester.getCenter(ballFinder);
      expect(finalCenter.dx, lessThan(100), reason: 'snapped to left edge');
      expect(haptics.calls, contains('light'));

      final saved = await DriftSettingsRepository(db).get();
      expect(saved.quickBallSide, QuickBallSide.left);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'Quick Ball hides when keyboard is open and returns when closed',
    (tester) async {
      final db = await signedInDatabase();
      await pumpApp(tester, db);

      expect(find.byKey(const Key('quick_ball')), findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await settle(tester);
      expect(find.byKey(const Key('quick_ball')), findsNothing);

      tester.view.viewInsets = FakeViewPadding.zero;
      await settle(tester);
      expect(find.byKey(const Key('quick_ball')), findsOneWidget);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'Quick Add hides decimal key for 0-decimal currency and supports Income + backspace',
    (tester) async {
      final db = await signedInDatabase();
      await DriftSettingsRepository(db).setCurrency(Currency.byCode('JPY'));
      await pumpApp(tester, db);

      await act(tester, () => tester.tap(find.byKey(const Key('quick_ball'))));
      expect(find.byType(QuickAddSheet), findsOneWidget);
      expect(find.byKey(const Key('qa_key_dot')), findsNothing);

      // Switch to Income, enter 5000, backspace once -> 500, save.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('quick_add_type_income'))),
      );
      for (final keyName in const [
        'qa_key_5',
        'qa_key_0',
        'qa_key_0',
        'qa_key_0',
        'qa_key_back',
      ]) {
        await tester.tap(find.byKey(Key(keyName)));
        await tester.pump();
      }
      expect(
        tester.widget<Text>(find.byKey(const Key('quick_add_amount'))).data,
        '¥500',
      );

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('quick_add_save'))),
      );

      final rows = await tester.runAsync(
        () => DriftTransactionRepository(db).watch().first,
      );
      expect(rows, hasLength(1));
      expect(rows!.single.amountMinor, 500);
      expect(rows.single.type, TransactionType.income);

      await disposeApp(tester, db);
    },
  );
}
