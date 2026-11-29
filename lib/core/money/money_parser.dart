/// Converts user input into integer minor units without using doubles.
abstract final class MoneyParser {
  /// Largest accepted amount in minor units (999,999,999.99 for 2 digits).
  static const int maxMinor = 99999999999;

  static final RegExp _pattern = RegExp(r'^(\d{0,12})(?:\.(\d*))?$');

  /// Parses [input] such as `12`, `12.5` or `1,234.50`.
  ///
  /// Returns `null` when the text is not a non-negative amount, has more
  /// decimals than [decimalDigits], or exceeds [maxMinor].
  static int? tryParse(String input, {int decimalDigits = 2}) {
    final text = input.trim().replaceAll(',', '');
    if (text.isEmpty) return null;
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    final whole = match.group(1) ?? '';
    final fraction = match.group(2) ?? '';
    if (whole.isEmpty && fraction.isEmpty) return null;
    if (fraction.length > decimalDigits) return null;

    var minor = whole.isEmpty ? 0 : int.parse(whole);
    for (var i = 0; i < decimalDigits; i++) {
      minor *= 10;
    }
    if (fraction.isNotEmpty) {
      minor += int.parse(fraction.padRight(decimalDigits, '0'));
    }
    return minor > maxMinor ? null : minor;
  }
}
