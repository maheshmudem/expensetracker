import 'dart:ui' show Color;

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';

/// A saved favourite for one-tap transaction entry.
class TransactionTemplate {
  /// Creates a template.
  const TransactionTemplate({
    required this.id,
    required this.name,
    required this.type,
    required this.useCount,
    this.amountMinor,
    this.accountId,
    this.transferAccountId,
    this.categoryId,
    this.merchant,
    this.note,
    this.categoryName,
    this.iconKey,
    this.colorArgb,
  });

  /// Primary key.
  final String id;

  /// Display name, 1-30 characters.
  final String name;

  /// Expense, income or transfer.
  final TransactionType type;

  /// Optional preset amount in minor units; `null` asks on use.
  final int? amountMinor;

  /// Optional preset source/receiving account.
  final String? accountId;

  /// Optional destination account, transfers only.
  final String? transferAccountId;

  /// Optional category, non-transfers only.
  final String? categoryId;

  /// Optional payee or source.
  final String? merchant;

  /// Optional note.
  final String? note;

  /// How many times this template has been applied.
  final int useCount;

  /// Joined name of [categoryId], if any.
  final String? categoryName;

  /// Joined icon key of [categoryId], if any.
  final String? iconKey;

  /// Joined colour of [categoryId] as ARGB, if any.
  final int? colorArgb;

  /// Category colour, or a neutral grey for transfers.
  Color get color => Color(colorArgb ?? 0xFF546E7A);

  /// Converts this template into a [TransactionDraft] for [occurredAt].
  ///
  /// [amountMinor] overrides the template's stored amount. Returns `null` when
  /// no positive amount is available, when a non-transfer lacks a category, or
  /// when a transfer lacks two distinct accounts.
  TransactionDraft? toDraft({
    required DateTime occurredAt,
    required String fallbackAccountId,
    int? amountMinor,
  }) {
    final resolvedAmount = amountMinor ?? this.amountMinor;
    if (resolvedAmount == null || resolvedAmount <= 0) return null;
    final resolvedAccountId = accountId ?? fallbackAccountId;
    if (type == TransactionType.transfer) {
      if (transferAccountId == null || transferAccountId == resolvedAccountId) {
        return null;
      }
      return TransactionDraft(
        type: type,
        amountMinor: resolvedAmount,
        accountId: resolvedAccountId,
        transferAccountId: transferAccountId,
        merchant: merchant,
        note: note,
        occurredAt: occurredAt,
      );
    }
    if (categoryId == null) return null;
    return TransactionDraft(
      type: type,
      amountMinor: resolvedAmount,
      accountId: resolvedAccountId,
      categoryId: categoryId,
      merchant: merchant,
      note: note,
      occurredAt: occurredAt,
    );
  }
}

/// Editable fields of a favourite template, before validation.
class TemplateDraft {
  /// Creates a draft.
  const TemplateDraft({
    required this.name,
    required this.type,
    this.amountMinor,
    this.accountId,
    this.transferAccountId,
    this.categoryId,
    this.merchant,
    this.note,
  });

  /// Display name.
  final String name;

  /// Expense, income or transfer.
  final TransactionType type;

  /// Optional amount in minor units; `null` asks on use.
  final int? amountMinor;

  /// Optional account.
  final String? accountId;

  /// Optional transfer destination account.
  final String? transferAccountId;

  /// Optional category.
  final String? categoryId;

  /// Optional payee or source.
  final String? merchant;

  /// Optional note.
  final String? note;

  /// Checks business rules that do not need the database.
  ValidationFailure? validate() {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 30) {
      return const ValidationFailure(
        'Enter a name of 1 to 30 characters.',
        field: 'name',
      );
    }
    if (amountMinor != null && amountMinor! <= 0) {
      return const ValidationFailure(
        'Enter an amount greater than zero.',
        field: 'amount',
      );
    }
    if (type == TransactionType.transfer &&
        accountId != null &&
        transferAccountId != null &&
        accountId == transferAccountId) {
      return const ValidationFailure(
        'Choose two different accounts for a transfer.',
        field: 'account',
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
    return null;
  }
}

/// Reads and changes favourite transaction templates.
abstract interface class TemplateRepository {
  /// Templates ordered by `sort_order ASC, use_count DESC, name ASC`.
  Stream<List<TransactionTemplate>> watchTemplates();

  /// Validates and creates a template; returns its id.
  Future<Result<String>> create(TemplateDraft draft);

  /// Validates and updates an existing template.
  Future<Result<void>> update(String id, TemplateDraft draft);

  /// Deletes a template.
  Future<Result<void>> delete(String id);

  /// Saves an explicit display order for the given template ids.
  Future<Result<void>> reorder(List<String> idsInOrder);

  /// Increments the usage counter of [id].
  Future<void> markUsed(String id);
}
