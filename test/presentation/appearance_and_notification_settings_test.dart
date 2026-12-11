import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/presentation/appearance_settings_screen/appearance_settings_screen.dart';
import 'package:expensetracker/presentation/notification_settings_screen/notification_settings_screen.dart';
import 'package:expensetracker/presentation/profile_screen/profile_screen.dart';
import 'package:expensetracker/presentation/recurring_screen/recurring_screen.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/pump_app.dart';

class _TrackingNotificationGateway extends FakeNotificationGateway {
  int permissionRequests = 0;
  int cancelCalls = 0;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return super.requestPermission();
  }

  @override
  Future<void> cancelAll() async {
    cancelCalls++;
    return super.cancelAll();
  }
}

Future<void> _openSettingsRow(WidgetTester tester, String label) async {
  await act(
    tester,
    () => tester.tap(
      find.descendant(
        of: find.byType(AppNavigation),
        matching: find.text('Profile'),
      ),
    ),
  );
  expect(find.byType(ProfileScreen), findsOneWidget);

  final row = find.text(label);
  await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
  await tester.pump(const Duration(milliseconds: 100));
  await act(tester, () => tester.tap(row));
}

void main() {
  testWidgets(
    'Appearance settings: switching theme mode persists dark, light and system',
    (tester) async {
      final db = await signedInDatabase();
      final haptics = FakeHaptics();
      await pumpApp(tester, db, haptics: haptics);
      await _openSettingsRow(tester, 'Appearance');

      expect(find.byType(AppearanceSettingsScreen), findsOneWidget);
      expect(find.byKey(const Key('appearance_theme_preview')), findsOneWidget);

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('appearance_theme_dark'))),
      );
      expect(
        (await DriftSettingsRepository(db).get()).themeMode,
        AppThemeMode.dark,
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('appearance_theme_light'))),
      );
      expect(
        (await DriftSettingsRepository(db).get()).themeMode,
        AppThemeMode.light,
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      await act(
        tester,
        () => tester.tap(find.byKey(const Key('appearance_theme_system'))),
      );
      expect(
        (await DriftSettingsRepository(db).get()).themeMode,
        AppThemeMode.system,
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      expect(haptics.calls, contains('selection'));

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'Appearance settings: toggling Quick Ball and resetting position persist',
    (tester) async {
      final db = await signedInDatabase();
      await DriftSettingsRepository(
        db,
      ).setQuickBallPosition(QuickBallSide.left, 250);
      await pumpApp(tester, db);
      await _openSettingsRow(tester, 'Appearance');

      final toggle = find.byKey(const Key('appearance_quick_ball_switch'));
      await Scrollable.ensureVisible(tester.element(toggle), alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<Switch>(toggle).value, isTrue);

      await act(tester, () => tester.tap(toggle));
      expect(tester.widget<Switch>(toggle).value, isFalse);
      expect(
        (await DriftSettingsRepository(db).get()).quickBallEnabled,
        isFalse,
      );

      await act(tester, () => tester.tap(toggle));
      expect(tester.widget<Switch>(toggle).value, isTrue);
      expect(
        (await DriftSettingsRepository(db).get()).quickBallEnabled,
        isTrue,
      );

      final reset = find.byKey(const Key('appearance_reset_quick_ball'));
      await Scrollable.ensureVisible(tester.element(reset), alignment: 0.5);
      await tester.pump(const Duration(milliseconds: 100));
      await act(tester, () => tester.tap(reset));

      expect(find.text('Quick Ball position reset'), findsOneWidget);
      final saved = await DriftSettingsRepository(db).get();
      expect(saved.quickBallSide, QuickBallSide.right);
      expect(saved.quickBallYPermille, 700);

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'Notification settings: master switch requests permission and reschedules',
    (tester) async {
      final db = await signedInDatabase();
      final notifications = _TrackingNotificationGateway();
      await pumpApp(tester, db, notifications: notifications);
      await _openSettingsRow(tester, 'Notifications');

      expect(find.byType(NotificationSettingsScreen), findsOneWidget);
      expect(
        find.text(
          'Notifications never show amounts and stay hidden on your lock screen.',
        ),
        findsOneWidget,
      );

      final master = find.byKey(const Key('notifications_master_switch'));
      expect(tester.widget<Switch>(master).value, isTrue);

      // Turn OFF: persists false and cancels scheduled reminders.
      final cancelsBefore = notifications.cancelCalls;
      await act(tester, () => tester.tap(master));
      expect(tester.widget<Switch>(master).value, isFalse);
      expect(
        (await DriftSettingsRepository(db).get()).notificationsEnabled,
        isFalse,
      );
      expect(notifications.cancelCalls, greaterThan(cancelsBefore));

      // Turn ON when OS refuses permission: shows SnackBar and stays off.
      notifications.grant = false;
      await act(tester, () => tester.tap(master));
      expect(notifications.permissionRequests, 1);
      expect(tester.widget<Switch>(master).value, isFalse);
      expect(
        (await DriftSettingsRepository(db).get()).notificationsEnabled,
        isFalse,
      );
      expect(
        find.text(
          'Enable notifications in your device settings to receive reminders.',
        ),
        findsOneWidget,
      );

      // Turn ON when OS grants permission: persists true and schedules reminders.
      notifications.grant = true;
      final schedulesBefore = notifications.scheduleCalls;
      await act(tester, () => tester.tap(master));
      expect(notifications.permissionRequests, 2);
      expect(tester.widget<Switch>(master).value, isTrue);
      expect(
        (await DriftSettingsRepository(db).get()).notificationsEnabled,
        isTrue,
      );
      expect(notifications.scheduleCalls, greaterThan(schedulesBefore));

      await disposeApp(tester, db);
    },
  );

  testWidgets(
    'Notification settings: budget alerts, backup interval and bill reminders link',
    (tester) async {
      final db = await signedInDatabase();
      final notifications = _TrackingNotificationGateway();
      await pumpApp(tester, db, notifications: notifications);
      await _openSettingsRow(tester, 'Notifications');

      // Toggle budget alerts off and back on.
      final budgetSwitch = find.byKey(
        const Key('notifications_budget_alerts_switch'),
      );
      expect(tester.widget<Switch>(budgetSwitch).value, isTrue);
      await act(tester, () => tester.tap(budgetSwitch));
      expect(
        (await DriftSettingsRepository(db).get()).budgetAlertsEnabled,
        isFalse,
      );

      // Change backup reminder interval and verify reschedule.
      final schedulesBefore = notifications.scheduleCalls;
      await act(
        tester,
        () => tester.tap(
          find.byKey(const Key('notifications_backup_reminder_tile')),
        ),
      );
      expect(
        find.byKey(const Key('backup_reminder_option_14')),
        findsOneWidget,
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('backup_reminder_option_14'))),
      );

      expect(find.text('Every 14 days'), findsOneWidget);
      expect((await DriftSettingsRepository(db).get()).backupReminderDays, 14);
      expect(notifications.scheduleCalls, greaterThan(schedulesBefore));

      // Turn backup reminder off (0 days).
      await act(
        tester,
        () => tester.tap(
          find.byKey(const Key('notifications_backup_reminder_tile')),
        ),
      );
      await act(
        tester,
        () => tester.tap(find.byKey(const Key('backup_reminder_option_0'))),
      );
      expect(find.text('Off'), findsOneWidget);
      expect((await DriftSettingsRepository(db).get()).backupReminderDays, 0);

      // Bill reminders row opens RecurringScreen.
      await act(
        tester,
        () => tester.tap(
          find.byKey(const Key('notifications_bill_reminders_tile')),
        ),
      );
      expect(find.byType(RecurringScreen), findsOneWidget);

      await disposeApp(tester, db);
    },
  );
}
