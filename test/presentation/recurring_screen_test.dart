import 'package:expensetracker/presentation/recurring_screen/recurring_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await _reveal(tester, finder);
  await act(tester, () => tester.tap(finder));
}

Future<void> _openRecurring(WidgetTester tester) async {
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text('Profile'),
      ),
    ),
  );
  final row = find.text('Recurring & Subscriptions');
  await _reveal(tester, row);
  await act(tester, () => tester.tap(row));
  expect(find.byType(RecurringScreen), findsOneWidget);
}

String _textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets(
    'create monthly subscription with reminder, pause/resume, and delete',
    (tester) async {
      final db = await signedInDatabase();
      final notifications = FakeNotificationGateway();
      final haptics = FakeHaptics();

      await pumpApp(tester, db, notifications: notifications, haptics: haptics);
      await _openRecurring(tester);

      // Starts empty with $0.00 monthly total.
      expect(find.text('No recurring rules yet'), findsOneWidget);
      expect(_textOf(tester, 'recurring_monthly_total'), r'$0.00');

      final callsBeforeCreate = notifications.scheduleCalls;

      // Open create sheet via FAB.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('recurring_add_fab'))),
      );
      expect(find.text('Add Recurring Rule'), findsOneWidget);

      await act(
        tester,
        () => tester.enterText(
          find.byKey(const Key('recurring_amount_field')),
          '15.99',
        ),
      );
      await act(
        tester,
        () => tester.enterText(
          find.byKey(const Key('recurring_merchant_field')),
          'Streaming Plus',
        ),
      );
      await _tapKey(tester, 'recurring_remind_3');
      await _tapKey(tester, 'recurring_save_button');

      // Rule is listed under Bills & Subscriptions and hero updates.
      expect(find.text('Bills & Subscriptions'), findsOneWidget);
      expect(find.text('Streaming Plus'), findsOneWidget);
      expect(find.text('3d before'), findsOneWidget);
      expect(_textOf(tester, 'recurring_monthly_total'), r'$15.99');
      expect(find.text('1 active bill'), findsOneWidget);
      expect(haptics.calls, contains('success'));

      // Notifications were rescheduled with a reminder for this subscription.
      expect(notifications.scheduleCalls, greaterThan(callsBeforeCreate));
      expect(
        notifications.scheduled.any((r) => r.body.contains('Streaming Plus')),
        isTrue,
      );

      // Start date is today (2026-07-26), so the first occurrence materialised.
      final rules = await db.select(db.recurringRules).get();
      expect(rules, hasLength(1));
      final ruleId = rules.single.id;
      final generatedBeforeDelete = await db.select(db.transactions).get();
      expect(generatedBeforeDelete, hasLength(1));
      expect(generatedBeforeDelete.single.recurringId, ruleId);
      expect(generatedBeforeDelete.single.amountMinor, 1599);

      // Pause the rule.
      final callsBeforePause = notifications.scheduleCalls;
      await _tapKey(tester, 'recurring_menu_$ruleId');
      await act(tester, () => tester.tap(find.text('Pause')));

      expect(find.byKey(Key('recurring_paused_$ruleId')), findsOneWidget);
      expect(find.text('Paused'), findsOneWidget);
      expect(_textOf(tester, 'recurring_monthly_total'), r'$0.00');
      expect(find.text('0 active bills'), findsOneWidget);
      expect(notifications.scheduleCalls, greaterThan(callsBeforePause));

      // Resume the rule.
      await _tapKey(tester, 'recurring_menu_$ruleId');
      await act(tester, () => tester.tap(find.text('Resume')));

      expect(find.byKey(Key('recurring_paused_$ruleId')), findsNothing);
      expect(_textOf(tester, 'recurring_monthly_total'), r'$15.99');
      expect(find.text('1 active bill'), findsOneWidget);

      // Delete the rule; past transactions remain.
      await _tapKey(tester, 'recurring_menu_$ruleId');
      await act(tester, () => tester.tap(find.text('Delete')));
      expect(find.text('Delete recurring rule?'), findsOneWidget);
      expect(
        find.textContaining('Transactions it already created will be kept'),
        findsOneWidget,
      );

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('confirm_delete_recurring'))),
      );

      expect(find.text('Streaming Plus'), findsNothing);
      expect(find.text('No recurring rules yet'), findsOneWidget);
      expect(_textOf(tester, 'recurring_monthly_total'), r'$0.00');
      expect(await db.select(db.recurringRules).get(), isEmpty);
      expect(
        await db.select(db.transactions).get(),
        hasLength(1),
        reason: 'deleting a rule keeps previously materialised transactions',
      );
      expect(haptics.calls, contains('warning'));

      await disposeApp(tester, db);
    },
  );

  testWidgets('groups income and transfer rules and edits an existing rule', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await _openRecurring(tester);

    // Create an income recurring rule.
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('recurring_add_fab'))),
    );
    await act(tester, () => tester.tap(find.text('Income')));
    await act(
      tester,
      () => tester.enterText(
        find.byKey(const Key('recurring_amount_field')),
        '3200',
      ),
    );
    await act(
      tester,
      () => tester.enterText(
        find.byKey(const Key('recurring_merchant_field')),
        'Monthly Salary',
      ),
    );
    await _tapKey(tester, 'recurring_save_button');

    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Monthly Salary'), findsOneWidget);

    // Create a transfer recurring rule (biweekly).
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('recurring_add_fab'))),
    );
    await act(tester, () => tester.tap(find.text('Transfer')));
    await act(
      tester,
      () => tester.enterText(
        find.byKey(const Key('recurring_amount_field')),
        '250',
      ),
    );
    await _tapKey(tester, 'recurring_freq_weekly');
    await act(
      tester,
      () => tester.enterText(
        find.byKey(const Key('recurring_interval_field')),
        '2',
      ),
    );
    await _tapKey(tester, 'recurring_save_button');

    expect(find.text('Transfers'), findsOneWidget);
    expect(find.textContaining('Every 2 weeks'), findsOneWidget);

    // Edit the income rule by tapping its row.
    final incomeRule = (await db.select(db.recurringRules).get()).firstWhere(
      (r) => r.type == 'income',
    );
    await _tapKey(tester, 'recurring_row_${incomeRule.id}');
    expect(find.text('Edit Recurring Rule'), findsOneWidget);
    await act(
      tester,
      () => tester.enterText(
        find.byKey(const Key('recurring_merchant_field')),
        'Acme Payroll',
      ),
    );
    await _tapKey(tester, 'recurring_save_button');
    expect(find.text('Acme Payroll'), findsOneWidget);

    await disposeApp(tester, db);
  });
}
