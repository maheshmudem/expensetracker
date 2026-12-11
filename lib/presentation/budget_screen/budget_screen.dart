import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/budget_overview_card.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/category_budget_card.dart';
import 'package:expensetracker/presentation/budget_screen/widgets/edit_limit_sheet.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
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

class _BudgetScreenState extends ConsumerState<BudgetScreen> {
  void _openEditSheet(CategoryBudgetStatus status, YearMonth month) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => EditLimitSheet(status: status, month: month),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final month = ref.watch(currentMonthProvider);
    final statuses = ref.watch(budgetStatusProvider(month));
    final bottomPad = AppNavigation.bottomClearance(context) + 16;

    return Scaffold(
      backgroundColor: colors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ── App Bar ──────────────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 0,
            floating: true,
            snap: true,
            backgroundColor: colors.background,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(
              'Budget Manager',
              style: AppFonts.ibmPlexSans(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            actions: [
              IconButton(
                onPressed: () => context.push(AppRoutes.categoriesScreen),
                icon: Icon(Icons.category_outlined, color: colors.brand),
                tooltip: 'Manage categories',
              ),
              IconButton(
                onPressed: _showBudgetTips,
                icon: Icon(Icons.info_outline_rounded, color: colors.brand),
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
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
            data: (items) => _buildContent(colors, items, month),
          ),

          SliverToBoxAdapter(child: SizedBox(height: bottomPad)),
        ],
      ),
    );
  }

  List<Widget> _buildContent(
    AppColors colors,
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
              StaggeredItem(
                index: 0,
                child: BudgetOverviewCard(
                  summary: summary,
                  monthLabel: month.longLabel,
                  money: money,
                ),
              ),

              SizedBox(height: 2.h),

              // ── Alert Banner ──────────────────────────────────────────
              if (overCount > 0) ...[
                StaggeredItem(
                  index: 1,
                  child: _AlertBanner(
                    message:
                        '$overCount ${overCount == 1 ? 'category has' : 'categories have'} exceeded the budget limit.',
                    color: colors.danger,
                    containerColor: colors.dangerContainer,
                    icon: Icons.warning_amber_rounded,
                  ),
                ),
                SizedBox(height: 1.h),
              ] else if (nearCount > 0) ...[
                StaggeredItem(
                  index: 1,
                  child: _AlertBanner(
                    message:
                        '$nearCount ${nearCount == 1 ? 'category is' : 'categories are'} approaching the limit.',
                    color: colors.warning,
                    containerColor: colors.warningContainer,
                    icon: Icons.notifications_active_rounded,
                  ),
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
                      color: colors.textPrimary,
                    ),
                  ),
                  Text(
                    'Tap to edit',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      color: colors.brand,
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
              return StaggeredItem(
                index: index + 1,
                offset: 16,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 1.5.h),
                  child: CategoryBudgetCard(
                    key: ValueKey('budget_card_${status.category.id}'),
                    status: status,
                    money: money,
                    onEdit: () => _openEditSheet(status, month),
                  ),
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
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(Icons.lightbulb_rounded, color: colors.brand),
              const SizedBox(width: 8),
              Text(
                'Budget Tips',
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _tipRow(
                colors,
                '50/30/20 Rule',
                'Needs 50%, Wants 30%, Savings 20%',
              ),
              const SizedBox(height: 10),
              _tipRow(
                colors,
                'Track Weekly',
                'Review spending every week to stay on track',
              ),
              const SizedBox(height: 10),
              _tipRow(
                colors,
                'Buffer Zone',
                'Set limits 10–15% below your actual max',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(
                'Got it',
                style: AppFonts.ibmPlexSans(
                  color: colors.brand,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tipRow(AppColors colors, String title, String desc) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle_rounded, color: colors.brand, size: 16),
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
                  color: colors.textPrimary,
                ),
              ),
              Text(
                desc,
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  color: colors.textSecondary,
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
  final Color containerColor;
  final IconData icon;

  const _AlertBanner({
    required this.message,
    required this.color,
    required this.containerColor,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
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
