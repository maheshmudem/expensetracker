import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/budget_format.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:sizer/sizer.dart';

/// One expense category with its spending against the monthly limit.
class CategoryBudgetCard extends StatelessWidget {
  /// Creates the card; [onEdit] opens the limit editor.
  const CategoryBudgetCard({
    required this.status,
    required this.money,
    required this.onEdit,
    super.key,
  });

  /// Spending versus limit of the category.
  final CategoryBudgetStatus status;

  /// Formatter for the selected currency.
  final MoneyFormatter money;

  /// Called when the card is tapped.
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final category = status.category;
    final state = status.state;
    final isOver = state == BudgetState.over;

    final (statusLabel, statusColor) = switch (state) {
      BudgetState.over => ('Over budget', colors.danger),
      BudgetState.nearLimit => ('Near limit', colors.warning),
      BudgetState.onTrack => ('On track', colors.success),
      BudgetState.noBudget => ('No limit set', colors.textTertiary),
    };

    final progressColor = switch (state) {
      BudgetState.over => colors.danger,
      BudgetState.nearLimit => colors.warning,
      BudgetState.onTrack || BudgetState.noBudget => category.color,
    };

    return GestureDetector(
      onTap: onEdit,
      child: Container(
        padding: EdgeInsets.all(3.5.w),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isOver
                ? colors.danger.withValues(alpha: 0.45)
                : colors.outlineMuted,
          ),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header row
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: category.color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    CategoryIcons.of(category.iconKey),
                    color: category.color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            statusLabel,
                            style: AppFonts.ibmPlexSans(
                              fontSize: 11,
                              color: statusColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Text(
                          compactMoney(money, status.spentMinor),
                          style: AppFonts.ibmPlexSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isOver ? colors.danger : colors.textPrimary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (status.hasBudget)
                          Text(
                            ' / ${compactMoney(money, status.limit)}',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              color: colors.textTertiary,
                              fontWeight: FontWeight.w400,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      switch (state) {
                        BudgetState.noBudget => 'spent',
                        BudgetState.over =>
                          '${compactMoney(money, -status.overspentMinor)} over',
                        BudgetState.onTrack || BudgetState.nearLimit =>
                          '${compactMoney(money, status.remainingMinor)} left',
                      },
                      style: AppFonts.ibmPlexSans(
                        fontSize: 11,
                        color: isOver ? colors.danger : colors.textSecondary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.edit_rounded,
                  size: 16,
                  color: colors.brand.withValues(alpha: 0.7),
                ),
              ],
            ),

            SizedBox(height: 1.2.h),

            if (status.hasBudget)
              // Progress bar
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: status.progress),
                      duration: motion.long,
                      curve: AppMotion.standard,
                      builder: (_, value, _) => LinearProgressIndicator(
                        value: value,
                        backgroundColor: colors.outlineMuted,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          progressColor,
                        ),
                        minHeight: 7,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${status.percentUsed}% of budget used',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 10,
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Tap to set a monthly limit',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 10,
                    color: colors.textTertiary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
