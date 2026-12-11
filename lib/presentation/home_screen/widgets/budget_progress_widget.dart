import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Card with one animated progress row per budgeted category.
class BudgetProgressWidget extends StatelessWidget {
  /// Creates the card for [budgets], shown in the given order.
  const BudgetProgressWidget({super.key, required this.budgets});

  /// Categories that have a budget this month.
  final List<CategoryBudgetStatus> budgets;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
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
        child: Column(
          children: List.generate(budgets.length, (index) {
            final budget = budgets[index];
            return Column(
              key: ValueKey(budget.category.id),
              children: [
                _BudgetItemRow(budget: budget),
                if (index < budgets.length - 1)
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: colors.outlineMuted,
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class _BudgetItemRow extends ConsumerWidget {
  const _BudgetItemRow({required this.budget});

  final CategoryBudgetStatus budget;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final category = budget.category;
    final state = budget.state;
    final progressColor = switch (state) {
      BudgetState.over => colors.danger,
      BudgetState.nearLimit => colors.warning,
      BudgetState.onTrack || BudgetState.noBudget => category.color,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: category.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  CategoryIcons.of(category.iconKey),
                  size: 17,
                  color: category.color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  category.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: money.formatWhole(budget.spentMinor),
                          style: AppFonts.ibmPlexSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: progressColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        TextSpan(
                          text: ' / ${money.formatWhole(budget.limit)}',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: colors.textSecondary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state == BudgetState.over)
                    Text(
                      '${money.format(budget.overspentMinor)} over budget',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: colors.danger,
                      ),
                    )
                  else
                    Text(
                      '${money.format(budget.remainingMinor)} left',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: budget.progress),
              duration: motion.long,
              curve: AppMotion.standard,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                backgroundColor: colors.outlineMuted,
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                minHeight: 6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
