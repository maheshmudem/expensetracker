import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/tags/data/drift_tag_repository.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Tag storage.
final tagRepositoryProvider = Provider<TagRepository>(
  (ref) => DriftTagRepository(ref.watch(appDatabaseProvider)),
);

/// Every tag, sorted by name.
final tagsProvider = StreamProvider<List<Tag>>(
  (ref) => ref.watch(tagRepositoryProvider).watchTags(),
);

/// Tags attached to one transaction (for the edit form).
final transactionTagsProvider = FutureProvider.autoDispose
    .family<List<Tag>, String>(
      (ref, transactionId) =>
          ref.watch(tagRepositoryProvider).tagsFor(transactionId),
    );
