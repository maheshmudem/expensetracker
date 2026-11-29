import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MoneyParser', () {
    test('parses whole and decimal amounts exactly', () {
      expect(MoneyParser.tryParse('12'), 1200);
      expect(MoneyParser.tryParse('12.5'), 1250);
      expect(MoneyParser.tryParse('12.05'), 1205);
      expect(MoneyParser.tryParse('.5'), 50);
      expect(MoneyParser.tryParse('5.'), 500);
      expect(MoneyParser.tryParse(' 1,234.50 '), 123450);
      expect(MoneyParser.tryParse('0'), 0);
    });

    test('does not suffer from binary floating point', () {
      // 73.42 * 100 is 7342.000000000001 as a double; 0.29 * 100 is 28.99.
      expect(MoneyParser.tryParse('73.42'), 7342);
      expect(MoneyParser.tryParse('0.29'), 29);
      expect(MoneyParser.tryParse('4.35'), 435);
    });

    test('rejects invalid input', () {
      for (final input in [
        '',
        ' ',
        '.',
        'abc',
        '-5',
        '1.234',
        '1.2.3',
        '1e3',
      ]) {
        expect(MoneyParser.tryParse(input), isNull, reason: input);
      }
    });

    test('respects currencies without decimals', () {
      expect(MoneyParser.tryParse('500', decimalDigits: 0), 500);
      expect(MoneyParser.tryParse('500.5', decimalDigits: 0), isNull);
    });

    test('rejects amounts above the maximum', () {
      expect(MoneyParser.tryParse('999999999.99'), MoneyParser.maxMinor);
      expect(MoneyParser.tryParse('1000000000.00'), isNull);
    });
  });

  group('MoneyFormatter', () {
    final usd = MoneyFormatter(Currency.usd);

    test('formats with symbol, grouping and decimals', () {
      expect(usd.format(663134), r'$6,631.34');
      expect(usd.format(5), r'$0.05');
      expect(usd.format(0), r'$0.00');
      expect(usd.format(-4534), r'-$45.34');
    });

    test('formats whole, signed and plain variants', () {
      expect(usd.formatWhole(118465), r'$1,185');
      expect(usd.formatSigned(8790), r'+$87.90');
      expect(usd.formatSigned(-8790), r'-$87.90');
      expect(usd.formatPlain(123450), '1234.50');
      expect(usd.formatPlain(-5), '-0.05');
    });

    test('handles other currencies', () {
      expect(
        MoneyFormatter(Currency.byCode('INR')).format(150000),
        '₹1,500.00',
      );
      final jpy = MoneyFormatter(Currency.byCode('JPY'));
      expect(jpy.format(1500), '¥1,500');
      expect(jpy.formatPlain(1500), '1500');
    });

    test('unknown currency code falls back to USD', () {
      expect(Currency.byCode('XXX'), Currency.usd);
    });
  });
}
