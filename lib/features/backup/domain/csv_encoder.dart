/// Minimal RFC 4180 CSV writer with spreadsheet-injection protection.
abstract final class CsvEncoder {
  static final RegExp _needsQuotes = RegExp('[",\r\n]');
  static final RegExp _formulaStart = RegExp(r'^[=+\-@\t\r]');

  static final RegExp _number = RegExp(r'^-?\d+(\.\d+)?$');

  /// Encodes [rows] into CSV text with CRLF line endings.
  static String encode(List<List<String>> rows) {
    final buffer = StringBuffer();
    for (final row in rows) {
      buffer
        ..write(row.map(cell).join(','))
        ..write('\r\n');
    }
    return buffer.toString();
  }

  /// Encodes one cell.
  ///
  /// Text that a spreadsheet would run as a formula (`=`, `+`, `-`, `@`,
  /// tab, CR at the start) is prefixed with an apostrophe so that a merchant
  /// name like `=HYPERLINK(...)` cannot execute when the export is opened.
  /// Plain numbers such as `-12.50` are left untouched.
  static String cell(String value) {
    var text = value;
    if (_formulaStart.hasMatch(text) && !_number.hasMatch(text)) {
      text = "'$text";
    }
    if (_needsQuotes.hasMatch(text)) {
      text = '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }
}
