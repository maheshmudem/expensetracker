import 'dart:ui' show Color;

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';

final RegExp _isoDate = RegExp(r'^\d{4}-\d{2}-\d{2}$');

bool _isValidIsoDate(String value) {
  if (!_isoDate.hasMatch(value)) return false;
  return LocalDate.of(LocalDate.parse(value)) == value;
}

/// How often a recurring rule repeats. Stored as its [name].
enum Frequency {
  /// Every N days.
  daily('Daily'),

  /// Every N weeks.
  weekly('Weekly'),

  /// Every N calendar months, anchored on `anchorDay`.
  monthly('Monthly'),

  /// Every N calendar years, anchored on `anchorDay`.
  yearly('Yearly');

  const Frequency(this.label);

  /// Display name.
  final String label;

  /// Parses the stored text; unknown values fall back to [monthly].
  static Frequency parse(String value) => Frequency.values.firstWhere(
    (f) => f.name == value,
    orElse: () => Frequency.monthly,
  );
}

/// Pure calendar date and cost maths for recurring rules.
abstract final class Recurrence {
  /// Next scheduled date after [date] for [f] and [interval].
  ///
  /// Monthly and yearly rules keep [anchorDay], clamped to the target month's
  /// length (Jan 31 -> Feb 28/29 -> Mar 31; Feb 29 -> Feb 28 -> Feb 29).
  static String nextDate(
    String date,
    Frequency f,
    int interval,
    int anchorDay,
  ) {
    final step = interval < 1 ? 1 : interval;
    switch (f) {
      case Frequency.daily:
        return LocalDate.addDays(date, step);
      case Frequency.weekly:
        return LocalDate.addDays(date, 7 * step);
      case Frequency.monthly:
        final target = YearMonth.parse(date).addMonths(step);
        return _clampedDate(target, anchorDay);
      case Frequency.yearly:
        final current = YearMonth.parse(date);
        final target = YearMonth(current.year + step, current.month);
        return _clampedDate(target, anchorDay);
    }
  }

  /// Normalised monthly cost in minor units, using integer arithmetic only.
  static int monthlyEquivalentMinor(
    int amountMinor,
    Frequency f,
    int interval,
  ) {
    final step = interval < 1 ? 1 : interval;
    return switch (f) {
      Frequency.daily => (amountMinor * 365 + 6 * step) ~/ (12 * step),
      Frequency.weekly => (amountMinor * 52 + 6 * step) ~/ (12 * step),
      Frequency.monthly => (amountMinor + step ~/ 2) ~/ step,
      Frequency.yearly => (amountMinor + 6 * step) ~/ (12 * step),
    };
  }

  /// Every occurrence starting from [nextDate] that falls inside
  /// `[fromDate, toDateInclusive]` (and on or before [endDate], if set).
  static List<String> occurrencesInWindow({
    required String nextDate,
    required Frequency frequency,
    required int interval,
    required int anchorDay,
    required String fromDate,
    required String toDateInclusive,
    String? endDate,
    int cap = 400,
  }) {
    if (fromDate.compareTo(toDateInclusive) > 0) return const [];
    final results = <String>[];
    var current = nextDate;
    var steps = 0;

    while (steps < cap && current.compareTo(fromDate) < 0) {
      if (endDate != null && current.compareTo(endDate) > 0) return const [];
      current = Recurrence.nextDate(current, frequency, interval, anchorDay);
      steps++;
    }

    while (results.length < cap &&
        current.compareTo(toDateInclusive) <= 0 &&
        (endDate == null || current.compareTo(endDate) <= 0)) {
      results.add(current);
      current = Recurrence.nextDate(current, frequency, interval, anchorDay);
    }
    return results;
  }

  static String _clampedDate(YearMonth ym, int anchorDay) {
    final maxDay = ym.dayCount;
    final day = anchorDay < 1 ? 1 : (anchorDay > maxDay ? maxDay : anchorDay);
    return '${ym.key}-${day.toString().padLeft(2, '0')}';
  }
}

/// A saved recurring transaction rule joined with account and category names.
class RecurringRule {
  /// Creates a recurring rule.
  const RecurringRule({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.accountId,
    required this.accountName,
    required this.frequency,
    required this.interval,
    required this.anchorDay,
    required this.startDate,
    required this.nextDate,
    required this.isPaused,
    this.transferAccountId,
    this.transferAccountName,
    this.categoryId,
    this.categoryName,
    this.iconKey,
    this.colorArgb,
    this.merchant,
    this.note,
    this.endDate,
    this.remindDaysBefore,
  });

  /// Primary key.
  final String id;

  /// Expense, income or transfer.
  final TransactionType type;

  /// Always positive, in minor units.
  final int amountMinor;

  /// Source (or receiving, for income) account.
  final String accountId;

  /// Name of [accountId].
  final String accountName;

  /// Destination account, transfers only.
  final String? transferAccountId;

  /// Name of [transferAccountId].
  final String? transferAccountName;

  /// Category; `null` for transfers.
  final String? categoryId;

  /// Name of [categoryId].
  final String? categoryName;

  /// Icon key of the category.
  final String? iconKey;

  /// Colour of the category as ARGB.
  final int? colorArgb;

  /// Payee or source.
  final String? merchant;

  /// Free text.
  final String? note;

  /// Daily, weekly, monthly or yearly.
  final Frequency frequency;

  /// Step size in [frequency] units (1-365).
  final int interval;

  /// Anchor day of month (1-31) preserved across short months.
  final int anchorDay;

  /// First scheduled date, `YYYY-MM-DD`.
  final String startDate;

  /// First date not yet materialised, `YYYY-MM-DD`.
  final String nextDate;

  /// Optional inclusive last date, `YYYY-MM-DD`.
  final String? endDate;

  /// Optional reminder lead time in days (0-30).
  final int? remindDaysBefore;

  /// Whether automatic materialisation and reminders are paused.
  final bool isPaused;

  /// Best title for a list row or reminder.
  String get title {
    final text = merchant?.trim();
    if (text != null && text.isNotEmpty) return text;
    if (type == TransactionType.transfer) {
      return '$accountName → ${transferAccountName ?? ''}';
    }
    return categoryName ?? type.label;
  }

  /// Whether this rule is a recurring expense / subscription.
  bool get isSubscription => type == TransactionType.expense;

  /// Monthly-equivalent amount in minor units.
  int get monthlyEquivalentMinor =>
      Recurrence.monthlyEquivalentMinor(amountMinor, frequency, interval);

  /// Whether [nextDate] has passed [endDate].
  bool get isEnded => endDate != null && nextDate.compareTo(endDate!) > 0;

  /// Category colour, or a neutral grey for transfers.
  Color get color => Color(colorArgb ?? 0xFF546E7A);
}

/// One scheduled occurrence of a [RecurringRule] on [date].
class UpcomingOccurrence {
  /// Creates an upcoming occurrence.
  const UpcomingOccurrence({required this.rule, required this.date});

  /// The originating rule.
  final RecurringRule rule;

  /// Scheduled date, `YYYY-MM-DD`.
  final String date;
}

/// Aggregate monthly cost of active recurring expenses.
class SubscriptionSummary {
  /// Creates a summary.
  const SubscriptionSummary({
    required this.monthlyTotalMinor,
    required this.count,
  });

  /// Sum of monthly-equivalent amounts of active expense rules.
  final int monthlyTotalMinor;

  /// Number of active expense rules.
  final int count;
}

/// Editable fields of a recurring rule, before validation.
class RecurringDraft {
  /// Creates a draft.
  const RecurringDraft({
    required this.type,
    required this.amountMinor,
    required this.accountId,
    required this.frequency,
    required this.startDate,
    this.interval = 1,
    this.transferAccountId,
    this.categoryId,
    this.merchant,
    this.note,
    this.endDate,
    this.remindDaysBefore,
  });

  /// Expense, income or transfer.
  final TransactionType type;

  /// Amount in minor units.
  final int amountMinor;

  /// Source (or receiving, for income) account.
  final String accountId;

  /// Destination account, transfers only.
  final String? transferAccountId;

  /// Category, required unless this is a transfer.
  final String? categoryId;

  /// Payee or source.
  final String? merchant;

  /// Free text.
  final String? note;

  /// Repeat cadence.
  final Frequency frequency;

  /// Repeat step (1-365).
  final int interval;

  /// First date, `YYYY-MM-DD`.
  final String startDate;

  /// Optional inclusive last date, `YYYY-MM-DD`.
  final String? endDate;

  /// Optional reminder lead days (0-30).
  final int? remindDaysBefore;

  /// Checks business rules that do not need the database.
  ValidationFailure? validate() {
    if (amountMinor <= 0) {
      return const ValidationFailure(
        'Enter an amount greater than zero.',
        field: 'amount',
      );
    }
    if (type == TransactionType.transfer) {
      if (transferAccountId == null || transferAccountId == accountId) {
        return const ValidationFailure(
          'Choose two different accounts for a transfer.',
          field: 'account',
        );
      }
    } else if (categoryId == null) {
      return const ValidationFailure(
        'Please select a category.',
        field: 'category',
      );
    }
    if ((merchant?.length ?? 0) > 80) {
      return const ValidationFailure(
        'The name is too long (80 characters maximum).',
        field: 'merchant',
      );
    }
    if ((note?.length ?? 0) > 500) {
      return const ValidationFailure(
        'The note is too long (500 characters maximum).',
        field: 'note',
      );
    }
    if (interval < 1 || interval > 365) {
      return const ValidationFailure(
        'Choose an interval between 1 and 365.',
        field: 'interval',
      );
    }
    if (!_isValidIsoDate(startDate)) {
      return const ValidationFailure(
        'Choose a valid start date.',
        field: 'startDate',
      );
    }
    if (endDate != null) {
      if (!_isValidIsoDate(endDate!)) {
        return const ValidationFailure(
          'Choose a valid end date.',
          field: 'endDate',
        );
      }
      if (endDate!.compareTo(startDate) < 0) {
        return const ValidationFailure(
          'End date must be on or after the start date.',
          field: 'endDate',
        );
      }
    }
    if (remindDaysBefore != null &&
        (remindDaysBefore! < 0 || remindDaysBefore! > 30)) {
      return const ValidationFailure(
        'Choose a reminder between 0 and 30 days before.',
        field: 'remindDaysBefore',
      );
    }
    return null;
  }
}

/// Reads, writes and materialises recurring transaction rules.
abstract interface class RecurringRepository {
  /// Every rule, active first then paused, ordered by next due date.
  Stream<List<RecurringRule>> watchAll();

  /// One-shot read of every rule, active first then paused.
  Future<List<RecurringRule>> getAll();

  /// One rule by id, or `null` when it does not exist.
  Future<RecurringRule?> getById(String id);

  /// Validates and creates a new recurring rule; returns its id.
  Future<Result<String>> create(RecurringDraft draft);

  /// Validates and updates an existing rule, recomputing its schedule if changed.
  Future<Result<void>> update(String id, RecurringDraft draft);

  /// Pauses or resumes automatic materialisation for a rule.
  Future<Result<void>> setPaused(String id, {required bool paused});

  /// Deletes a rule while keeping transactions it already generated.
  Future<Result<void>> delete(String id);

  /// Inserts due transactions up to and including [today]; returns the number
  /// inserted. Safe to call repeatedly.
  Future<int> materializeDue(String today);
}
