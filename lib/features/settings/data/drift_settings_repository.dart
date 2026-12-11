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
    themeMode: AppThemeMode.parse(row.themeMode),
    hideAmounts: row.hideAmounts,
    appLockEnabled: row.appLockEnabled,
    budgetAlertsEnabled: row.budgetAlertsEnabled,
    backupReminderDays: row.backupReminderDays,
    quickBallEnabled: row.quickBallEnabled,
    quickBallSide: QuickBallSide.parse(row.quickBallSide),
    quickBallYPermille: row.quickBallYPermille,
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
  Future<Result<void>> setBiometricEnabled({required bool enabled}) => _write(
    AppSettingsCompanion(
      biometricEnabled: Value(enabled),
      // Biometrics are an unlock method, so they imply the lock itself.
      appLockEnabled: enabled ? const Value(true) : const Value.absent(),
    ),
  );

  @override
  Future<Result<void>> setAppLockEnabled({required bool enabled}) => _write(
    AppSettingsCompanion(
      appLockEnabled: Value(enabled),
      biometricEnabled: enabled ? const Value.absent() : const Value(false),
    ),
  );

  @override
  Future<Result<void>> setAutoLockSeconds(int seconds) {
    if (seconds < 0 || seconds > 3600) {
      return Future.value(
        const Err(
          ValidationFailure(
            'Choose a delay between 0 seconds and 1 hour.',
            field: 'autoLock',
          ),
        ),
      );
    }
    return _write(AppSettingsCompanion(autoLockSeconds: Value(seconds)));
  }

  @override
  Future<Result<void>> setThemeMode(AppThemeMode mode) =>
      _write(AppSettingsCompanion(themeMode: Value(mode.name)));

  @override
  Future<Result<void>> setHideAmounts({required bool hide}) =>
      _write(AppSettingsCompanion(hideAmounts: Value(hide)));

  @override
  Future<Result<void>> setBudgetAlertsEnabled({required bool enabled}) =>
      _write(AppSettingsCompanion(budgetAlertsEnabled: Value(enabled)));

  @override
  Future<Result<void>> setBackupReminderDays(int days) {
    if (days < 0 || days > 365) {
      return Future.value(
        const Err(
          ValidationFailure(
            'Choose between 0 and 365 days.',
            field: 'backupReminder',
          ),
        ),
      );
    }
    return _write(AppSettingsCompanion(backupReminderDays: Value(days)));
  }

  @override
  Future<Result<void>> setQuickBallEnabled({required bool enabled}) =>
      _write(AppSettingsCompanion(quickBallEnabled: Value(enabled)));

  @override
  Future<Result<void>> setQuickBallPosition(
    QuickBallSide side,
    int yPermille,
  ) => _write(
    AppSettingsCompanion(
      quickBallSide: Value(side.name),
      quickBallYPermille: Value(yPermille.clamp(0, 1000)),
    ),
  );
}
