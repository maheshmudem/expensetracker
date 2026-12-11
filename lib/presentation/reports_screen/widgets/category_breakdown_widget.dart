import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/report_card.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Spending per category in [month], against the budget where one is set.
class CategoryBreakdownWidget extends ConsumerWidget {
  /// Creates the section for [month].
  const CategoryBreakdownWidget({required this.month, super.key});

  /// The month shown.
  final YearMonth month;

  /// Categories with spending or a budget, highest spending first.
  /// Ties keep the categories' display order.
  static List<CategoryBudgetStatus> _relevant(
    List<CategoryBudgetStatus> items,
  ) {
    final indexed = [
      for (final (index, item) in items.indexed)
        if (item.spentMinor > 0 || item.hasBudget) (index, item),
    ];
    indexed.sort((a, b) {
      final bySpent = b.$2.spentMinor.compareTo(a.$2.spentMinor);
      return bySpent != 0 ? bySpent : a.$1.compareTo(b.$1);
    });
    return [for (final (_, item) in indexed) item];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    return ref
        .watch(budgetStatusProvider(month))
        .when(
          loading: () => const ReportLoadingCard(height: 120),
          error: (_, _) =>
              const ReportErrorCard(message: 'Could not load categories.'),
          data: (items) {
            final rows = _relevant(items);
            if (rows.isEmpty) {
              return ReportCard(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: EmptyStateWidget(
                  icon: Icons.pie_chart_outline_rounded,
                  title: 'Nothing to show yet',
                  description: 'No spending or budgets in ${month.longLabel}.',
                ),
              );
            }
            final money = ref.watch(moneyFormatterProvider);
            return ReportCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (index, status) in rows.indexed) ...[
                    _CategoryRow(status: status, money: money),
                    if (index < rows.length - 1)
                      Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: colors.outlineMuted,
                      ),
                  ],
                ],
              ),
            );
          },
        );
  }
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.status, required this.money});

  final CategoryBudgetStatus status;
  final MoneyFormatter money;

  /// Whole limits stay short (`$400`); a limit with cents keeps them.
  String get _limitLabel => status.limit % money.currency.minorPerMajor == 0
      ? money.formatWhole(status.limit)
      : money.format(status.limit);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final category = status.category;
    final barColor = switch (status.state) {
      BudgetState.over => colors.danger,
      BudgetState.nearLimit => colors.warning,
      BudgetState.onTrack || BudgetState.noBudget => category.color,
    };

    return Padding(
      key: ValueKey('report_category_${category.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: category.color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              CategoryIcons.of(category.iconKey),
              size: 18,
              color: category.color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        category.name,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      money.format(status.spentMinor),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: barColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (status.hasBudget)
                      Text(
                        ' / $_limitLabel',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: colors.textSecondary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (status.hasBudget) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: status.progress),
                      duration: motion.long,
                      curve: AppMotion.standard,
                      builder: (_, value, _) => LinearProgressIndicator(
                        value: value,
                        backgroundColor: colors.outlineMuted,
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                        minHeight: 5,
                      ),
                    ),
                  ),
                ],
                if (status.isOverBudget) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 12,
                        color: colors.danger,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Over by ${money.format(status.overspentMinor)}',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: colors.danger,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
