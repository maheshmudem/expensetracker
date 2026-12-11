import 'dart:typed_data';

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';

/// Validation rules for receipt photo attachments.
abstract final class AttachmentRules {
  /// Maximum size of one attachment, in bytes (2 MiB).
  static const int maxBytes = 2097152;

  /// Accepted MIME types.
  static const Set<String> allowedMimeTypes = {'image/jpeg', 'image/png'};

  /// Checks [bytes] and [mimeType]; returns `null` when valid.
  static ValidationFailure? validate(Uint8List bytes, String mimeType) {
    if (!allowedMimeTypes.contains(mimeType)) {
      return const ValidationFailure(
        'Only JPEG and PNG images are supported.',
        field: 'attachment',
      );
    }
    if (bytes.isEmpty) {
      return const ValidationFailure(
        'The image cannot be empty.',
        field: 'attachment',
      );
    }
    if (bytes.length > maxBytes) {
      return const ValidationFailure(
        'The image must be 2 MB or smaller.',
        field: 'attachment',
      );
    }
    return null;
  }
}

/// A receipt photo stored in the encrypted database for one transaction.
class Attachment {
  /// Creates an attachment.
  const Attachment({
    required this.id,
    required this.transactionId,
    required this.mimeType,
    required this.bytes,
    required this.createdAt,
  });

  /// Primary key.
  final String id;

  /// Owning transaction.
  final String transactionId;

  /// `image/jpeg` or `image/png`.
  final String mimeType;

  /// Encoded image bytes.
  final Uint8List bytes;

  /// When the attachment was stored, in local time.
  final DateTime createdAt;
}

/// Reads and changes receipt attachments.
abstract interface class AttachmentRepository {
  /// Attachments of [transactionId], oldest first.
  Stream<List<Attachment>> watchFor(String transactionId);

  /// Validates and stores an image for [transactionId]; returns its id.
  Future<Result<String>> add(
    String transactionId,
    Uint8List bytes,
    String mimeType,
  );

  /// Permanently removes one attachment.
  Future<Result<void>> delete(String id);
}
