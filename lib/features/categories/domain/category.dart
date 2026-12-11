import 'dart:ui' show Color;

import 'package:expensetracker/core/error/result.dart';

/// Whether a category classifies spending or earnings. Stored as [name].
enum CategoryKind {
  /// Used by expense transactions.
  expense,

  /// Used by income transactions.
  income;

  /// Parses the stored text.
  static CategoryKind parse(String value) =>
      value == 'income' ? CategoryKind.income : CategoryKind.expense;
}

/// A label for transactions, such as "Food & Dining".
class Category {
  /// Creates a category.
  const Category({
    required this.id,
    required this.kind,
    required this.name,
    required this.iconKey,
    required this.colorArgb,
    required this.isSystem,
    required this.isArchived,
    this.shortName,
  });

  /// Primary key.
  final String id;

  /// Expense or income.
  final CategoryKind kind;

  /// Full name, unique per [kind].
  final String name;

  /// Optional shorter name for tight layouts such as the category grid.
  final String? shortName;

  /// Key into `CategoryIcons`.
  final String iconKey;

  /// Colour as a 32-bit ARGB value.
  final int colorArgb;

  /// System categories ("Other") cannot be archived.
  final bool isSystem;

  /// Archived categories are hidden from pickers but kept for history.
  final bool isArchived;

  /// [shortName] when set, otherwise [name].
  String get label => shortName ?? name;

  /// [colorArgb] as a [Color].
  Color get color => Color(colorArgb);
}

/// Reads and changes categories.
abstract interface class CategoryRepository {
  /// Categories of [kind] in display order.
  Stream<List<Category>> watchCategories(
    CategoryKind kind, {
    bool includeArchived = false,
  });

  /// Active categories of [kind], ordered by recent usage since [since].
  Stream<List<Category>> watchTopCategories(
    CategoryKind kind, {
    required String since,
    int limit = 8,
  });

  /// Creates a category at the end of the list.
  Future<Result<void>> create({
    required CategoryKind kind,
    required String name,
    required String iconKey,
    required int colorArgb,
  });

  /// Renames or restyles a category. Applies to past transactions too.
  Future<Result<void>> update(
    String id, {
    required String name,
    required String iconKey,
    required int colorArgb,
  });

  /// Archives or restores a category. Categories are never deleted.
  Future<Result<void>> setArchived(String id, {required bool archived});
}
