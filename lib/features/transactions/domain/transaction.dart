import 'dart:ui' show Color;

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';

/// What a transaction does to account balances. Stored as its [name].
enum TransactionType {
  /// Money leaves an account.
  expense('Expense'),

  /// Money enters an account.
  income('Income'),

  /// Money moves between two accounts; not counted as income or expense.
  transfer('Transfer');

  const TransactionType(this.label);

  /// Display name.
  final String label;

  /// Parses the stored text; unknown values fall back to [expense].
  static TransactionType parse(String value) =>
      TransactionType.values.firstWhere(
        (t) => t.name == value,
        orElse: () => TransactionType.expense,
      );
}

/// A saved transaction joined with the names needed to display it.
class TransactionEntry {
  /// Creates an entry.
  const TransactionEntry({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.accountId,
    required this.accountName,
    required this.localDate,
    required this.occurredAt,
    this.transferAccountId,
    this.transferAccountName,
    this.categoryId,
    this.categoryName,
    this.iconKey,
    this.colorArgb,
    this.merchant,
    this.note,
    this.tags = const [],
    this.attachmentCount = 0,
    this.recurringId,
  });

  /// Primary key.
  final String id;

  /// Expense, income or transfer.
  final TransactionType type;

  /// Always positive, in minor units; the direction comes from [type].
  final int amountMinor;

  /// Account the money leaves (expense, transfer) or enters (income).
  final String accountId;

  /// Name of [accountId].
  final String accountName;

  /// Destination account of a transfer.
  final String? transferAccountId;

  /// Name of [transferAccountId].
  final String? transferAccountName;

  /// Category; `null` for transfers.
  final String? categoryId;

  /// Name of [categoryId].
  final String? categoryName;

  /// Icon key of the category.
  final String? iconKey;

  /// Colour of the category as ARGB.
  final int? colorArgb;

  /// Payee or source.
  final String? merchant;

  /// Free text.
  final String? note;

  /// Calendar date `YYYY-MM-DD` the user chose.
  final String localDate;

  /// Date and time of the transaction, in local time.
  final DateTime occurredAt;

  /// Tags attached to this transaction, sorted by name.
  final List<Tag> tags;

  /// Number of receipt photo attachments on this transaction.
  final int attachmentCount;

  /// Recurring rule that generated this transaction, if any.
  final String? recurringId;

  /// Whether this increases the total balance.
  bool get isCredit => type == TransactionType.income;

  /// Signed amount for display: positive income, negative expense.
  int get signedMinor => switch (type) {
    TransactionType.income => amountMinor,
    TransactionType.expense => -amountMinor,
    TransactionType.transfer => amountMinor,
  };

  /// Best title for a list row.
  String get title {
    final text = merchant?.trim();
    if (text != null && text.isNotEmpty) return text;
    if (type == TransactionType.transfer) {
      return '$accountName → ${transferAccountName ?? ''}';
    }
    return categoryName ?? type.label;
  }

  /// Secondary text for a list row.
  String get subtitle =>
      type == TransactionType.transfer ? 'Transfer' : categoryName ?? '';

  /// Category colour, or a neutral grey for transfers.
  Color get color => Color(colorArgb ?? 0xFF546E7A);
}

/// The editable fields of a transaction, before validation.
class TransactionDraft {
  /// Creates a draft.
  const TransactionDraft({
    required this.type,
    required this.amountMinor,
    required this.accountId,
    required this.occurredAt,
    this.transferAccountId,
    this.categoryId,
    this.merchant,
    this.note,
  });

  /// Expense, income or transfer.
  final TransactionType type;

  /// Amount in minor units.
  final int amountMinor;

  /// Source (or receiving, for income) account.
  final String accountId;

  /// Destination account, transfers only.
  final String? transferAccountId;

  /// Category, required unless this is a transfer.
  final String? categoryId;

  /// Payee or source.
  final String? merchant;

  /// Free text.
  final String? note;

  /// Date and time in local time.
  final DateTime occurredAt;

  /// Checks the business rules that do not need the database.
  ///
  /// Returns `null` when the draft is valid. [now] rejects future dates.
  ValidationFailure? validate(DateTime now) {
    if (amountMinor <= 0) {
      return const ValidationFailure(
        'Enter an amount greater than zero.',
        field: 'amount',
      );
    }
    if (type == TransactionType.transfer) {
      if (transferAccountId == null || transferAccountId == accountId) {
        return const ValidationFailure(
          'Choose two different accounts for a transfer.',
          field: 'account',
        );
      }
    } else if (categoryId == null) {
      return const ValidationFailure(
        'Please select a category.',
        field: 'category',
      );
    }
    if ((merchant?.length ?? 0) > 80) {
      return const ValidationFailure(
        'The name is too long (80 characters maximum).',
        field: 'merchant',
      );
    }
    if ((note?.length ?? 0) > 500) {
      return const ValidationFailure(
        'The note is too long (500 characters maximum).',
        field: 'note',
      );
    }
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    if (!occurredAt.isBefore(endOfToday)) {
      return const ValidationFailure(
        'The date cannot be in the future.',
        field: 'date',
      );
    }
    return null;
  }
}

/// Criteria for the history list. Every field is optional.
class TransactionFilter {
  /// Creates a filter.
  const TransactionFilter({
    this.query = '',
    this.type,
    this.categoryId,
    this.accountId,
    this.tagId,
    this.fromDate,
    this.toDate,
  });

  /// Text searched in merchant, note and category name.
  final String query;

  /// Only this type.
  final TransactionType? type;

  /// Only this category.
  final String? categoryId;

  /// Only transactions touching this account.
  final String? accountId;

  /// Only transactions carrying this tag.
  final String? tagId;

  /// Inclusive first day, `YYYY-MM-DD`.
  final String? fromDate;

  /// Inclusive last day, `YYYY-MM-DD`.
  final String? toDate;

  /// Whether anything besides the text query is set.
  bool get hasFilters =>
      type != null ||
      categoryId != null ||
      accountId != null ||
      tagId != null ||
      fromDate != null ||
      toDate != null;

  /// Copy with some fields replaced. Pass a `clear*` flag to unset a field.
  TransactionFilter copyWith({
    String? query,
    TransactionType? type,
    String? categoryId,
    String? accountId,
    String? tagId,
    String? fromDate,
    String? toDate,
    bool clearType = false,
    bool clearCategory = false,
    bool clearAccount = false,
    bool clearTag = false,
    bool clearDates = false,
  }) {
    return TransactionFilter(
      query: query ?? this.query,
      type: clearType ? null : type ?? this.type,
      categoryId: clearCategory ? null : categoryId ?? this.categoryId,
      accountId: clearAccount ? null : accountId ?? this.accountId,
      tagId: clearTag ? null : tagId ?? this.tagId,
      fromDate: clearDates ? null : fromDate ?? this.fromDate,
      toDate: clearDates ? null : toDate ?? this.toDate,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is TransactionFilter &&
      other.query == query &&
      other.type == type &&
      other.categoryId == categoryId &&
      other.accountId == accountId &&
      other.tagId == tagId &&
      other.fromDate == fromDate &&
      other.toDate == toDate;

  @override
  int get hashCode =>
      Object.hash(query, type, categoryId, accountId, tagId, fromDate, toDate);
}

/// Reads and changes transactions.
abstract interface class TransactionRepository {
  /// Newest-first transactions matching [filter], at most [limit] rows.
  Stream<List<TransactionEntry>> watch({
    TransactionFilter filter = const TransactionFilter(),
    int limit = 50,
  });

  /// One transaction, or `null` when it does not exist or was deleted.
  Future<TransactionEntry?> getById(String id);

  /// Validates and saves a new transaction; returns its id.
  Future<Result<String>> create(TransactionDraft draft);

  /// Validates and overwrites an existing transaction.
  Future<Result<void>> update(String id, TransactionDraft draft);

  /// Soft-deletes a transaction so it can be undone.
  Future<Result<void>> delete(String id);

  /// Undoes [delete].
  Future<Result<void>> restore(String id);

  /// Permanently removes transactions deleted more than [olderThan] ago.
  Future<int> purgeDeleted(Duration olderThan);
}
