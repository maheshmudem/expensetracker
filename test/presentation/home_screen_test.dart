import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:expensetracker/core/database/app_database.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/goals/data/drift_goal_repository.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/backup_screen/backup_screen.dart';
import 'package:expensetracker/presentation/budget_screen/budget_screen.dart';
import 'package:expensetracker/presentation/goals_screen/goals_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/home_screen/widgets/budget_progress_widget.dart';
import 'package:expensetracker/presentation/recurring_screen/recurring_screen.dart';
import 'package:expensetracker/presentation/reports_screen/reports_screen.dart';
import 'package:expensetracker/presentation/transactions_screen/transactions_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/progress_ring.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/feature_builders.dart';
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
          of: find.byType(AppNavigation),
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

  testWidgets('privacy eye toggle hides and restores amounts with haptic', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final haptics = FakeHaptics();
    await seed(db, [
      income(100000, at: DateTime(2026, 7, 1, 9), merchant: 'Acme Corp'),
      expense(7342, merchant: 'Whole Foods'),
    ]);
    await pumpApp(tester, db, haptics: haptics);

    expect(balanceText(tester), r'$926.58');
    expect(find.byTooltip('Hide amounts'), findsOneWidget);

    await act(
      tester,
      () => tester.tap(find.byKey(const Key('home_privacy_toggle'))),
    );
    expect(balanceText(tester), r'$••••');
    expect(find.byTooltip('Show amounts'), findsOneWidget);
    expect(haptics.calls, contains('selection'));

    await act(
      tester,
      () => tester.tap(find.byKey(const Key('home_privacy_toggle'))),
    );
    expect(balanceText(tester), r'$926.58');
    expect(find.byTooltip('Hide amounts'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('bento tiles display real figures and navigate to destinations', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await seed(db, [
      expense(3500, merchant: 'Cafe'), // today (2026-07-26)
      expense(
        10000,
        at: DateTime(2026, 7, 15, 12),
        merchant: 'Market',
      ), // earlier this month
    ]);
    await setBudget(db, 'cat_food', 50000);
    await withClock(testClock, () async {
      final goalRepo = DriftGoalRepository(db);
      final goalId = (await goalRepo.create(
        goalDraft('Emergency', targetMinor: 100000),
      )).valueOrNull!;
      await goalRepo.addContribution(
        goalId,
        amountMinor: 25000,
        localDate: '2026-07-20',
      );
    });
    await pumpApp(tester, db);

    final todayTile = find.byKey(const Key('bento_today'));
    final monthTile = find.byKey(const Key('bento_month'));
    final budgetTile = find.byKey(const Key('bento_budget'));
    final goalsTile = find.byKey(const Key('bento_goals'));

    expect(
      find.descendant(of: todayTile, matching: find.text(r'$35.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: monthTile, matching: find.text(r'$135.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: budgetTile, matching: find.text(r'$365.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: goalsTile, matching: find.text(r'$250.00')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: goalsTile, matching: find.byType(ProgressRing)),
      findsOneWidget,
    );

    await tester.ensureVisible(goalsTile);
    await tester.pump();
    await act(tester, () => tester.tap(goalsTile));
    expect(find.byType(GoalsScreen), findsOneWidget);

    await act(tester, () => tester.tap(find.byTooltip('Back')));
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.ensureVisible(todayTile);
    await tester.pump();
    await act(tester, () => tester.tap(todayTile));
    expect(find.byType(TransactionsScreen), findsOneWidget);

    await act(tester, () => tester.tap(find.byTooltip('Back')));
    expect(find.byType(HomeScreen), findsOneWidget);

    await tester.ensureVisible(monthTile);
    await tester.pump();
    await act(tester, () => tester.tap(monthTile));
    expect(find.byType(ReportsScreen), findsOneWidget);

    await act(
      tester,
      () => tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.text('Home'),
        ),
      ),
    );
    await tester.ensureVisible(budgetTile);
    await tester.pump();
    await act(tester, () => tester.tap(budgetTile));
    expect(find.byType(BudgetScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets(
    'insights carousel renders monthly insights and masks in privacy',
    (tester) async {
      final db = await signedInDatabase();
      await seed(db, [
        expense(15000, merchant: 'Electronics Store'),
        expense(2000, at: DateTime(2026, 7, 10, 11), merchant: 'Bakery'),
      ]);
      await setBudget(db, 'cat_food', 50000);
      await pumpApp(tester, db);

      final carousel = find.byKey(const Key('home_insights_carousel'));
      expect(carousel, findsOneWidget);
      expect(
        find.descendant(
          of: carousel,
          matching: find.text('On track for your budget'),
        ),
        findsOneWidget,
      );

      // Privacy toggle masks monetary figures inside insights as well.
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('home_privacy_toggle'))),
      );
      expect(
        find.descendant(of: carousel, matching: find.textContaining(r'$••••')),
        findsOneWidget,
      );

      await disposeApp(tester, db);
    },
  );

  testWidgets('upcoming bills strip renders due rules and opens recurring', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await withClock(testClock, () async {
      final repo = DriftRecurringRepository(db);
      final r1 = await repo.create(
        recurringExpense(
          1599,
          startDate: '2026-07-27',
          merchant: 'Netflix',
          categoryId: 'cat_entertainment',
        ),
      );
      expect(r1.isOk, isTrue);
      final r2 = await repo.create(
        recurringExpense(
          6500,
          startDate: '2026-07-29',
          merchant: 'Gym Membership',
          categoryId: 'cat_health',
        ),
      );
      expect(r2.isOk, isTrue);
    });
    await pumpApp(tester, db);

    final bills = find.byKey(const Key('home_upcoming_bills'));
    expect(bills, findsOneWidget);
    expect(find.text('Upcoming bills'), findsOneWidget);
    expect(
      find.descendant(of: bills, matching: find.text('Netflix')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bills, matching: find.text('Tomorrow')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bills, matching: find.text(r'$15.99')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bills, matching: find.text('Gym Membership')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bills, matching: find.text('Jul 29')),
      findsOneWidget,
    );

    final seeAll = find.byKey(const Key('upcoming_bills_see_all'));
    await tester.ensureVisible(seeAll);
    await tester.pump();
    await act(tester, () => tester.tap(seeAll));
    expect(find.byType(RecurringScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('backup reminder banner appears when overdue and opens Backup', (
    tester,
  ) async {
    final db = await signedInDatabase();
    final oldTs =
        testNow
            .subtract(const Duration(days: 35))
            .toUtc()
            .millisecondsSinceEpoch ~/
        1000;
    await db
        .update(db.appMeta)
        .write(
          AppMetaCompanion(createdAt: Value(oldTs), lastBackupAt: Value(oldTs)),
        );
    await pumpApp(tester, db);

    final banner = find.byKey(const Key('home_backup_banner'));
    expect(banner, findsOneWidget);
    expect(find.text('Time to back up'), findsOneWidget);
    expect(find.text('Last backup was 35 days ago.'), findsOneWidget);

    await tester.ensureVisible(find.text('Back up now'));
    await tester.pump();
    await act(tester, () => tester.tap(find.text('Back up now')));
    expect(find.byType(BackupScreen), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('compromised-device SecurityBanner appears and dismisses', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(
      tester,
      db,
      integrity: FakeDeviceIntegrity(compromised: true),
    );

    final banner = find.byKey(const Key('security_compromised_banner'));
    expect(banner, findsOneWidget);
    expect(find.text('Device security notice'), findsOneWidget);

    final dismiss = find.descendant(
      of: banner,
      matching: find.byTooltip('Dismiss'),
    );
    await tester.ensureVisible(dismiss);
    await tester.pump();
    await act(tester, () => tester.tap(dismiss));
    expect(banner, findsNothing);

    await disposeApp(tester, db);
  });

  testWidgets('active budget alert banner appears on level-up and dismisses', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    const cat = Category(
      id: 'cat_food',
      kind: CategoryKind.expense,
      name: 'Food & Dining',
      iconKey: 'restaurant',
      colorArgb: 0xFFEF6C00,
      isSystem: true,
      isArchived: false,
    );
    final controller = container.read(budgetAlertControllerProvider.notifier);
    // Baseline then upward crossing into over budget.
    controller
      ..onStatus(_july, [
        const CategoryBudgetStatus(
          category: cat,
          spentMinor: 5000,
          limitMinor: 10000,
        ),
      ])
      ..onStatus(_july, [
        const CategoryBudgetStatus(
          category: cat,
          spentMinor: 12000,
          limitMinor: 10000,
        ),
      ]);
    await settle(tester);

    final banner = find.byKey(const Key('home_budget_alert_cat_food'));
    expect(banner, findsOneWidget);
    expect(find.text('Food & Dining is over budget'), findsOneWidget);

    final dismiss = find.descendant(
      of: banner,
      matching: find.byTooltip('Dismiss'),
    );
    await tester.ensureVisible(dismiss);
    await tester.pump();
    await act(tester, () => tester.tap(dismiss));
    expect(banner, findsNothing);

    await disposeApp(tester, db);
  });
}
