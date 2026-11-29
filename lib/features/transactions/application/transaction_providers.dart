import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/transactions/data/drift_transaction_repository.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Transaction storage.
final transactionRepositoryProvider = Provider<TransactionRepository>(
  (ref) => DriftTransactionRepository(ref.watch(appDatabaseProvider)),
);

/// The six newest transactions, for Home.
final recentTransactionsProvider = StreamProvider<List<TransactionEntry>>(
  (ref) => ref.watch(transactionRepositoryProvider).watch(limit: 6),
);

/// One transaction by id (for the edit form); `null` when it is gone.
final transactionByIdProvider = FutureProvider.autoDispose
    .family<TransactionEntry?, String>(
      (ref, id) => ref.watch(transactionRepositoryProvider).getById(id),
    );

/// Search text and filters of the history screen.
final transactionFilterProvider =
    NotifierProvider.autoDispose<TransactionFilterNotifier, TransactionFilter>(
      TransactionFilterNotifier.new,
    );

/// Holds the history filter.
class TransactionFilterNotifier extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() => const TransactionFilter();

  /// Replaces the whole filter.
  void set(TransactionFilter filter) => state = filter;

  /// Changes only the search text.
  void setQuery(String query) => state = state.copyWith(query: query);

  /// Removes every filter and the search text.
  void clear() => state = const TransactionFilter();
}

/// How many rows the history screen currently shows.
final transactionPageSizeProvider =
    NotifierProvider.autoDispose<TransactionPageSize, int>(
      TransactionPageSize.new,
    );

/// Grows the visible history in steps of [step] ("load more").
class TransactionPageSize extends Notifier<int> {
  /// Rows added per step.
  static const int step = 50;

  @override
  int build() {
    // Start from the first page again whenever the filter changes.
    ref.watch(transactionFilterProvider);
    return step;
  }

  /// Shows [step] more rows.
  void loadMore() => state += step;
}

/// The filtered, paginated history list.
///
/// The list has more rows to load when its length equals the page size.
final transactionListProvider =
    StreamProvider.autoDispose<List<TransactionEntry>>((ref) {
      final filter = ref.watch(transactionFilterProvider);
      final limit = ref.watch(transactionPageSizeProvider);
      return ref
          .watch(transactionRepositoryProvider)
          .watch(filter: filter, limit: limit);
    });
