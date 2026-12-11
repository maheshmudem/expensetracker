import 'package:expensetracker/core/platform/image_gateway.dart';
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

/// Optional field values carried into the Add screen from Quick Add ("More
/// details"), Favourites, or the Quick Ball radial menu ("Receipt").
class AddExpensePrefill {
  /// Creates a prefill bundle.
  const AddExpensePrefill({
    this.type,
    this.amountMinor,
    this.categoryId,
    this.accountId,
    this.transferAccountId,
    this.merchant,
    this.note,
    this.initialReceipt,
    this.openReceiptPicker = false,
  });

  /// Requested transaction type.
  final TransactionType? type;

  /// Amount in minor units.
  final int? amountMinor;

  /// Preselected category id.
  final String? categoryId;

  /// Preselected source account id.
  final String? accountId;

  /// Preselected transfer destination account id.
  final String? transferAccountId;

  /// Pre-filled merchant.
  final String? merchant;

  /// Pre-filled note.
  final String? note;

  /// Receipt photo already picked (e.g. from Quick Ball's Receipt shortcut).
  final PickedImage? initialReceipt;

  /// When `true`, open the camera/gallery sheet as soon as the Add screen shows.
  final bool openReceiptPicker;
}

/// One-shot field prefill for the Add screen.
final addExpensePrefillProvider =
    NotifierProvider<AddExpensePrefillNotifier, AddExpensePrefill?>(
      AddExpensePrefillNotifier.new,
    );

/// Holds a pending [AddExpensePrefill].
class AddExpensePrefillNotifier extends Notifier<AddExpensePrefill?> {
  @override
  AddExpensePrefill? build() => null;

  /// Stages [prefill] for the next time the Add screen builds.
  void request(AddExpensePrefill prefill) => state = prefill;

  /// Marks the prefill as consumed.
  void clear() => state = null;
}
