import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/attachments/data/drift_attachment_repository.dart';
import 'package:expensetracker/features/attachments/domain/attachment.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Attachment storage.
final attachmentRepositoryProvider = Provider<AttachmentRepository>(
  (ref) => DriftAttachmentRepository(ref.watch(appDatabaseProvider)),
);

/// Receipt photos attached to one transaction.
final attachmentsProvider = StreamProvider.autoDispose
    .family<List<Attachment>, String>(
      (ref, transactionId) =>
          ref.watch(attachmentRepositoryProvider).watchFor(transactionId),
    );
