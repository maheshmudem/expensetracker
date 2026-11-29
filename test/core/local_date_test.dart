import 'package:expensetracker/core/time/local_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalDate', () {
    test('formats and parses round trip', () {
      expect(LocalDate.of(DateTime(2026, 7, 4, 23, 59)), '2026-07-04');
      expect(LocalDate.parse('2026-07-04'), DateTime(2026, 7, 4));
    });

    test('adds days across month and year boundaries', () {
      expect(LocalDate.addDays('2026-01-31', 1), '2026-02-01');
      expect(LocalDate.addDays('2026-01-01', -1), '2025-12-31');
      expect(LocalDate.addDays('2024-02-28', 1), '2024-02-29');
      expect(LocalDate.addDays('2026-07-26', -13), '2026-07-13');
    });

    test('range is inclusive on both ends', () {
      expect(LocalDate.range('2026-02-27', '2026-03-01'), [
        '2026-02-27',
        '2026-02-28',
        '2026-03-01',
      ]);
      expect(LocalDate.range('2026-07-13', '2026-07-26'), hasLength(14));
    });

    test('relative label', () {
      final now = DateTime(2026, 7, 26, 14, 30);
      expect(
        LocalDate.relativeLabel(DateTime(2026, 7, 26, 11, 20), now),
        'Today · 11:20 AM',
      );
      expect(
        LocalDate.relativeLabel(DateTime(2026, 7, 25, 23, 59), now),
        'Yesterday · 11:59 PM',
      );
      expect(
        LocalDate.relativeLabel(DateTime(2026, 7, 24, 9, 5), now),
        'Jul 24 · 9:05 AM',
      );
    });
  });

  group('YearMonth', () {
    test('keys and half-open bounds', () {
      const july = YearMonth(2026, 7);
      expect(july.key, '2026-07');
      expect(july.startDate, '2026-07-01');
      expect(july.endDateExclusive, '2026-08-01');
      expect(const YearMonth(2026, 12).endDateExclusive, '2027-01-01');
    });

    test('month arithmetic crosses years', () {
      expect(const YearMonth(2026, 1).previous, const YearMonth(2025, 12));
      expect(const YearMonth(2026, 12).next, const YearMonth(2027, 1));
      expect(const YearMonth(2026, 7).addMonths(-5), const YearMonth(2026, 2));
      expect(
        const YearMonth(2026, 2).addMonths(-14),
        const YearMonth(2024, 12),
      );
    });

    test('day counts including leap years', () {
      expect(const YearMonth(2026, 2).dayCount, 28);
      expect(const YearMonth(2024, 2).dayCount, 29);
      expect(const YearMonth(2026, 7).dayCount, 31);
    });

    test('parse, labels and ordering', () {
      expect(YearMonth.parse('2026-07-26'), const YearMonth(2026, 7));
      expect(YearMonth.of(DateTime(2026, 7, 26)), const YearMonth(2026, 7));
      expect(const YearMonth(2026, 7).shortLabel, 'Jul');
      expect(const YearMonth(2026, 7).longLabel, 'July 2026');
      expect(
        const YearMonth(2025, 12).compareTo(const YearMonth(2026, 1)),
        lessThan(0),
      );
    });
  });
}
