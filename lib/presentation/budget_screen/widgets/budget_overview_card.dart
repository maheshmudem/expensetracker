import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/budget_format.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:sizer/sizer.dart';

/// Green gradient card with the month's total limit, progress and counts.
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
  Color get _barColor {
    final limit = summary.totalLimitMinor;
    final spent = summary.budgetedSpentMinor;
    if (limit <= 0) return Colors.white;
    if (spent > limit) return Colors.redAccent;
    if (spent * 100 >= limit * CategoryBudgetStatus.nearLimitPercent) {
      return Colors.orangeAccent;
    }
    return Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(4.w),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primary, Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(60),
            blurRadius: 16,
            offset: const Offset(0, 6),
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
                    color: Colors.white70,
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
                  color: Colors.white.withAlpha(30),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${(summary.progress * 100).toStringAsFixed(0)}% used',
                  style: AppFonts.ibmPlexSans(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 0.8.h),
          Text(
            compactMoney(money, summary.totalLimitMinor),
            key: const Key('budget_total_limit'),
            style: AppFonts.ibmPlexSans(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          SizedBox(height: 1.5.h),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: summary.progress,
              backgroundColor: Colors.white.withAlpha(40),
              valueColor: AlwaysStoppedAnimation<Color>(_barColor),
              minHeight: 8,
            ),
          ),
          SizedBox(height: 1.5.h),

          // Stats row
          Row(
            children: [
              Expanded(
                child: _statItem(
                  'Spent',
                  compactMoney(money, summary.budgetedSpentMinor),
                  valueKey: const Key('budget_total_spent'),
                ),
              ),
              Container(
                width: 1,
                height: 30,
                color: Colors.white.withAlpha(40),
              ),
              Expanded(
                child: _statItem(
                  'Remaining',
                  compactMoney(money, summary.remainingMinor),
                  valueKey: const Key('budget_total_remaining'),
                  center: true,
                ),
              ),
              Container(
                width: 1,
                height: 30,
                color: Colors.white.withAlpha(40),
              ),
              Expanded(
                child: _statItem(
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

  Widget _statItem(
    String label,
    String value, {
    required Key valueKey,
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
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              key: valueKey,
              style: AppFonts.ibmPlexSans(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
