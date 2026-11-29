import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Card with one progress row per budgeted category.
class BudgetProgressWidget extends StatefulWidget {
  /// Creates the card for [budgets], shown in the given order.
  const BudgetProgressWidget({super.key, required this.budgets});

  /// Categories that have a budget this month.
  final List<CategoryBudgetStatus> budgets;

  @override
  State<BudgetProgressWidget> createState() => _BudgetProgressWidgetState();
}

class _BudgetProgressWidgetState extends State<BudgetProgressWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _barController;
  late Animation<double> _barAnim;

  @override
  void initState() {
    super.initState();
    _barController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _barAnim = CurvedAnimation(
      parent: _barController,
      curve: Curves.easeOutCubic,
    );
    Future.microtask(() {
      if (mounted) _barController.forward();
    });
  }

  @override
  void dispose() {
    _barController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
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
        child: Column(
          children: List.generate(widget.budgets.length, (index) {
            final budget = widget.budgets[index];
            return Column(
              key: ValueKey(budget.category.id),
              children: [
                _BudgetItemRow(budget: budget, barAnimation: _barAnim),
                if (index < widget.budgets.length - 1)
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: AppTheme.outlineVariantLight,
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
  final CategoryBudgetStatus budget;
  final Animation<double> barAnimation;

  const _BudgetItemRow({required this.budget, required this.barAnimation});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final category = budget.category;
    final state = budget.state;
    final progressColor = switch (state) {
      BudgetState.over => AppTheme.error,
      BudgetState.nearLimit => AppTheme.warning,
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
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: category.color.withAlpha(31),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  CategoryIcons.of(category.iconKey),
                  size: 16,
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
                    color: theme.colorScheme.onSurface,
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
                            color: theme.colorScheme.onSurfaceVariant,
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
                        color: AppTheme.error,
                      ),
                    )
                  else
                    Text(
                      '${money.format(budget.remainingMinor)} left',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w400,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(100),
            child: AnimatedBuilder(
              animation: barAnimation,
              builder: (_, _) => LinearProgressIndicator(
                value: budget.progress * barAnimation.value,
                backgroundColor: AppTheme.outlineVariantLight,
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
