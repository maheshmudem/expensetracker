import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/budget_overview_card.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/category_budget_card.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/edit_limit_sheet.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sizer/sizer.dart';

/// "Budget Manager": monthly limits per expense category for the current
/// month, with spending against each of them.
class BudgetScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _openEditSheet(CategoryBudgetStatus status, YearMonth month) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EditLimitSheet(status: status, month: month),
    );
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(currentMonthProvider);
    final statuses = ref.watch(budgetStatusProvider(month));

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // ── App Bar ──────────────────────────────────────────────────────
            SliverAppBar(
              expandedHeight: 0,
              floating: true,
              snap: true,
              backgroundColor: AppTheme.backgroundLight,
              elevation: 0,
              title: Text(
                'Budget Manager',
                style: AppFonts.ibmPlexSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1A1A1A),
                ),
              ),
              actions: [
                IconButton(
                  onPressed: () => context.push(AppRoutes.categoriesScreen),
                  icon: const Icon(
                    Icons.category_outlined,
                    color: AppTheme.primary,
                  ),
                  tooltip: 'Manage categories',
                ),
                IconButton(
                  onPressed: _showBudgetTips,
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    color: AppTheme.primary,
                  ),
                  tooltip: 'Budget tips',
                ),
              ],
            ),

            ...statuses.when<List<Widget>>(
              loading: () => const [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (_, _) => [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Text(
                      'Could not load your budgets.',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 13,
                        color: const Color(0xFF777777),
                      ),
                    ),
                  ),
                ),
              ],
              data: (items) => _buildContent(items, month),
            ),

            SliverToBoxAdapter(child: SizedBox(height: 3.h)),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildContent(
    List<CategoryBudgetStatus> items,
    YearMonth month,
  ) {
    final money = ref.watch(moneyFormatterProvider);
    final summary = BudgetSummary(items);
    final overCount = summary.overCount;
    final nearCount = summary.nearCount;

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 1.h),

              // ── Overview Card ─────────────────────────────────────────
              BudgetOverviewCard(
                summary: summary,
                monthLabel: month.longLabel,
                money: money,
              ),

              SizedBox(height: 2.h),

              // ── Alert Banner ──────────────────────────────────────────
              if (overCount > 0) ...[
                _AlertBanner(
                  message:
                      '$overCount ${overCount == 1 ? 'category has' : 'categories have'} exceeded the budget limit.',
                  color: AppTheme.error,
                  icon: Icons.warning_amber_rounded,
                ),
                SizedBox(height: 1.h),
              ] else if (nearCount > 0) ...[
                _AlertBanner(
                  message:
                      '$nearCount ${nearCount == 1 ? 'category is' : 'categories are'} approaching the limit.',
                  color: AppTheme.warning,
                  icon: Icons.notifications_active_rounded,
                ),
                SizedBox(height: 1.h),
              ],

              // ── Section Header ────────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Category Limits',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1A1A1A),
                    ),
                  ),
                  Text(
                    'Tap to edit',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 1.5.h),
            ],
          ),
        ),
      ),

      // ── Category Cards ────────────────────────────────────────────────
      if (items.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 4.h),
            child: EmptyStateWidget(
              icon: Icons.category_outlined,
              title: 'No expense categories',
              description: 'Add a category to start setting monthly limits.',
              ctaLabel: 'Manage categories',
              onCta: () => context.push(AppRoutes.categoriesScreen),
            ),
          ),
        )
      else
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: 4.w),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final status = items[index];
              return Padding(
                padding: EdgeInsets.only(bottom: 1.5.h),
                child: CategoryBudgetCard(
                  key: ValueKey('budget_card_${status.category.id}'),
                  status: status,
                  money: money,
                  onEdit: () => _openEditSheet(status, month),
                ),
              );
            }, childCount: items.length),
          ),
        ),
    ];
  }

  void _showBudgetTips() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.lightbulb_rounded, color: AppTheme.primary),
            const SizedBox(width: 8),
            Text(
              'Budget Tips',
              style: AppFonts.ibmPlexSans(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tipRow('50/30/20 Rule', 'Needs 50%, Wants 30%, Savings 20%'),
            const SizedBox(height: 10),
            _tipRow(
              'Track Weekly',
              'Review spending every week to stay on track',
            ),
            const SizedBox(height: 10),
            _tipRow('Buffer Zone', 'Set limits 10–15% below your actual max'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Got it',
              style: AppFonts.ibmPlexSans(
                color: AppTheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tipRow(String title, String desc) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.check_circle_rounded,
          color: AppTheme.primary,
          size: 16,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              Text(
                desc,
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  color: const Color(0xFF777777),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Alert Banner ──────────────────────────────────────────────────────────────

class _AlertBanner extends StatelessWidget {
  final String message;
  final Color color;
  final IconData icon;

  const _AlertBanner({
    required this.message,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppFonts.ibmPlexSans(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
