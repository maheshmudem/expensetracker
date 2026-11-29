import 'package:drift/drift.dart';
import 'package:expensetracker/core/database/app_database.dart'
    hide AppSettings;
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';

/// [SettingsRepository] on the single-row `app_settings` table.
class DriftSettingsRepository implements SettingsRepository {
  /// Creates the repository.
  DriftSettingsRepository(this._db);

  final AppDatabase _db;

  AppSettings _map(AppSettingsRow row) => AppSettings(
    currency: Currency.byCode(row.currencyCode),
    onboardingSeen: row.onboardingSeen,
    notificationsEnabled: row.notificationsEnabled,
    biometricEnabled: row.biometricEnabled,
    autoLockSeconds: row.autoLockSeconds,
  );

  @override
  Stream<AppSettings> watch() =>
      _db.select(_db.appSettings).watchSingle().map(_map);

  @override
  Future<AppSettings> get() async =>
      _map(await _db.select(_db.appSettings).getSingle());

  Future<Result<void>> _write(AppSettingsCompanion changes) {
    return guard(() async {
      await _db
          .update(_db.appSettings)
          .write(changes.copyWith(updatedAt: Value(nowSeconds())));
    });
  }

  @override
  Future<Result<void>> setOnboardingSeen() =>
      _write(const AppSettingsCompanion(onboardingSeen: Value(true)));

  @override
  Future<Result<void>> setCurrency(Currency currency) {
    return guard(() async {
      final current = await get();
      if (current.currency.decimalDigits != currency.decimalDigits) {
        final count = await _db.transactionCount().getSingle();
        if (count > 0) {
          // Stored amounts are minor units; switching between 2-decimal and
          // 0-decimal currencies would silently change every amount.
          throw const ConflictFailure(
            'This currency uses a different number of decimals and cannot '
            'be selected once transactions exist.',
          );
        }
      }
      await _db
          .update(_db.appSettings)
          .write(
            AppSettingsCompanion(
              currencyCode: Value(currency.code),
              updatedAt: Value(nowSeconds()),
            ),
          );
    });
  }

  @override
  Future<Result<void>> setNotificationsEnabled({required bool enabled}) =>
      _write(AppSettingsCompanion(notificationsEnabled: Value(enabled)));

  @override
  Future<Result<void>> setBiometricEnabled({required bool enabled}) =>
      _write(AppSettingsCompanion(biometricEnabled: Value(enabled)));
}
