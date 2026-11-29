import 'package:expensetracker/core/money/currency.dart';
import 'package:intl/intl.dart';

/// Formats integer minor units for display in one [currency].
class MoneyFormatter {
  /// Creates a formatter for [currency].
  MoneyFormatter(this.currency)
    : _full = NumberFormat.currency(
        locale: 'en_US',
        symbol: currency.symbol,
        decimalDigits: currency.decimalDigits,
      ),
      _whole = NumberFormat.currency(
        locale: 'en_US',
        symbol: currency.symbol,
        decimalDigits: 0,
      );

  /// Currency used for the symbol and the number of decimals.
  final Currency currency;

  final NumberFormat _full;
  final NumberFormat _whole;

  /// Major-unit value of [minor]. Only for charts and display.
  double toMajor(int minor) => minor / currency.minorPerMajor;

  /// `$1,234.50`. Negative values render as `-$1,234.50`.
  String format(int minor) => _signed(minor, _full);

  /// `$1,235`: rounded to whole major units.
  String formatWhole(int minor) => _signed(minor, _whole);

  /// `+$12.00` / `-$12.00`: positive values carry a plus sign.
  String formatSigned(int minor) =>
      minor > 0 ? '+${format(minor)}' : format(minor);

  /// `1234.50` without symbol or grouping, for text fields and CSV.
  String formatPlain(int minor) {
    final digits = currency.decimalDigits;
    final sign = minor < 0 ? '-' : '';
    final abs = minor.abs();
    final whole = abs ~/ currency.minorPerMajor;
    if (digits == 0) return '$sign$whole';
    final fraction = (abs % currency.minorPerMajor).toString().padLeft(
      digits,
      '0',
    );
    return '$sign$whole.$fraction';
  }

  String _signed(int minor, NumberFormat format) {
    final text = format.format(toMajor(minor.abs()));
    return minor < 0 ? '-$text' : text;
  }
}
