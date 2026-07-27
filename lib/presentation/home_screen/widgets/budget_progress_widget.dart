import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../home_screen.dart';
import '../../../theme/app_theme.dart';

class BudgetProgressWidget extends StatefulWidget {
  final List<BudgetModel> budgets;

  const BudgetProgressWidget({super.key, required this.budgets});

  @override
  State<BudgetProgressWidget> createState() => _BudgetProgressWidgetState();
}

class _BudgetProgressWidgetState extends State<BudgetProgressWidget>
    with SingleTickerProviderStateMixin {
  // TODO: Replace with [Riverpod/Bloc] for production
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
    Future.microtask(() => _barController.forward());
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

class _BudgetItemRow extends StatelessWidget {
  final BudgetModel budget;
  final Animation<double> barAnimation;

  const _BudgetItemRow({required this.budget, required this.barAnimation});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progressColor = budget.isOverBudget
        ? AppTheme.error
        : budget.isAtRisk
        ? AppTheme.warning
        : budget.color;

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
                  color: budget.color.withAlpha(31),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _iconFromName(budget.icon),
                  size: 16,
                  color: budget.color,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  budget.category,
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
                          text: '\$${budget.spentAmount.toStringAsFixed(0)}',
                          style: GoogleFonts.ibmPlexSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: progressColor,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        TextSpan(
                          text:
                              ' / \$${budget.budgetAmount.toStringAsFixed(0)}',
                          style: GoogleFonts.ibmPlexSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (budget.isOverBudget)
                    Text(
                      'Over budget',
                      style: GoogleFonts.ibmPlexSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.error,
                      ),
                    )
                  else
                    Text(
                      '\$${budget.remaining.toStringAsFixed(0)} left',
                      style: GoogleFonts.ibmPlexSans(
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
              builder: (_, __) => LinearProgressIndicator(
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

  IconData _iconFromName(String name) {
    switch (name) {
      case 'shopping_basket':
        return Icons.shopping_basket_rounded;
      case 'directions_car':
        return Icons.directions_car_rounded;
      case 'play_circle':
        return Icons.play_circle_rounded;
      case 'local_pharmacy':
        return Icons.local_pharmacy_rounded;
      case 'shopping_bag':
        return Icons.shopping_bag_rounded;
      default:
        return Icons.receipt_rounded;
    }
  }
}
