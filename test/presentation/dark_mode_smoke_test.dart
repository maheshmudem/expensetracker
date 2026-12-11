import 'package:clock/clock.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/presentation/accounts_screen/accounts_screen.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/appearance_settings_screen/appearance_settings_screen.dart';
import 'package:expensetracker/presentation/backup_screen/backup_screen.dart';
import 'package:expensetracker/presentation/budget_screen/budget_screen.dart';
import 'package:expensetracker/presentation/categories_screen/categories_screen.dart';
import 'package:expensetracker/presentation/goals_screen/goals_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/notification_settings_screen/notification_settings_screen.dart';
import 'package:expensetracker/presentation/profile_screen/profile_screen.dart';
import 'package:expensetracker/presentation/recurring_screen/recurring_screen.dart';
import 'package:expensetracker/presentation/reports_screen/reports_screen.dart';
import 'package:expensetracker/presentation/security_settings_screen/security_settings_screen.dart';
import 'package:expensetracker/presentation/tags_screen/tags_screen.dart';
import 'package:expensetracker/presentation/templates_screen/templates_screen.dart';
import 'package:expensetracker/presentation/transactions_screen/transactions_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

Future<void> _tapTab(WidgetTester tester, String label) async {
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text(label),
      ),
    ),
  );
}

Future<void> _tapProfileRow(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
  await act(tester, () => tester.tap(finder));
}

void main() {
  testWidgets('every screen renders cleanly in dark mode without exceptions', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await DriftSettingsRepository(db).setThemeMode(AppThemeMode.dark);
    await withClock(testClock, () async {
      final tx = DriftTransactionRepository(db);
      await tx.create(income(250000, at: DateTime(2026, 7, 1, 9)));
      await tx.create(expense(7342, merchant: 'Whole Foods'));
      await tx.create(expense(2500, categoryId: 'cat_transport'));
      await DriftBudgetRepository(db).setLimit(
        categoryId: 'cat_food',
        month: const YearMonth(2026, 7),
        limitMinor: 40000,
      );
    });

    await pumpApp(tester, db);

    // Confirm dark theme is active.
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(HomeScreen))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);

    // Transactions (pushed from Home search button).
    await act(tester, () => tester.tap(find.byTooltip('Search transactions')));
    expect(find.byType(TransactionsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await act(tester, () => tester.pageBack());
    expect(find.byType(HomeScreen), findsOneWidget);

    // Add tab.
    await _tapTab(tester, 'Add');
    expect(find.byType(AddExpenseScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Reports tab.
    await _tapTab(tester, 'Reports');
    expect(find.byType(ReportsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Budget tab.
    await _tapTab(tester, 'Budget');
    expect(find.byType(BudgetScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Profile tab.
    await _tapTab(tester, 'Profile');
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Accounts (pushed from Profile).
    await _tapProfileRow(tester, 'Accounts');
    expect(find.byType(AccountsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await act(tester, () => tester.pageBack());

    // Categories (pushed from Profile).
    await _tapProfileRow(tester, 'Categories');
    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await act(tester, () => tester.pageBack());

    // Backup (pushed from Profile).
    await _tapProfileRow(tester, 'Backup & Export');
    expect(find.byType(BackupScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await act(tester, () => tester.pageBack());

    // New v2 screens pushed from Profile.
    for (final (label, screen) in const <(String, Type)>[
      ('Tags', TagsScreen),
      ('Favourites', TemplatesScreen),
      ('Recurring & Subscriptions', RecurringScreen),
      ('Savings Goals', GoalsScreen),
      ('Security', SecuritySettingsScreen),
      ('Appearance', AppearanceSettingsScreen),
      ('Notifications', NotificationSettingsScreen),
    ]) {
      await _tapProfileRow(tester, label);
      expect(find.byType(screen), findsOneWidget);
      expect(tester.takeException(), isNull);
      await act(tester, () => tester.pageBack());
    }

    await disposeApp(tester, db);
  });
}
