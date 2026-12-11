import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/recurring/data/drift_recurring_repository.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Recurring rule storage and materialisation.
final recurringRepositoryProvider = Provider<RecurringRepository>(
  (ref) => DriftRecurringRepository(ref.watch(appDatabaseProvider)),
);

/// Every recurring rule, active first then paused.
final recurringRulesProvider = StreamProvider<List<RecurringRule>>(
  (ref) => ref.watch(recurringRepositoryProvider).watchAll(),
);

/// Occurrences of active rules in the next 7 days from today, sorted by date.
final upcomingRecurringProvider = StreamProvider<List<UpcomingOccurrence>>((
  ref,
) {
  final today = ref.watch(todayProvider);
  final end = LocalDate.addDays(today, 7);
  return ref.watch(recurringRepositoryProvider).watchAll().map((rules) {
    final items = <UpcomingOccurrence>[];
    for (final rule in rules) {
      if (rule.isPaused) continue;
      final dates = Recurrence.occurrencesInWindow(
        nextDate: rule.nextDate,
        frequency: rule.frequency,
        interval: rule.interval,
        anchorDay: rule.anchorDay,
        endDate: rule.endDate,
        fromDate: today,
        toDateInclusive: end,
      );
      for (final date in dates) {
        items.add(UpcomingOccurrence(rule: rule, date: date));
      }
    }
    items.sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.rule.title.compareTo(b.rule.title);
    });
    return items;
  });
});

/// Total monthly cost and count of active recurring expenses (subscriptions).
final subscriptionsSummaryProvider = Provider<AsyncValue<SubscriptionSummary>>((
  ref,
) {
  return ref.watch(recurringRulesProvider).whenData((rules) {
    var total = 0;
    var count = 0;
    for (final rule in rules) {
      if (rule.isPaused || rule.isEnded || !rule.isSubscription) continue;
      total += rule.monthlyEquivalentMinor;
      count++;
    }
    return SubscriptionSummary(monthlyTotalMinor: total, count: count);
  });
});
