import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/goals/application/goal_providers.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/progress_ring.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Home's 2×2 bento summary grid: spent today, this month, budget left and
/// savings goals.
class BentoTilesWidget extends ConsumerWidget {
  /// Creates the bento grid.
  const BentoTilesWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final haptics = ref.read(hapticsProvider);
    final month = ref.watch(currentMonthProvider);

    final todaySpend = ref.watch(todaySpendProvider);
    final profileStats = ref.watch(profileStatsProvider);
    final budgets = ref.watch(budgetStatusProvider(month));
    final goalsSummary = ref.watch(goalsSummaryProvider);

    final valueStyle = AppFonts.ibmPlexSans(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: colors.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final ctaStyle = AppFonts.ibmPlexSans(
      fontSize: 15,
      fontWeight: FontWeight.w600,
      color: colors.brand,
    );

    final budgetSummary = budgets.value == null
        ? null
        : BudgetSummary(budgets.value!);
    final budgetAccent =
        budgetSummary == null || budgetSummary.totalLimitMinor <= 0
        ? colors.brand
        : budgetSummary.overCount > 0
        ? colors.danger
        : budgetSummary.nearCount > 0
        ? colors.warning
        : colors.success;

    final goals = goalsSummary.value;
    final hasGoals =
        goals != null && (goals.activeCount > 0 || goals.completedCount > 0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _BentoTile(
                    key: const Key('bento_today'),
                    label: 'Spent today',
                    icon: Icons.today_rounded,
                    accent: colors.brand,
                    onTap: () {
                      haptics.selection();
                      context.push(AppRoutes.transactionsScreen);
                    },
                    content: todaySpend.when(
                      loading: () =>
                          const LoadingSkeletonWidget(width: 72, height: 20),
                      error: (_, _) => Text('—', style: valueStyle),
                      data: (minor) =>
                          AnimatedMoney(minor: minor, style: valueStyle),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _BentoTile(
                    key: const Key('bento_month'),
                    label: 'This month',
                    icon: Icons.calendar_month_rounded,
                    accent: colors.info,
                    onTap: () {
                      haptics.selection();
                      context.go(AppRoutes.reportsScreen);
                    },
                    content: profileStats.when(
                      loading: () =>
                          const LoadingSkeletonWidget(width: 72, height: 20),
                      error: (_, _) => Text('—', style: valueStyle),
                      data: (stats) => AnimatedMoney(
                        minor: stats.spentMinor,
                        style: valueStyle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _BentoTile(
                    key: const Key('bento_budget'),
                    label: 'Budget left',
                    icon: Icons.pie_chart_outline_rounded,
                    accent: budgetAccent,
                    onTap: () {
                      haptics.selection();
                      context.go(AppRoutes.budgetScreen);
                    },
                    content: budgets.when(
                      loading: () =>
                          const LoadingSkeletonWidget(width: 72, height: 20),
                      error: (_, _) => Text('—', style: valueStyle),
                      data: (_) {
                        if (budgetSummary == null ||
                            budgetSummary.totalLimitMinor <= 0) {
                          return Text(
                            'Set budget',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ctaStyle,
                          );
                        }
                        return AnimatedMoney(
                          minor: budgetSummary.remainingMinor,
                          style: valueStyle,
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _BentoTile(
                    key: const Key('bento_goals'),
                    label: 'Savings goals',
                    icon: Icons.savings_outlined,
                    accent: colors.success,
                    trailing: hasGoals
                        ? ProgressRing(
                            progress: goals.progress,
                            size: 28,
                            stroke: 3.5,
                            color: colors.success,
                          )
                        : null,
                    onTap: () {
                      haptics.selection();
                      context.push(AppRoutes.goalsScreen);
                    },
                    content: goalsSummary.when(
                      loading: () =>
                          const LoadingSkeletonWidget(width: 72, height: 20),
                      error: (_, _) => Text('—', style: valueStyle),
                      data: (summary) {
                        if (summary.activeCount == 0 &&
                            summary.completedCount == 0) {
                          return Text(
                            'Create goal',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ctaStyle,
                          );
                        }
                        return AnimatedMoney(
                          minor: summary.savedMinor,
                          style: valueStyle,
                        );
                      },
                    ),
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

class _BentoTile extends StatelessWidget {
  const _BentoTile({
    required this.label,
    required this.icon,
    required this.accent,
    required this.content,
    required this.onTap,
    this.trailing,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color accent;
  final Widget content;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        splashColor: colors.brandContainer.withValues(alpha: 0.35),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineMuted),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 16, color: accent),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              content,
            ],
          ),
        ),
      ),
    );
  }
}
