import 'package:expensetracker/core/money/money_formatter.dart';

/// Formats [minor] the way the budget cards show money: whole major units
/// stay short (`$500`), anything with a fraction keeps it (`$73.42`).
String compactMoney(MoneyFormatter money, int minor) {
  return minor % money.currency.minorPerMajor == 0
      ? money.formatWhole(minor)
      : money.format(minor);
}
