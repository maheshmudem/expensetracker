import 'dart:async';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/logging/app_logger.dart';
import 'package:expensetracker/core/platform/notification_gateway.dart';
import 'package:expensetracker/core/platform/planned_reminder.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/backup/application/backup_status_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/reminders/domain/budget_alerts.dart';
import 'package:expensetracker/features/reminders/domain/reminder_planner.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Schedules or cancels local bill and backup reminders.
final reminderSchedulerProvider = Provider<ReminderScheduler>(
  ReminderScheduler.new,
);

/// Coordinates [ReminderPlanner] with [NotificationGateway].
class ReminderScheduler {
  /// Creates the scheduler.
  ReminderScheduler(this._ref);

  final Ref _ref;

  /// Recomputes and replaces every scheduled local notification.
  ///
  /// Cancels all notifications when reminders are disabled in settings.
  Future<void> reschedule() async {
    final settings = await _ref.read(settingsRepositoryProvider).get();
    final gateway = _ref.read(notificationGatewayProvider);
    if (!settings.notificationsEnabled) {
      try {
        await gateway.cancelAll();
      } on Object catch (error) {
        AppLogger.error('Cancel reminders failed: ${error.runtimeType}');
      }
      return;
    }
    final rules = await _ref.read(recurringRepositoryProvider).getAll();
    final backup = await _ref.read(backupStatusRepositoryProvider).get();
    final reminders = ReminderPlanner.plan(
      now: clock.now(),
      rules: rules,
      backup: backup,
      backupReminderDays: settings.backupReminderDays,
      enabled: true,
    );
    try {
      await gateway.scheduleAll(reminders);
    } on Object catch (error) {
      AppLogger.error('Schedule reminders failed: ${error.runtimeType}');
    }
  }
}

/// Active in-app budget threshold alerts, updated via [BudgetAlertController.onStatus].
final budgetAlertControllerProvider =
    NotifierProvider<BudgetAlertController, List<BudgetAlert>>(
      BudgetAlertController.new,
    );

/// Tracks monthly budget status transitions and triggers level-up alerts.
class BudgetAlertController extends Notifier<List<BudgetAlert>> {
  final Map<YearMonth, List<CategoryBudgetStatus>> _previousByMonth = {};

  @override
  List<BudgetAlert> build() {
    // Reset baseline and clear banners whenever the database is reopened
    // (after a restore or erase) so old rows do not trigger false alerts.
    ref.watch(databaseProvider);
    _previousByMonth.clear();
    return const [];
  }

  /// Records a new [statuses] emission for [month] and returns any new
  /// upward threshold crossings.
  ///
  /// The first emission for a given [month] only establishes the baseline and
  /// emits nothing.
  List<BudgetAlert> onStatus(
    YearMonth month,
    List<CategoryBudgetStatus> statuses,
  ) {
    final previous = _previousByMonth[month];
    _previousByMonth[month] = List.of(statuses);
    if (previous == null) return const [];

    final alerts = BudgetAlerts.levelUps(previous, statuses);
    if (alerts.isEmpty) return const [];

    final settings = ref.read(settingsProvider).value ?? AppSettings.defaults;
    if (!settings.budgetAlertsEnabled) return const [];

    if (settings.notificationsEnabled) {
      final gateway = ref.read(notificationGatewayProvider);
      final now = clock.now();
      for (final alert in alerts) {
        unawaited(
          gateway
              .showNow(
                PlannedReminder(
                  id: ReminderPlanner.stableId(
                    'budget:${month.key}:${alert.category.id}:${alert.state.name}',
                  ),
                  at: now,
                  title: alert.state == BudgetState.over
                      ? 'Over budget'
                      : 'Budget warning',
                  body: alert.message,
                ),
              )
              .catchError((Object error) {
                AppLogger.error(
                  'Show budget alert failed: ${error.runtimeType}',
                );
              }),
        );
      }
    }

    final merged = <String, BudgetAlert>{
      for (final existing in state) existing.category.id: existing,
      for (final fresh in alerts) fresh.category.id: fresh,
    };
    state = merged.values.toList(growable: false);
    return alerts;
  }

  /// Dismisses the active in-app banner for [categoryId].
  void dismiss(String categoryId) {
    state = [
      for (final alert in state)
        if (alert.category.id != categoryId) alert,
    ];
  }
}
