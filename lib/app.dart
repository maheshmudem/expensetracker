import 'package:clock/clock.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sizer/sizer.dart';

/// Root widget: theme, router and app-lifecycle handling.
class App extends ConsumerStatefulWidget {
  /// Creates the app.
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  DateTime? _backgroundedAt;

  /// True while the app is not in the foreground: content is covered so it
  /// does not appear in the iOS app switcher snapshot. (Android uses
  /// FLAG_SECURE in MainActivity for the same purpose.)
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _backgroundedAt ??= clock.now();
        _setCovered(true);
      case AppLifecycleState.inactive:
        _setCovered(true);
      case AppLifecycleState.resumed:
        _setCovered(false);
        _onResumed();
      case AppLifecycleState.detached:
        break;
    }
  }

  void _setCovered(bool covered) {
    if (_covered != covered && mounted) setState(() => _covered = covered);
  }

  void _onResumed() {
    // "Today" may have changed while the app was in the background.
    ref.read(todayProvider.notifier).refresh();

    final since = _backgroundedAt;
    _backgroundedAt = null;
    if (since == null) return;
    final settings = ref.read(settingsProvider).value ?? AppSettings.defaults;
    if (!settings.biometricEnabled) return;
    final away = clock.now().difference(since).inSeconds;
    if (away >= settings.autoLockSeconds) {
      ref.read(authControllerProvider.notifier).lock();
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return Sizer(
      builder: (context, orientation, screenType) {
        return MaterialApp.router(
          title: 'ExpenseTracker',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          // The screens are designed for the light theme only.
          themeMode: ThemeMode.light,
          builder: (context, child) {
            // Honour the system font size, within the range the fixed-height
            // layouts can take without clipping.
            final media = MediaQuery.of(context);
            return MediaQuery(
              data: media.copyWith(
                textScaler: media.textScaler.clamp(
                  minScaleFactor: 1,
                  maxScaleFactor: 1.3,
                ),
              ),
              child: Stack(
                children: [
                  child!,
                  if (_covered) const Positioned.fill(child: _PrivacyCover()),
                ],
              ),
            );
          },
          debugShowCheckedModeBanner: false,
          routerConfig: router,
        );
      },
    );
  }
}

/// Opaque cover shown while the app is in the background.
class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppTheme.primary,
      child: Center(
        child: Icon(Icons.lock_rounded, color: Colors.white, size: 48),
      ),
    );
  }
}
