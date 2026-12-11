import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/budget_format.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:flutter/material.dart';
import 'package:sizer/sizer.dart';

/// Green gradient card with the month's total limit, animated progress and
/// counts.
class BudgetOverviewCard extends StatelessWidget {
  /// Creates the card for [summary].
  const BudgetOverviewCard({
    required this.summary,
    required this.monthLabel,
    required this.money,
    super.key,
  });

  /// Totals over all categories of the month.
  final BudgetSummary summary;

  /// The month being budgeted, for example "July 2026".
  final String monthLabel;

  /// Formatter for the selected currency.
  final MoneyFormatter money;

  /// Colour of the overall bar, using the same 80% rule as the categories.
  Color _barColor(AppColors colors) {
    final limit = summary.totalLimitMinor;
    final spent = summary.budgetedSpentMinor;
    if (limit <= 0) return colors.onBrand;
    if (spent > limit) {
      return Color.lerp(colors.danger, colors.onBrand, 0.35)!;
    }
    if (spent * 100 >= limit * CategoryBudgetStatus.nearLimitPercent) {
      return Color.lerp(colors.warning, colors.onBrand, 0.35)!;
    }
    return colors.onBrand;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final mutedOnBrand = colors.onBrand.withValues(alpha: 0.78);
    final hairlineOnBrand = colors.onBrand.withValues(alpha: 0.22);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(4.w),
      decoration: BoxDecoration(
        gradient: colors.heroGradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Monthly Budget · $monthLabel',
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.ibmPlexSans(
                    color: mutedOnBrand,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.onBrand.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${(summary.progress * 100).toStringAsFixed(0)}% used',
                  style: AppFonts.ibmPlexSans(
                    color: colors.onBrand,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 0.8.h),
          AnimatedMoney(
            minor: summary.totalLimitMinor,
            formatter: money,
            format: compactMoney,
            textKey: const Key('budget_total_limit'),
            style: AppFonts.ibmPlexSans(
              color: colors.onBrand,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: -0.5,
            ),
          ),
          SizedBox(height: 1.5.h),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: summary.progress),
              duration: motion.long,
              curve: AppMotion.standard,
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                backgroundColor: colors.onBrand.withValues(alpha: 0.2),
                valueColor: AlwaysStoppedAnimation<Color>(_barColor(colors)),
                minHeight: 8,
              ),
            ),
          ),
          SizedBox(height: 1.5.h),

          // Stats row
          Row(
            children: [
              Expanded(
                child: _statAmount(
                  colors,
                  'Spent',
                  summary.budgetedSpentMinor,
                  valueKey: const Key('budget_total_spent'),
                ),
              ),
              Container(width: 1, height: 30, color: hairlineOnBrand),
              Expanded(
                child: _statAmount(
                  colors,
                  'Remaining',
                  summary.remainingMinor,
                  valueKey: const Key('budget_total_remaining'),
                  center: true,
                ),
              ),
              Container(width: 1, height: 30, color: hairlineOnBrand),
              Expanded(
                child: _statText(
                  colors,
                  'Categories',
                  '${summary.okCount} OK',
                  valueKey: const Key('budget_ok_count'),
                  right: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statAmount(
    AppColors colors,
    String label,
    int minor, {
    required Key valueKey,
    bool center = false,
  }) {
    return _statFrame(
      colors,
      label,
      center: center,
      value: AnimatedMoney(
        minor: minor,
        formatter: money,
        format: compactMoney,
        textKey: valueKey,
        style: AppFonts.ibmPlexSans(
          color: colors.onBrand,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _statText(
    AppColors colors,
    String label,
    String value, {
    required Key valueKey,
    bool right = false,
  }) {
    return _statFrame(
      colors,
      label,
      right: right,
      value: Text(
        value,
        key: valueKey,
        style: AppFonts.ibmPlexSans(
          color: colors.onBrand,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _statFrame(
    AppColors colors,
    String label, {
    required Widget value,
    bool center = false,
    bool right = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(
        left: right || center ? 12 : 0,
        right: right ? 0 : 12,
      ),
      child: Column(
        crossAxisAlignment: right
            ? CrossAxisAlignment.end
            : center
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppFonts.ibmPlexSans(
              color: colors.onBrand.withValues(alpha: 0.78),
              fontSize: 11,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(fit: BoxFit.scaleDown, child: value),
        ],
      ),
    );
  }
}
