/// A currency the app can display amounts in.
///
/// Amounts are always stored as integers in the currency's minor unit
/// (cents for USD, paise for INR, whole yen for JPY).
class Currency {
  /// Creates a currency description.
  const Currency(this.code, this.symbol, this.name, this.decimalDigits);

  /// ISO 4217 code, for example `USD`.
  final String code;

  /// Symbol shown in front of amounts.
  final String symbol;

  /// Human readable name.
  final String name;

  /// Number of digits after the decimal separator.
  final int decimalDigits;

  /// 10 ^ [decimalDigits]: minor units per major unit.
  int get minorPerMajor {
    var result = 1;
    for (var i = 0; i < decimalDigits; i++) {
      result *= 10;
    }
    return result;
  }

  /// Default currency.
  static const Currency usd = Currency('USD', r'$', 'US Dollar', 2);

  /// Currencies offered in Settings.
  static const List<Currency> supported = [
    usd,
    Currency('EUR', '€', 'Euro', 2),
    Currency('GBP', '£', 'British Pound', 2),
    Currency('INR', '₹', 'Indian Rupee', 2),
    Currency('AUD', r'A$', 'Australian Dollar', 2),
    Currency('CAD', r'C$', 'Canadian Dollar', 2),
    Currency('AED', 'AED ', 'UAE Dirham', 2),
    Currency('JPY', '¥', 'Japanese Yen', 0),
  ];

  /// Looks up a supported currency, falling back to [usd].
  static Currency byCode(String code) {
    for (final currency in supported) {
      if (currency.code == code) return currency;
    }
    return usd;
  }

  @override
  bool operator ==(Object other) => other is Currency && other.code == code;

  @override
  int get hashCode => code.hashCode;
}
