import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/money/currency.dart';

/// Light, dark or follow the system. Stored as its [name].
enum AppThemeMode {
  /// Follow the operating system setting.
  system,

  /// Always light.
  light,

  /// Always dark.
  dark;

  /// Parses the stored text; unknown values fall back to [system].
  static AppThemeMode parse(String value) => AppThemeMode.values.firstWhere(
    (mode) => mode.name == value,
    orElse: () => AppThemeMode.system,
  );
}

/// Screen edge the Quick Ball rests on. Stored as its [name].
enum QuickBallSide {
  /// Left edge.
  left,

  /// Right edge.
  right;

  /// Parses the stored text; unknown values fall back to [right].
  static QuickBallSide parse(String value) =>
      value == 'left' ? QuickBallSide.left : QuickBallSide.right;
}

/// User preferences stored in the database.
class AppSettings {
  /// Creates settings.
  const AppSettings({
    required this.currency,
    required this.onboardingSeen,
    required this.notificationsEnabled,
    required this.biometricEnabled,
    required this.autoLockSeconds,
    this.themeMode = AppThemeMode.system,
    this.hideAmounts = false,
    this.appLockEnabled = false,
    this.budgetAlertsEnabled = true,
    this.backupReminderDays = 30,
    this.quickBallEnabled = true,
    this.quickBallSide = QuickBallSide.right,
    this.quickBallYPermille = 700,
  });

  /// Values before the database is available.
  static const AppSettings defaults = AppSettings(
    currency: Currency.usd,
    onboardingSeen: false,
    notificationsEnabled: true,
    biometricEnabled: false,
    autoLockSeconds: 60,
  );

  /// Choices offered for the auto-lock delay, in seconds (0 = immediately).
  static const List<int> autoLockChoices = [0, 30, 60, 300, 900];

  /// Choices offered for the backup reminder, in days (0 = off).
  static const List<int> backupReminderChoices = [0, 7, 14, 30, 60, 90];

  /// Currency all amounts are shown in.
  final Currency currency;

  /// Whether the onboarding pages were completed or skipped.
  final bool onboardingSeen;

  /// Master switch for local reminders (bills, budgets, backup).
  final bool notificationsEnabled;

  /// Whether biometrics may be used to unlock.
  final bool biometricEnabled;

  /// Seconds in the background after which the app locks.
  final int autoLockSeconds;

  /// Light, dark or system theme.
  final AppThemeMode themeMode;

  /// Privacy mode: amounts are masked on every screen.
  final bool hideAmounts;

  /// Whether the app locks on cold start and after [autoLockSeconds] away.
  final bool appLockEnabled;

  /// Whether crossing 80% / 100% of a budget raises an alert.
  final bool budgetAlertsEnabled;

  /// Days without a backup before a reminder appears; 0 turns it off.
  final int backupReminderDays;

  /// Whether the floating Quick Ball is shown.
  final bool quickBallEnabled;

  /// Edge the Quick Ball rests on.
  final QuickBallSide quickBallSide;

  /// Vertical position of the Quick Ball, 0 (top) to 1000 (bottom).
  final int quickBallYPermille;
}

/// Reads and changes [AppSettings].
abstract interface class SettingsRepository {
  /// Current settings, re-emitted on every change.
  Stream<AppSettings> watch();

  /// Current settings, read once.
  Future<AppSettings> get();

  /// Marks onboarding as done.
  Future<Result<void>> setOnboardingSeen();

  /// Changes the display currency.
  Future<Result<void>> setCurrency(Currency currency);

  /// Stores the notification master switch.
  Future<Result<void>> setNotificationsEnabled({required bool enabled});

  /// Allows or forbids biometric unlock. Enabling it also enables the lock.
  Future<Result<void>> setBiometricEnabled({required bool enabled});

  /// Turns the app lock on or off. Turning it off also disables biometrics.
  Future<Result<void>> setAppLockEnabled({required bool enabled});

  /// Changes the auto-lock delay (0 to 3600 seconds).
  Future<Result<void>> setAutoLockSeconds(int seconds);

  /// Changes the theme.
  Future<Result<void>> setThemeMode(AppThemeMode mode);

  /// Turns privacy mode on or off.
  Future<Result<void>> setHideAmounts({required bool hide});

  /// Turns budget alerts on or off.
  Future<Result<void>> setBudgetAlertsEnabled({required bool enabled});

  /// Changes the backup reminder interval (0 to 365 days, 0 = off).
  Future<Result<void>> setBackupReminderDays(int days);

  /// Shows or hides the Quick Ball.
  Future<Result<void>> setQuickBallEnabled({required bool enabled});

  /// Stores where the Quick Ball rests; [yPermille] is clamped to 0..1000.
  Future<Result<void>> setQuickBallPosition(QuickBallSide side, int yPermille);
}
