import 'package:expensetracker/presentation/accounts_screen/accounts_screen.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_screen.dart';
import 'package:expensetracker/presentation/appearance_settings_screen/appearance_settings_screen.dart';
import 'package:expensetracker/presentation/backup_screen/backup_screen.dart';
import 'package:expensetracker/presentation/budget_screen/budget_screen.dart';
import 'package:expensetracker/presentation/categories_screen/categories_screen.dart';
import 'package:expensetracker/presentation/goals_screen/goal_detail_screen.dart';
import 'package:expensetracker/presentation/goals_screen/goals_screen.dart';
import 'package:expensetracker/presentation/home_screen/home_screen.dart';
import 'package:expensetracker/presentation/lock_screen/lock_screen.dart';
import 'package:expensetracker/presentation/login_screen/login_screen.dart';
import 'package:expensetracker/presentation/notification_settings_screen/notification_settings_screen.dart';
import 'package:expensetracker/presentation/onboarding_screen/onboarding_screen.dart';
import 'package:expensetracker/presentation/profile_screen/profile_screen.dart';
import 'package:expensetracker/presentation/recurring_screen/recurring_screen.dart';
import 'package:expensetracker/presentation/reports_screen/reports_screen.dart';
import 'package:expensetracker/presentation/security_settings_screen/security_settings_screen.dart';
import 'package:expensetracker/presentation/splash_screen/splash_screen.dart';
import 'package:expensetracker/presentation/startup_error_screen/startup_error_screen.dart';
import 'package:expensetracker/presentation/tags_screen/tags_screen.dart';
import 'package:expensetracker/presentation/templates_screen/templates_screen.dart';
import 'package:expensetracker/presentation/transactions_screen/transactions_screen.dart';
import 'package:expensetracker/routes/app_gate.dart';
import 'package:expensetracker/widget/app_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Route paths. Always navigate with these constants.
abstract final class AppRoutes {
  /// Alias of [splashScreen].
  static const String initial = '/';

  /// Splash; shown while the database opens.
  static const String splashScreen = '/';

  /// Shown when the database cannot be opened.
  static const String startupErrorScreen = '/startup-error';

  /// First-launch introduction.
  static const String onboardingScreen = '/onboarding';

  /// Register and sign in.
  static const String loginScreen = '/login';

  /// Biometric / password lock.
  static const String lockScreen = '/lock';

  /// Home tab.
  static const String homeScreen = '/home-screen';

  /// Add tab.
  static const String addExpenseScreen = '/add-expense-screen';

  /// Reports tab.
  static const String reportsScreen = '/reports-screen';

  /// Budget tab.
  static const String budgetScreen = '/budget-screen';

  /// Profile tab.
  static const String profileScreen = '/profile-screen';

  /// Full transaction history with search and filters.
  static const String transactionsScreen = '/transactions';

  /// Edit form; use [editTransaction] to build the location.
  static const String editTransactionScreen = '/transactions/edit/:id';

  /// Category management.
  static const String categoriesScreen = '/categories';

  /// Account management.
  static const String accountsScreen = '/accounts';

  /// Backup, restore and export.
  static const String backupScreen = '/backup';

  /// Recurring transactions and subscriptions.
  static const String recurringScreen = '/recurring';

  /// Savings goals.
  static const String goalsScreen = '/goals';

  /// One goal; use [goalDetail] to build the location.
  static const String goalDetailScreen = '/goals/:id';

  /// Tag management.
  static const String tagsScreen = '/tags';

  /// Favourite templates.
  static const String templatesScreen = '/templates';

  /// App lock, PIN, biometrics, privacy.
  static const String securitySettingsScreen = '/settings/security';

  /// Theme and Quick Ball.
  static const String appearanceSettingsScreen = '/settings/appearance';

  /// Reminders and alerts.
  static const String notificationSettingsScreen = '/settings/notifications';

  /// Location of the detail page of goal [id].
  static String goalDetail(String id) => '/goals/$id';

  /// Location of the edit form for transaction [id].
  static String editTransaction(String id) => '/transactions/edit/$id';
}

/// The app's router. Redirects follow [appGateProvider].
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(appGateProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.initial,
    refreshListenable: refresh,
    redirect: (context, state) =>
        redirectFor(ref.read(appGateProvider), state.matchedLocation),
    routes: [
      GoRoute(
        path: AppRoutes.splashScreen,
        pageBuilder: (context, state) =>
            _fade(state, const SplashScreen(), 300),
      ),
      GoRoute(
        path: AppRoutes.startupErrorScreen,
        pageBuilder: (context, state) =>
            _fade(state, const StartupErrorScreen(), 300),
      ),
      GoRoute(
        path: AppRoutes.onboardingScreen,
        pageBuilder: (context, state) =>
            _fade(state, const OnboardingScreen(), 350),
      ),
      GoRoute(
        path: AppRoutes.lockScreen,
        pageBuilder: (context, state) => _fade(state, const LockScreen(), 250),
      ),
      GoRoute(
        path: AppRoutes.loginScreen,
        pageBuilder: (context, state) => CustomTransitionPage(
          key: state.pageKey,
          child: const LoginScreen(),
          transitionDuration: const Duration(milliseconds: 350),
          transitionsBuilder: (context, animation, _, child) => SlideTransition(
            position:
                Tween<Offset>(
                  begin: const Offset(0, 0.08),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: FadeTransition(opacity: animation, child: child),
          ),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppScaffold(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.homeScreen,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.addExpenseScreen,
                builder: (context, state) => const AddExpenseScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.reportsScreen,
                builder: (context, state) => const ReportsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.budgetScreen,
                builder: (context, state) => const BudgetScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profileScreen,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      // Full-screen pages pushed above the tab bar.
      GoRoute(
        path: AppRoutes.transactionsScreen,
        builder: (context, state) => const TransactionsScreen(),
      ),
      GoRoute(
        path: AppRoutes.editTransactionScreen,
        builder: (context, state) =>
            AddExpenseScreen(transactionId: state.pathParameters['id']),
      ),
      GoRoute(
        path: AppRoutes.categoriesScreen,
        builder: (context, state) => const CategoriesScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountsScreen,
        builder: (context, state) => const AccountsScreen(),
      ),
      GoRoute(
        path: AppRoutes.backupScreen,
        builder: (context, state) => const BackupScreen(),
      ),
      GoRoute(
        path: AppRoutes.recurringScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const RecurringScreen()),
      ),
      GoRoute(
        path: AppRoutes.goalsScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const GoalsScreen()),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) => _fadeThrough(
              state,
              GoalDetailScreen(goalId: state.pathParameters['id']!),
            ),
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.tagsScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const TagsScreen()),
      ),
      GoRoute(
        path: AppRoutes.templatesScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const TemplatesScreen()),
      ),
      GoRoute(
        path: AppRoutes.securitySettingsScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const SecuritySettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.appearanceSettingsScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const AppearanceSettingsScreen()),
      ),
      GoRoute(
        path: AppRoutes.notificationSettingsScreen,
        pageBuilder: (context, state) =>
            _fadeThrough(state, const NotificationSettingsScreen()),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Material "fade through": the new page fades in while scaling up slightly.
/// Collapses to an instant switch when the system asks for reduced motion.
CustomTransitionPage<void> _fadeThrough(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 300),
    reverseTransitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (context, animation, secondary, child) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: const Interval(0.3, 1, curve: Curves.easeOutCubic),
      );
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
          child: child,
        ),
      );
    },
  );
}

CustomTransitionPage<void> _fade(
  GoRouterState state,
  Widget child,
  int milliseconds,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: Duration(milliseconds: milliseconds),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
}
