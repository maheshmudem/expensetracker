import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/accounts/data/drift_account_repository.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Account storage.
final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => DriftAccountRepository(ref.watch(appDatabaseProvider)),
);

/// Active accounts with balances, for pickers.
final accountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(accountRepositoryProvider).watchAccounts(),
);

/// All accounts including archived ones, for the management screen.
final allAccountsProvider = StreamProvider<List<Account>>(
  (ref) =>
      ref.watch(accountRepositoryProvider).watchAccounts(includeArchived: true),
);
