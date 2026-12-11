import 'dart:ui' show Color;

import 'package:expensetracker/core/error/result.dart';

/// A user-defined label attached to one or more transactions.
class Tag {
  /// Creates a tag.
  const Tag({required this.id, required this.name, required this.colorArgb});

  /// Primary key.
  final String id;

  /// Display name, 1-24 characters, unique case-insensitively.
  final String name;

  /// Colour as a 32-bit ARGB value.
  final int colorArgb;

  /// [colorArgb] as a [Color].
  Color get color => Color(colorArgb);

  @override
  bool operator ==(Object other) =>
      other is Tag &&
      other.id == id &&
      other.name == name &&
      other.colorArgb == colorArgb;

  @override
  int get hashCode => Object.hash(id, name, colorArgb);
}

/// Reads and changes tags and transaction-tag assignments.
abstract interface class TagRepository {
  /// Every tag, sorted by name.
  Stream<List<Tag>> watchTags();

  /// Creates a tag and returns its id.
  Future<Result<String>> create({required String name, required int colorArgb});

  /// Renames or recolours a tag.
  Future<Result<void>> update(
    String id, {
    required String name,
    required int colorArgb,
  });

  /// Deletes a tag and removes it from every transaction.
  Future<Result<void>> delete(String id);

  /// Replaces the set of tags attached to [transactionId].
  Future<Result<void>> setTagsFor(String transactionId, List<String> tagIds);

  /// Tags currently attached to [transactionId], sorted by name.
  Future<List<Tag>> tagsFor(String transactionId);
}
