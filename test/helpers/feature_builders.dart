import 'dart:async';

import 'package:expensetracker/core/platform/notification_gateway.dart';
import 'package:expensetracker/core/platform/planned_reminder.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

/// Listens to [provider] (closed on test teardown) and returns its first
/// emitted data value.
///
/// Riverpod 3 pauses `StreamProvider` subscriptions that have no active
/// listener; keeping a listener active lets Drift streams emit immediately.
Future<T> firstAsyncData<T>(
  ProviderContainer container,
  ProviderListenable<AsyncValue<T>> provider,
) {
  final completer = Completer<T>();
  final sub = container.listen<AsyncValue<T>>(provider, (_, next) {
    if (next case AsyncData(:final value) when !completer.isCompleted) {
      completer.complete(value);
    } else if (next case AsyncError(
      :final error,
      :final stackTrace,
    ) when !completer.isCompleted) {
      completer.completeError(error, stackTrace);
    }
  }, fireImmediately: true);
  addTearDown(sub.close);
  return completer.future;
}

/// [NotificationGateway] double for pure unit / provider tests.
class RecordingNotificationGateway implements NotificationGateway {
  /// Answer returned by [requestPermission].
  bool grant = true;

  /// Latest reminders passed to [scheduleAll].
  List<PlannedReminder> scheduled = const [];

  /// Every reminder passed to [showNow], in order.
  final List<PlannedReminder> shown = [];

  /// Count of [scheduleAll] invocations.
  int scheduleCalls = 0;

  /// Count of [cancelAll] invocations.
  int cancelCalls = 0;

  @override
  Future<bool> requestPermission() async => grant;

  @override
  Future<void> scheduleAll(List<PlannedReminder> reminders) async {
    scheduleCalls++;
    scheduled = List.of(reminders);
  }

  @override
  Future<void> showNow(PlannedReminder reminder) async => shown.add(reminder);

  @override
  Future<void> cancelAll() async {
    cancelCalls++;
    scheduled = const [];
  }
}

/// Builds a recurring expense draft with sensible defaults.
RecurringDraft recurringExpense(
  int amountMinor, {
  String categoryId = 'cat_bills',
  String accountId = 'acc_cash',
  Frequency frequency = Frequency.monthly,
  int interval = 1,
  String startDate = '2026-07-01',
  String? endDate,
  int? remindDaysBefore,
  String? merchant,
  String? note,
}) {
  return RecurringDraft(
    type: TransactionType.expense,
    amountMinor: amountMinor,
    accountId: accountId,
    categoryId: categoryId,
    frequency: frequency,
    interval: interval,
    startDate: startDate,
    endDate: endDate,
    remindDaysBefore: remindDaysBefore,
    merchant: merchant,
    note: note,
  );
}

/// Builds a recurring transfer draft.
RecurringDraft recurringTransfer(
  int amountMinor, {
  String from = 'acc_cash',
  String to = 'acc_savings',
  Frequency frequency = Frequency.monthly,
  int interval = 1,
  String startDate = '2026-07-01',
  String? endDate,
  int? remindDaysBefore,
}) {
  return RecurringDraft(
    type: TransactionType.transfer,
    amountMinor: amountMinor,
    accountId: from,
    transferAccountId: to,
    frequency: frequency,
    interval: interval,
    startDate: startDate,
    endDate: endDate,
    remindDaysBefore: remindDaysBefore,
  );
}

/// Builds a [GoalDraft] with sensible defaults.
GoalDraft goalDraft(
  String name, {
  int targetMinor = 100000,
  String? targetDate,
  String iconKey = 'savings',
  int colorArgb = 0xFF2E7D32,
}) {
  return GoalDraft(
    name: name,
    targetMinor: targetMinor,
    targetDate: targetDate,
    iconKey: iconKey,
    colorArgb: colorArgb,
  );
}

/// Builds a [TemplateDraft] with sensible defaults.
TemplateDraft templateDraft(
  String name, {
  TransactionType type = TransactionType.expense,
  int? amountMinor = 500,
  String? accountId = 'acc_cash',
  String? transferAccountId,
  String? categoryId = 'cat_food',
  String? merchant,
  String? note,
}) {
  return TemplateDraft(
    name: name,
    type: type,
    amountMinor: amountMinor,
    accountId: accountId,
    transferAccountId: transferAccountId,
    categoryId: type == TransactionType.transfer ? null : categoryId,
    merchant: merchant,
    note: note,
  );
}
