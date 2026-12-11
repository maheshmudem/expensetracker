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
import 'package:expensetracker/presentation/home_screen/widgets/bento_tiles_widget.dart';
import 'package:expensetracker/presentation/home_screen/widgets/budget_progress_widget.dart';
import 'package:expensetracker/presentation/home_screen/widgets/home_banners_widget.dart';
import 'package:expensetracker/presentation/home_screen/widgets/upcoming_bills_widget.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/insight_card.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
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

/// Home tab: bento layout with hero balance card, quick actions, recent
/// transactions and this month's budgets.
class HomeScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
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
    final colors = context.colors;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _BudgetAlertsSheet(),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: _isTablet
            ? _buildTabletLayout(theme, colors)
            : _buildPhoneLayout(theme, colors),
      ),
    );
  }

  Widget _buildPhoneLayout(ThemeData theme, AppColors colors) {
    final bottomPad = AppNavigation.bottomClearance(context) + 16;
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        _buildSliverAppBar(colors),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ..._buildOverviewSections(theme, colors),
              const SizedBox(height: 24),
              ..._buildBudgetSections(theme, colors),
              SizedBox(height: bottomPad),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabletLayout(ThemeData theme, AppColors colors) {
    final bottomPad = AppNavigation.bottomClearance(context) + 16;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildSliverAppBar(colors),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    ..._buildOverviewSections(theme, colors),
                    SizedBox(height: bottomPad),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(width: 1, color: colors.outline),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                ..._buildBudgetSections(theme, colors),
                SizedBox(height: bottomPad),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Hero balance card, quick actions, phase 2 bento slots and recent
  /// transactions (shared by phone and tablet layouts).
  List<Widget> _buildOverviewSections(ThemeData theme, AppColors colors) {
    return [
      const SizedBox(height: 4),
      StaggeredItem(index: 0, child: _buildBalance(theme, colors)),
      const SizedBox(height: 16),
      StaggeredItem(
        index: 1,
        child: ActionButtonsWidget(
          onAdd: _openAdd,
          onReports: () => context.go(AppRoutes.reportsScreen),
          onTransfer: _openTransfer,
        ),
      ),
      const SizedBox(height: 16),
      const StaggeredItem(index: 2, child: BentoTilesWidget()),
      const StaggeredItem(index: 3, child: InsightCarousel()),
      const StaggeredItem(index: 4, child: UpcomingBillsWidget()),
      const StaggeredItem(index: 5, child: HomeBannersWidget()),
      const SizedBox(height: 24),
      StaggeredItem(
        index: 6,
        child: _buildSectionHeader(
          theme,
          colors,
          'Recent Transactions',
          onSeeAll: _openTransactions,
        ),
      ),
      const SizedBox(height: 10),
      StaggeredItem(index: 7, child: _buildTransactionList(theme, colors)),
    ];
  }

  /// "Monthly Budgets" header and card (shared by phone and tablet layouts).
  List<Widget> _buildBudgetSections(ThemeData theme, AppColors colors) {
    return [
      StaggeredItem(
        index: 8,
        child: _buildSectionHeader(
          theme,
          colors,
          'Monthly Budgets',
          onSeeAll: _openBudgets,
        ),
      ),
      const SizedBox(height: 10),
      StaggeredItem(index: 9, child: _buildBudgets(theme, colors)),
    ];
  }

  Widget _buildSliverAppBar(AppColors colors) {
    final statuses = ref
        .watch(budgetStatusProvider(ref.watch(currentMonthProvider)))
        .value;
    final hasAlerts = statuses != null && _budgetAlerts(statuses).isNotEmpty;

    return SliverAppBar(
      backgroundColor: colors.background,
      surfaceTintColor: Colors.transparent,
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
              gradient: colors.heroGradient,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'ET',
              style: AppFonts.ibmPlexSans(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: colors.onBrand,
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
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded),
          tooltip: 'Search transactions',
          onPressed: _openTransactions,
          color: colors.textPrimary,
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
                      color: colors.danger,
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.background, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
          tooltip: 'Budget alerts',
          onPressed: _showAlerts,
          color: colors.textPrimary,
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildBalance(ThemeData theme, AppColors colors) {
    return ref
        .watch(balanceTrendProvider)
        .when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: LoadingSkeletonWidget(
              width: double.infinity,
              height: 230,
              borderRadius: 24,
            ),
          ),
          error: (_, _) => _buildCard(
            colors,
            child: SizedBox(
              height: 180,
              child: Center(
                child: Text(
                  'Could not load your balance',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
          ),
          data: (trend) => BalanceDisplayWidget(trend: trend),
        );
  }

  Widget _buildSectionHeader(
    ThemeData theme,
    AppColors colors,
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
              color: colors.textPrimary,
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
                  color: colors.brand,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Rounded 20 surface card every Home section sits in.
  Widget _buildCard(AppColors colors, {required Widget child}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.outlineMuted),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.08),
              blurRadius: 16,
              offset: const Offset(0, 4),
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
        borderRadius: 20,
      ),
    );
  }

  Widget _buildSectionError(ThemeData theme, AppColors colors, String message) {
    return _buildCard(
      colors,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionList(ThemeData theme, AppColors colors) {
    return ref
        .watch(recentTransactionsProvider)
        .when(
          loading: _buildSectionLoading,
          error: (_, _) =>
              _buildSectionError(theme, colors, 'Could not load transactions'),
          data: (transactions) {
            if (transactions.isEmpty) {
              return _buildCard(
                colors,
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
              colors,
              child: Column(
                children: List.generate(transactions.length, (index) {
                  final entry = transactions[index];
                  return StaggeredItem(
                    key: ValueKey(entry.id),
                    index: index,
                    offset: 16,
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
                            color: colors.outlineMuted,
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

  Widget _buildBudgets(ThemeData theme, AppColors colors) {
    return ref
        .watch(budgetStatusProvider(ref.watch(currentMonthProvider)))
        .when(
          loading: _buildSectionLoading,
          error: (_, _) =>
              _buildSectionError(theme, colors, 'Could not load budgets'),
          data: (statuses) {
            final budgets =
                statuses.where((status) => status.hasBudget).toList()
                  ..sort((a, b) => b.percentUsed.compareTo(a.percentUsed));
            if (budgets.isEmpty) {
              return _buildCard(
                colors,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      Text(
                        'No budgets yet',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Set a monthly limit to keep spending on track.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _openBudgets,
                        style: FilledButton.styleFrom(
                          backgroundColor: colors.brandStrong,
                          foregroundColor: colors.onBrand,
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
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final statuses = ref.watch(
      budgetStatusProvider(ref.watch(currentMonthProvider)),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Budget alerts',
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.textPrimary,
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
                  color: colors.textSecondary,
                ),
              ),
              data: (items) {
                final alerts = _budgetAlerts(items);
                if (alerts.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_outline_rounded,
                          size: 20,
                          color: colors.success,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            "You're within all budgets",
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.textPrimary,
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
                        _buildAlertRow(theme, colors, alert, money.format),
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
    AppColors colors,
    CategoryBudgetStatus alert,
    String Function(int minor) format,
  ) {
    final isOver = alert.state == BudgetState.over;
    final color = isOver ? colors.danger : colors.warning;
    final container = isOver ? colors.dangerContainer : colors.warningContainer;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: container,
              borderRadius: BorderRadius.circular(10),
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
                    color: colors.textPrimary,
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
