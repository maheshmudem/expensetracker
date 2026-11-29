import 'package:clock/clock.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/auth/data/drift_auth_repository.dart';
import 'package:expensetracker/features/budgets/data/drift_budget_repository.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/presentation/accounts_screen/accounts_screen.dart';
import 'package:expensetracker/presentation/backup_screen/backup_screen.dart';
import 'package:expensetracker/presentation/categories_screen/categories_screen.dart';
import 'package:expensetracker/presentation/login_screen/login_screen.dart';
import 'package:expensetracker/presentation/profile_screen/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';
import '../helpers/test_database.dart';

/// Scrolls [finder] to the middle of its scrollable, clear of the pinned
/// app bar and the tab bar.
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> openProfile(WidgetTester tester) async {
  await act(tester, () => tester.tap(find.text('Profile')));
  expect(find.byType(ProfileScreen), findsOneWidget);
}

Future<void> tapRow(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await act(tester, () => tester.tap(finder));
}

String textOf(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('empty account: user details and empty figures', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openProfile(tester);

    expect(find.text('Alex Morgan'), findsOneWidget);
    expect(find.text(testEmail), findsOneWidget);
    expect(textOf(tester, 'profile_initials'), 'AM');
    expect(find.textContaining('Member since '), findsOneWidget);
    expect(find.byType(Image), findsNothing, reason: 'no network avatar');

    expect(find.text('July 2026'), findsOneWidget);
    expect(textOf(tester, 'profile_spent'), r'$0.00');
    expect(find.text('No monthly budget set'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('No spending yet this month'), findsOneWidget);
    expect(textOf(tester, 'profile_stat_Transactions'), '0');
    expect(textOf(tester, 'profile_stat_Avg / Day'), r'$0');
    expect(textOf(tester, 'profile_stat_Budget Score'), '—');

    expect(find.text('Rate the App'), findsNothing);
    expect(find.text('Payment Methods'), findsNothing);
    expect(find.text('USD · US Dollar'), findsOneWidget);
    expect(find.text('ExpenseTracker v1.0.0'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('shows real figures for the current month', (tester) async {
    final db = await signedInDatabase();
    await withClock(testClock, () async {
      final repo = DriftTransactionRepository(db);
      await repo.create(expense(7342, merchant: 'Whole Foods'));
      await repo.create(expense(2000, categoryId: 'cat_transport'));
      await repo.create(income(320000));
      // Last month must not count.
      await repo.create(expense(99900, at: DateTime(2026, 6, 20)));
      await DriftBudgetRepository(db).setLimit(
        categoryId: 'cat_food',
        month: const YearMonth(2026, 7),
        limitMinor: 50000,
      );
    });
    await pumpApp(tester, db);
    await openProfile(tester);

    expect(textOf(tester, 'profile_spent'), r'$93.42');
    expect(find.text(r'of $500'), findsOneWidget);
    expect(find.text('18% of budget used'), findsOneWidget);
    expect(textOf(tester, 'profile_saved'), r'$3,106.58 saved');

    expect(find.text('Food & Dining'), findsOneWidget);
    expect(find.text(r'$73'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
    expect(find.text(r'$20'), findsOneWidget);
    expect(find.text('Shopping'), findsNothing, reason: 'nothing spent there');

    expect(textOf(tester, 'profile_stat_Transactions'), '4');
    // 93.42 over 26 days = 3.59 a day.
    expect(textOf(tester, 'profile_stat_Avg / Day'), r'$4');
    expect(textOf(tester, 'profile_stat_Budget Score'), '100%');

    await disposeApp(tester, db);
  });

  testWidgets('editing the profile validates and saves', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openProfile(tester);

    await act(tester, () => tester.tap(find.byTooltip('Edit Profile')));
    expect(find.text('Edit Profile'), findsOneWidget);
    final name = find.byKey(const Key('edit_profile_name'));
    final email = find.byKey(const Key('edit_profile_email'));
    expect(tester.widget<TextFormField>(name).controller!.text, 'Alex Morgan');
    expect(tester.widget<TextFormField>(email).controller!.text, testEmail);

    await tester.enterText(email, 'not an email');
    await act(tester, () => tester.tap(find.text('Save Changes')));
    expect(find.text('Enter a valid email'), findsOneWidget);

    await tester.enterText(name, 'Sam Rivera');
    await tester.enterText(email, 'sam@example.com');
    await act(tester, () => tester.tap(find.text('Save Changes')));

    expect(find.text('Edit Profile'), findsNothing);
    expect(find.text('Sam Rivera'), findsOneWidget);
    expect(find.text('sam@example.com'), findsOneWidget);
    expect(textOf(tester, 'profile_initials'), 'SR');
    // Plain selects, not `stream.first`: stream delivery needs timers, which
    // only advance while the test pumps.
    final saved = await db.select(db.userAccount).getSingle();
    expect(saved.displayName, 'Sam Rivera');
    expect(saved.email, 'sam@example.com');

    // The "Personal Information" row opens the same sheet.
    await tapRow(tester, find.text('Personal Information'));
    expect(find.text('Edit Profile'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('change password: wrong current password, then success', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openProfile(tester);
    await tapRow(tester, find.text('Change Password'));

    final current = find.byKey(const Key('current_password_field'));
    final next = find.byKey(const Key('new_password_field'));
    final confirm = find.byKey(const Key('confirm_password_field'));
    const newPassword = 'a brand new password';

    await tester.enterText(current, testPassword);
    await tester.enterText(next, 'short');
    await tester.enterText(confirm, 'different');
    await act(tester, () => tester.tap(find.text('Update Password')));
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);

    await tester.enterText(current, 'wrong password');
    await tester.enterText(next, newPassword);
    await tester.enterText(confirm, newPassword);
    await act(tester, () => tester.tap(find.text('Update Password')));
    expect(find.text('The current password is incorrect.'), findsOneWidget);

    await tester.enterText(current, testPassword);
    await act(tester, () => tester.tap(find.text('Update Password')));
    expect(find.text('Password changed'), findsOneWidget);
    expect(find.text('Update Password'), findsNothing);

    final repo = DriftAuthRepository(db, widgetTestHasher);
    expect((await repo.verifyPassword(newPassword)).isOk, isTrue);
    expect((await repo.verifyPassword(testPassword)).isOk, isFalse);

    await disposeApp(tester, db);
  });

  testWidgets('currency change updates amounts; conflicts are shown', (
    tester,
  ) async {
    final db = await signedInDatabase();
    await withClock(
      testClock,
      () => DriftTransactionRepository(db).create(expense(7342)),
    );
    await pumpApp(tester, db);
    await openProfile(tester);
    expect(textOf(tester, 'profile_spent'), r'$73.42');

    await tapRow(tester, find.text('Currency & Region'));
    await act(tester, () => tester.tap(find.byKey(const Key('currency_EUR'))));

    expect(textOf(tester, 'profile_spent'), '€73.42');
    expect(find.text('EUR · Euro'), findsOneWidget);
    expect((await DriftSettingsRepository(db).get()).currency.code, 'EUR');

    // Yen has no decimals: refused once transactions exist.
    await tapRow(tester, find.text('Currency & Region'));
    await tapRow(tester, find.byKey(const Key('currency_JPY')));
    expect(find.textContaining('different number of decimals'), findsOneWidget);
    expect((await DriftSettingsRepository(db).get()).currency.code, 'EUR');

    await disposeApp(tester, db);
  });

  testWidgets('notification and biometric switches persist', (tester) async {
    final db = await signedInDatabase();
    final biometric = FakeBiometricAuth();
    await pumpApp(tester, db, biometric: biometric);
    await openProfile(tester);
    final settings = DriftSettingsRepository(db);

    final notifications = find.byKey(const Key('profile_notifications_switch'));
    expect(tester.widget<Switch>(notifications).value, isTrue);
    await tapRow(tester, notifications);
    expect(tester.widget<Switch>(notifications).value, isFalse);
    expect((await settings.get()).notificationsEnabled, isFalse);

    final lock = find.byKey(const Key('profile_biometric_switch'));
    expect(tester.widget<Switch>(lock).value, isFalse);
    await tapRow(tester, lock);
    expect(biometric.prompts, 1);
    expect(tester.widget<Switch>(lock).value, isTrue);
    expect((await settings.get()).biometricEnabled, isTrue);

    // Turning it off needs no prompt.
    await tapRow(tester, lock);
    expect(biometric.prompts, 1);
    expect((await settings.get()).biometricEnabled, isFalse);

    await disposeApp(tester, db);
  });

  testWidgets('a failing biometric check keeps the lock off', (tester) async {
    final db = await signedInDatabase();
    final biometric = FakeBiometricAuth()..passes = false;
    await pumpApp(tester, db, biometric: biometric);
    await openProfile(tester);

    final lock = find.byKey(const Key('profile_biometric_switch'));
    await tapRow(tester, lock);
    expect(biometric.prompts, 1);
    expect(find.text('Biometric check did not succeed.'), findsOneWidget);
    expect(tester.widget<Switch>(lock).value, isFalse);
    expect((await DriftSettingsRepository(db).get()).biometricEnabled, isFalse);

    await disposeApp(tester, db);
  });

  testWidgets('settings rows open their screens and sheets', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openProfile(tester);

    await tapRow(tester, find.text('Accounts'));
    expect(find.byType(AccountsScreen), findsOneWidget);
    await act(tester, () => tester.pageBack());

    await tapRow(tester, find.text('Categories'));
    expect(find.byType(CategoriesScreen), findsOneWidget);
    await act(tester, () => tester.pageBack());

    await tapRow(tester, find.text('Backup & Export'));
    expect(find.byType(BackupScreen), findsOneWidget);
    await act(tester, () => tester.pageBack());

    await tapRow(tester, find.text('Help & FAQ'));
    expect(find.text('Where is my data stored?'), findsOneWidget);
    await tapRow(tester, find.text('Close'));

    await tapRow(tester, find.text('Privacy Policy'));
    expect(find.text('Your data stays on this device'), findsOneWidget);

    await disposeApp(tester, db);
  });

  testWidgets('sign out lands on the login screen', (tester) async {
    final db = await signedInDatabase();
    await pumpApp(tester, db);
    await openProfile(tester);

    await tapRow(tester, find.byKey(const Key('sign_out_button')));
    await act(tester, () => tester.tap(find.text('Cancel')));
    expect(find.byType(ProfileScreen), findsOneWidget);

    await tapRow(tester, find.byKey(const Key('sign_out_button')));
    await act(
      tester,
      () => tester.tap(find.byKey(const Key('confirm_sign_out'))),
    );
    expect(find.byType(LoginScreen), findsOneWidget);

    await disposeApp(tester, db);
  });
}
