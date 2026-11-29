import 'package:intl/intl.dart';

/// Helpers for calendar dates stored as `YYYY-MM-DD` text.
///
/// A transaction keeps the calendar date the user saw when entering it.
/// All period maths ("this month", "last 14 days") runs on these strings so
/// that changing the phone's timezone never moves a transaction to another
/// month.
abstract final class LocalDate {
  /// `YYYY-MM-DD` for the calendar day of [dateTime].
  static String of(DateTime dateTime) {
    final y = dateTime.year.toString().padLeft(4, '0');
    final m = dateTime.month.toString().padLeft(2, '0');
    final d = dateTime.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Local midnight [DateTime] for a `YYYY-MM-DD` string.
  static DateTime parse(String localDate) {
    final parts = localDate.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  /// [localDate] shifted by [days] (may be negative).
  static String addDays(String localDate, int days) {
    final date = parse(localDate);
    return of(DateTime(date.year, date.month, date.day + days));
  }

  /// Every date from [from] to [to], both inclusive.
  static List<String> range(String from, String to) {
    final result = <String>[];
    var current = from;
    while (current.compareTo(to) <= 0) {
      result.add(current);
      current = addDays(current, 1);
    }
    return result;
  }

  /// `Today · 9:41 AM`, `Yesterday · 9:41 AM` or `Jul 24 · 9:41 AM`.
  static String relativeLabel(DateTime occurredAt, DateTime now) {
    final day = of(occurredAt);
    final time = DateFormat('h:mm a').format(occurredAt);
    if (day == of(now)) return 'Today · $time';
    if (day == addDays(of(now), -1)) return 'Yesterday · $time';
    return '${DateFormat('MMM d').format(occurredAt)} · $time';
  }
}

/// A calendar month, for example July 2026.
class YearMonth implements Comparable<YearMonth> {
  /// Creates a month; [month] is 1-12.
  const YearMonth(this.year, this.month)
    : assert(month >= 1 && month <= 12, 'month must be 1-12');

  /// The month containing [dateTime].
  factory YearMonth.of(DateTime dateTime) =>
      YearMonth(dateTime.year, dateTime.month);

  /// Parses `YYYY-MM` (also accepts a full `YYYY-MM-DD`).
  factory YearMonth.parse(String text) => YearMonth(
    int.parse(text.substring(0, 4)),
    int.parse(text.substring(5, 7)),
  );

  /// Calendar year.
  final int year;

  /// Month number, 1-12.
  final int month;

  /// `YYYY-MM`, the form stored in `budgets.effective_from`.
  String get key =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';

  /// First day, `YYYY-MM-01`. Inclusive lower bound for queries.
  String get startDate => '$key-01';

  /// First day of the following month. Exclusive upper bound for queries.
  String get endDateExclusive => next.startDate;

  /// Number of days in this month.
  int get dayCount => DateTime(year, month + 1, 0).day;

  /// The following month.
  YearMonth get next => addMonths(1);

  /// The preceding month.
  YearMonth get previous => addMonths(-1);

  /// This month shifted by [count] months (may be negative).
  YearMonth addMonths(int count) {
    final index = year * 12 + (month - 1) + count;
    return YearMonth(index ~/ 12, index % 12 + 1);
  }

  /// `Jul`.
  String get shortLabel => DateFormat('MMM').format(DateTime(year, month));

  /// `July 2026`.
  String get longLabel => DateFormat('MMMM yyyy').format(DateTime(year, month));

  @override
  int compareTo(YearMonth other) => key.compareTo(other.key);

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => key;
}
