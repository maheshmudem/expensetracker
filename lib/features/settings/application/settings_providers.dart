import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/settings/data/drift_settings_repository.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Settings storage.
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => DriftSettingsRepository(ref.watch(appDatabaseProvider)),
);

/// Live settings.
final settingsProvider = StreamProvider<AppSettings>(
  (ref) => ref.watch(settingsRepositoryProvider).watch(),
);

/// Formatter for the selected currency (USD until settings have loaded).
///
/// Every amount on screen goes through this; never build "$" strings by hand.
/// In privacy mode (`hideAmounts`) it masks every displayed amount.
final moneyFormatterProvider = Provider<MoneyFormatter>((ref) {
  final (currency, hidden) = ref.watch(
    settingsProvider.select((value) {
      final settings = value.value ?? AppSettings.defaults;
      return (settings.currency, settings.hideAmounts);
    }),
  );
  return MoneyFormatter(currency, obscured: hidden);
});
