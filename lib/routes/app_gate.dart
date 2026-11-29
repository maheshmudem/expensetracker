import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Which part of the app the user is allowed to see right now.
enum AppGate {
  /// Splash animation still running or the database still opening.
  loading,

  /// The database could not be opened.
  startupError,

  /// First launch: onboarding has not been completed.
  onboarding,

  /// Nobody is signed in (or nobody has registered yet).
  signedOut,

  /// Signed in, but the biometric lock is engaged.
  locked,

  /// Signed in and unlocked: the main app.
  ready,
}

/// Set once the splash animation has played to the end.
final splashFinishedProvider = NotifierProvider<SplashFinished, bool>(
  SplashFinished.new,
);

/// Holds whether the splash animation has finished.
class SplashFinished extends Notifier<bool> {
  @override
  bool build() => false;

  /// Marks the splash animation as finished.
  void finish() => state = true;
}

/// Whether the splash screen plays its animation. Tests turn it off.
final splashAnimationProvider = Provider<bool>((ref) => true);

/// The current [AppGate], derived from startup, settings and auth state.
final appGateProvider = Provider<AppGate>((ref) {
  final splashDone = ref.watch(splashFinishedProvider);
  final startup = ref.watch(appStartupProvider);
  if (startup.isLoading || !splashDone) return AppGate.loading;
  if (startup.hasError) return AppGate.startupError;

  final settings = ref.watch(settingsProvider);
  final auth = ref.watch(authControllerProvider);
  if (settings.hasError || auth.hasError) return AppGate.startupError;
  final settingsValue = settings.value;
  final authValue = auth.value;
  if (settingsValue == null || authValue == null || auth.isLoading) {
    return AppGate.loading;
  }

  if (!settingsValue.onboardingSeen) return AppGate.onboarding;
  return switch (authValue) {
    AuthStatus.noAccount || AuthStatus.signedOut => AppGate.signedOut,
    AuthStatus.locked => AppGate.locked,
    AuthStatus.unlocked => AppGate.ready,
  };
});

/// Routes that belong to a gate rather than to the main app.
const Set<String> _gateRoutes = {
  AppRoutes.splashScreen,
  AppRoutes.startupErrorScreen,
  AppRoutes.onboardingScreen,
  AppRoutes.loginScreen,
  AppRoutes.lockScreen,
};

/// Where to send the user instead of [location], or `null` to stay.
///
/// A pure function so every combination can be tested in a table.
String? redirectFor(AppGate gate, String location) {
  String? only(String route) => location == route ? null : route;
  return switch (gate) {
    AppGate.loading => only(AppRoutes.splashScreen),
    AppGate.startupError => only(AppRoutes.startupErrorScreen),
    AppGate.onboarding => only(AppRoutes.onboardingScreen),
    AppGate.signedOut => only(AppRoutes.loginScreen),
    AppGate.locked => only(AppRoutes.lockScreen),
    AppGate.ready =>
      _gateRoutes.contains(location) ? AppRoutes.homeScreen : null,
  };
}
