import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Transaction type the Add screen should switch to the next time it is
/// shown, or `null` when nothing is requested.
///
/// Home's transfer button sets it and then navigates to the Add tab; the Add
/// screen applies the value and clears it.
final addExpensePresetProvider =
    NotifierProvider<AddExpensePreset, TransactionType?>(AddExpensePreset.new);

/// Holds the one-shot type preset for the Add screen.
class AddExpensePreset extends Notifier<TransactionType?> {
  @override
  TransactionType? build() => null;

  /// Requests [type] for the Add screen.
  void request(TransactionType type) => state = type;

  /// Marks the request as handled.
  void clear() => state = null;
}
