import 'dart:convert';

import 'package:expensetracker/core/platform/planned_reminder.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/backup/domain/backup_status.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';

/// Pure planner that turns recurring rules and backup status into local
/// notifications for the next horizon.
///
/// Titles and bodies never include monetary figures so nothing sensitive can
/// appear on the lock screen.
abstract final class ReminderPlanner {
  /// Deterministic 31-bit positive notification id derived from [key] using
  /// FNV-1a (never relies on `String.hashCode`).
  static int stableId(String key) {
    var hash = 0x811c9dc5;
    for (final byte in utf8.encode(key)) {
      hash ^= byte;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    final positive = hash & 0x7FFFFFFF;
    return positive == 0 ? 1 : positive;
  }

  /// Plans all future reminders within [horizonDays] from [now].
  static List<PlannedReminder> plan({
    required DateTime now,
    required List<RecurringRule> rules,
    required BackupStatus? backup,
    required int backupReminderDays,
    required bool enabled,
    int horizonDays = 30,
  }) {
    if (!enabled) return const [];

    final today = LocalDate.of(now);
    final horizonEnd = LocalDate.addDays(today, horizonDays);
    final planned = <PlannedReminder>[];

    for (final rule in rules) {
      if (rule.isPaused || rule.remindDaysBefore == null) continue;
      final lead = rule.remindDaysBefore!;
      final dueDates = Recurrence.occurrencesInWindow(
        nextDate: rule.nextDate,
        frequency: rule.frequency,
        interval: rule.interval,
        anchorDay: rule.anchorDay,
        endDate: rule.endDate,
        fromDate: today,
        toDateInclusive: LocalDate.addDays(horizonEnd, lead),
      );
      for (final dueDate in dueDates) {
        final remindDate = LocalDate.addDays(dueDate, -lead);
        if (remindDate.compareTo(horizonEnd) > 0) continue;
        final parsed = LocalDate.parse(remindDate);
        final at = DateTime(parsed.year, parsed.month, parsed.day, 9);
        if (!at.isAfter(now)) continue;

        final title = switch (rule.type) {
          TransactionType.expense => 'Upcoming bill',
          TransactionType.income => 'Upcoming income',
          TransactionType.transfer => 'Upcoming transfer',
        };
        final when = switch (lead) {
          0 => 'today',
          1 => 'tomorrow',
          _ => 'in $lead days',
        };
        planned.add(
          PlannedReminder(
            id: stableId('recurring:${rule.id}:$dueDate'),
            at: at,
            title: title,
            body: '${rule.title} is due $when',
          ),
        );
      }
    }

    if (backup != null && backupReminderDays > 0) {
      final refDate = LocalDate.of(backup.lastBackupAt ?? backup.installedAt);
      final dueDate = LocalDate.addDays(refDate, backupReminderDays);
      DateTime? at;
      if (dueDate.compareTo(today) <= 0) {
        final todayAt10 = DateTime(now.year, now.month, now.day, 10);
        at = todayAt10.isAfter(now)
            ? todayAt10
            : DateTime(now.year, now.month, now.day + 1, 10);
      } else if (dueDate.compareTo(horizonEnd) <= 0) {
        final parsed = LocalDate.parse(dueDate);
        at = DateTime(parsed.year, parsed.month, parsed.day, 10);
      }

      if (at != null && at.isAfter(now)) {
        planned.add(
          PlannedReminder(
            id: stableId('backup:reminder'),
            at: at,
            title: 'Backup reminder',
            body: 'Back up your ExpenseTracker data to keep it safe.',
          ),
        );
      }
    }

    planned.sort((a, b) {
      final byTime = a.at.compareTo(b.at);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });
    return planned;
  }
}
