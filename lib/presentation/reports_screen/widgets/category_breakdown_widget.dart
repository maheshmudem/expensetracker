import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/report_card.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Spending per category in [month], against the budget where one is set.
class CategoryBreakdownWidget extends ConsumerStatefulWidget {
  /// Creates the section for [month].
  const CategoryBreakdownWidget({required this.month, super.key});

  /// The month shown.
  final YearMonth month;

  @override
  ConsumerState<CategoryBreakdownWidget> createState() =>
      _CategoryBreakdownWidgetState();
}

class _CategoryBreakdownWidgetState
    extends ConsumerState<CategoryBreakdownWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animCtrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _anim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic);
    _animCtrl.forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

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
  Widget build(BuildContext context) {
    return ref
        .watch(budgetStatusProvider(widget.month))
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
                  description:
                      'No spending or budgets in ${widget.month.longLabel}.',
                ),
              );
            }
            final money = ref.watch(moneyFormatterProvider);
            return ReportCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (index, status) in rows.indexed) ...[
                    _CategoryRow(
                      status: status,
                      money: money,
                      barAnimation: _anim,
                    ),
                    if (index < rows.length - 1)
                      const Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: AppTheme.outlineVariantLight,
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
  const _CategoryRow({
    required this.status,
    required this.money,
    required this.barAnimation,
  });

  final CategoryBudgetStatus status;
  final MoneyFormatter money;
  final Animation<double> barAnimation;

  /// Whole limits stay short (`$400`); a limit with cents keeps them.
  String get _limitLabel => status.limit % money.currency.minorPerMajor == 0
      ? money.formatWhole(status.limit)
      : money.format(status.limit);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = status.category;
    final barColor = switch (status.state) {
      BudgetState.over => AppTheme.error,
      BudgetState.nearLimit => AppTheme.warning,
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
              color: category.color.withAlpha(31),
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
                          color: theme.colorScheme.onSurface,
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
                          color: theme.colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                if (status.hasBudget) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: AnimatedBuilder(
                      animation: barAnimation,
                      builder: (_, _) => LinearProgressIndicator(
                        value: status.progress * barAnimation.value,
                        backgroundColor: AppTheme.outlineVariantLight,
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
                      const Icon(
                        Icons.warning_amber_rounded,
                        size: 12,
                        color: AppTheme.error,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Over by ${money.format(status.overspentMinor)}',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.error,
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
