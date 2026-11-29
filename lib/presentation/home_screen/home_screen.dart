import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/presentation/home_screen/widgets/action_buttons_widget.dart';
import 'package:expensetracker/presentation/home_screen/widgets/balance_display_widget.dart';
import 'package:expensetracker/presentation/home_screen/widgets/budget_progress_widget.dart';
import 'package:expensetracker/presentation/home_screen/widgets/home_chart_widget.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Most budget rows shown on Home; the Budget tab has the full list.
const int _maxHomeBudgets = 5;

/// Budgets that are over or near their limit, the most urgent first.
List<CategoryBudgetStatus> _budgetAlerts(List<CategoryBudgetStatus> items) {
  return items
      .where(
        (item) =>
            item.state == BudgetState.over ||
            item.state == BudgetState.nearLimit,
      )
      .toList()
    ..sort((a, b) => b.percentUsed.compareTo(a.percentUsed));
}

/// Home tab: balance, recent transactions and this month's budgets.
class HomeScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _listAnimController;

  @override
  void initState() {
    super.initState();
    _listAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    Future.microtask(() {
      if (mounted) _listAnimController.forward();
    });
  }

  @override
  void dispose() {
    _listAnimController.dispose();
    super.dispose();
  }

  bool get _isTablet => MediaQuery.of(context).size.width >= 600;

  // ── Actions ───────────────────────────────────────────────────────────

  void _openAdd() => context.go(AppRoutes.addExpenseScreen);

  void _openTransfer() {
    ref
        .read(addExpensePresetProvider.notifier)
        .request(TransactionType.transfer);
    context.go(AppRoutes.addExpenseScreen);
  }

  void _openTransactions() => context.push(AppRoutes.transactionsScreen);

  void _openBudgets() => context.go(AppRoutes.budgetScreen);

  void _showAlerts() {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppTheme.surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _BudgetAlertsSheet(),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: _isTablet ? _buildTabletLayout(theme) : _buildPhoneLayout(theme),
      ),
    );
  }

  Widget _buildPhoneLayout(ThemeData theme) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        _buildSliverAppBar(theme),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._buildOverviewSections(theme),
              const SizedBox(height: 24),
              ..._buildBudgetSections(theme),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabletLayout(ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildSliverAppBar(theme),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    ..._buildOverviewSections(theme),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(width: 1, color: AppTheme.outlineLight),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                ..._buildBudgetSections(theme),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Chart, balance, actions and recent transactions (both layouts).
  List<Widget> _buildOverviewSections(ThemeData theme) {
    return [
      _buildBalance(theme),
      const SizedBox(height: 20),
      ActionButtonsWidget(
        onAdd: _openAdd,
        onReports: () => context.go(AppRoutes.reportsScreen),
        onTransfer: _openTransfer,
      ),
      const SizedBox(height: 24),
      _buildSectionHeader(
        theme,
        'Recent Transactions',
        onSeeAll: _openTransactions,
      ),
      const SizedBox(height: 8),
      _buildTransactionList(theme),
    ];
  }

  /// "Monthly Budgets" header and card (both layouts).
  List<Widget> _buildBudgetSections(ThemeData theme) {
    return [
      _buildSectionHeader(theme, 'Monthly Budgets', onSeeAll: _openBudgets),
      const SizedBox(height: 8),
      _buildBudgets(theme),
    ];
  }

  Widget _buildSliverAppBar(ThemeData theme) {
    final statuses = ref
        .watch(budgetStatusProvider(ref.watch(currentMonthProvider)))
        .value;
    final hasAlerts = statuses != null && _budgetAlerts(statuses).isNotEmpty;

    return SliverAppBar(
      backgroundColor: AppTheme.backgroundLight,
      elevation: 0,
      floating: true,
      snap: true,
      pinned: false,
      toolbarHeight: 60,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'ET',
              style: AppFonts.ibmPlexSans(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'ExpenseTracker',
            style: AppFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded),
          tooltip: 'Search transactions',
          onPressed: _openTransactions,
          color: theme.colorScheme.onSurface,
        ),
        IconButton(
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_outlined),
              if (hasAlerts)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    key: const Key('alerts_badge'),
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppTheme.error,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.backgroundLight,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          tooltip: 'Budget alerts',
          onPressed: _showAlerts,
          color: theme.colorScheme.onSurface,
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildBalance(ThemeData theme) {
    return ref
        .watch(balanceTrendProvider)
        .when(
          loading: () => const SizedBox(
            height: 270,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => SizedBox(
            height: 270,
            child: Center(
              child: Text(
                'Could not load your balance',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          data: (trend) => Column(
            children: [
              HomeChartWidget(points: trend.points),
              BalanceDisplayWidget(trend: trend),
            ],
          ),
        );
  }

  Widget _buildSectionHeader(
    ThemeData theme,
    String title, {
    VoidCallback? onSeeAll,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'See all',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The white rounded card every Home section sits in.
  Widget _buildCard({required Widget child}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(13),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: child,
      ),
    );
  }

  Widget _buildSectionLoading() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16),
      child: LoadingSkeletonWidget(
        width: double.infinity,
        height: 120,
        borderRadius: 16,
      ),
    );
  }

  Widget _buildSectionError(ThemeData theme, String message) {
    return _buildCard(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionList(ThemeData theme) {
    return ref
        .watch(recentTransactionsProvider)
        .when(
          loading: _buildSectionLoading,
          error: (_, _) =>
              _buildSectionError(theme, 'Could not load transactions'),
          data: (transactions) {
            if (transactions.isEmpty) {
              return _buildCard(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: EmptyStateWidget(
                    icon: Icons.receipt_long_outlined,
                    title: 'No transactions yet',
                    description: 'Add your first transaction to see it here.',
                    ctaLabel: 'Add transaction',
                    onCta: _openAdd,
                  ),
                ),
              );
            }
            return _buildCard(
              child: Column(
                children: List.generate(transactions.length, (index) {
                  final entry = transactions[index];
                  final delay = (index * 60).clamp(0, 400);
                  final animation = CurvedAnimation(
                    parent: _listAnimController,
                    curve: Interval(
                      delay / 600,
                      (delay + 300) / 600 > 1 ? 1 : (delay + 300) / 600,
                      curve: Curves.easeOutCubic,
                    ),
                  );
                  return AnimatedBuilder(
                    key: ValueKey(entry.id),
                    animation: animation,
                    builder: (_, child) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.3),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Column(
                      children: [
                        TransactionTile(
                          transaction: entry,
                          onTap: () =>
                              context.push(AppRoutes.editTransaction(entry.id)),
                        ),
                        if (index < transactions.length - 1)
                          Divider(
                            height: 1,
                            indent: 68,
                            endIndent: 16,
                            color: AppTheme.outlineVariantLight,
                          ),
                      ],
                    ),
                  );
                }),
              ),
            );
          },
        );
  }

  Widget _buildBudgets(ThemeData theme) {
    return ref
        .watch(budgetStatusProvider(ref.watch(currentMonthProvider)))
        .when(
          loading: _buildSectionLoading,
          error: (_, _) => _buildSectionError(theme, 'Could not load budgets'),
          data: (statuses) {
            final budgets =
                statuses.where((status) => status.hasBudget).toList()
                  ..sort((a, b) => b.percentUsed.compareTo(a.percentUsed));
            if (budgets.isEmpty) {
              return _buildCard(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        'No budgets yet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Set a monthly limit to keep spending on track.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _openBudgets,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                        ),
                        child: Text(
                          'Set a budget',
                          style: AppFonts.ibmPlexSans(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
            return BudgetProgressWidget(
              budgets: budgets.take(_maxHomeBudgets).toList(),
            );
          },
        );
  }
}

/// Bottom sheet listing this month's budgets that need attention.
class _BudgetAlertsSheet extends ConsumerWidget {
  const _BudgetAlertsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final statuses = ref.watch(
      budgetStatusProvider(ref.watch(currentMonthProvider)),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Budget alerts',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            statuses.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (_, _) => Text(
                'Could not load budgets',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              data: (items) {
                final alerts = _budgetAlerts(items);
                if (alerts.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 20,
                          color: AppTheme.success,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "You're within all budgets",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final alert in alerts)
                        _buildAlertRow(theme, alert, money.format),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertRow(
    ThemeData theme,
    CategoryBudgetStatus alert,
    String Function(int minor) format,
  ) {
    final isOver = alert.state == BudgetState.over;
    final color = isOver ? AppTheme.error : AppTheme.warning;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withAlpha(31),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              CategoryIcons.of(alert.category.iconKey),
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isOver
                      ? 'Over budget by ${format(alert.overspentMinor)}'
                      : '${alert.percentUsed}% used · '
                            '${format(alert.remainingMinor)} left',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
