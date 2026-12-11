import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/goals/application/goal_providers.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/goals_screen/widgets/goal_sheet.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/progress_ring.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Grid of savings goals with animated progress rings and an overall summary.
class GoalsScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  void _openSheet([Goal? goal]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GoalSheet(goal: goal),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final goalsAsync = ref.watch(goalsProvider);
    final summaryAsync = ref.watch(goalsSummaryProvider);
    final money = ref.watch(moneyFormatterProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Savings Goals')),
      floatingActionButton: FloatingActionButton(
        key: const Key('goals_add_fab'),
        onPressed: _openSheet,
        backgroundColor: colors.brandStrong,
        foregroundColor: colors.onBrand,
        tooltip: 'New goal',
        child: const Icon(Icons.add_rounded),
      ),
      body: goalsAsync.when(
        loading: _buildLoading,
        error: (_, _) => Center(
          child: Text(
            'Goals could not be loaded.',
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ),
        data: (goals) {
          final summary =
              summaryAsync.value ??
              const GoalsSummary(
                savedMinor: 0,
                targetMinor: 0,
                activeCount: 0,
                completedCount: 0,
              );
          return _buildBody(colors, money, summary, goals);
        },
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 136,
          borderRadius: 20,
        ),
        SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: LoadingSkeletonWidget(
                width: double.infinity,
                height: 200,
                borderRadius: 20,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: LoadingSkeletonWidget(
                width: double.infinity,
                height: 200,
                borderRadius: 20,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(
    AppColors colors,
    MoneyFormatter money,
    GoalsSummary summary,
    List<Goal> goals,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600 ? 3 : 2;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            StaggeredItem(
              index: 0,
              child: _buildHeroCard(colors, money, summary),
            ),
            const SizedBox(height: 20),
            if (goals.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 32),
                child: EmptyStateWidget(
                  icon: Icons.flag_outlined,
                  title: 'No savings goals yet',
                  description:
                      'Set a target and track your progress one deposit at a '
                      'time.',
                  ctaLabel: 'New goal',
                  onCta: _openSheet,
                ),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: goals.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 222,
                ),
                itemBuilder: (context, index) {
                  final goal = goals[index];
                  return StaggeredItem(
                    index: index + 1,
                    child: _GoalCard(
                      goal: goal,
                      money: money,
                      onTap: () => context.push(AppRoutes.goalDetail(goal.id)),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }

  Widget _buildHeroCard(
    AppColors colors,
    MoneyFormatter money,
    GoalsSummary summary,
  ) {
    final pct = (summary.progress * 100).round();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: colors.heroGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total saved',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.onBrand.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AnimatedMoney(
                    minor: summary.savedMinor,
                    formatter: money,
                    textKey: const Key('goals_total_saved'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: colors.onBrand,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summary.targetMinor > 0
                      ? 'of ${money.format(summary.targetMinor)} target'
                      : 'Set your first target',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    color: colors.onBrand.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _HeroBadge(
                      label: '${summary.activeCount} active',
                      colors: colors,
                    ),
                    _HeroBadge(
                      label: '${summary.completedCount} completed',
                      colors: colors,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          ProgressRing(
            progress: summary.progress,
            size: 76,
            stroke: 7,
            color: colors.onBrand,
            trackColor: colors.onBrand.withValues(alpha: 0.25),
            child: Text(
              '$pct%',
              style: AppFonts.ibmPlexSans(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colors.onBrand,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.label, required this.colors});

  final String label;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.onBrand.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: AppFonts.ibmPlexSans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: colors.onBrand,
        ),
      ),
    );
  }
}

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    required this.goal,
    required this.money,
    required this.onTap,
  });

  final Goal goal;
  final MoneyFormatter money;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = goal.isCompleted ? colors.success : goal.color;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: Key('goal_card_${goal.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: goal.isCompleted
                  ? colors.success.withValues(alpha: 0.45)
                  : colors.outlineMuted,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: ProgressRing(
                  progress: goal.progress,
                  size: 68,
                  stroke: 6,
                  color: accent,
                  trackColor: colors.outlineMuted,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      CategoryIcons.of(goal.iconKey),
                      size: 22,
                      color: accent,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                goal.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.ibmPlexSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: AnimatedMoney(
                  minor: goal.savedMinor,
                  formatter: money,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Text(
                'of ${money.format(goal.targetMinor)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.ibmPlexSans(
                  fontSize: 11,
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${goal.percent}%',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (goal.isCompleted)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.successContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Reached!',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: colors.success,
                        ),
                      ),
                    )
                  else if (goal.targetDate != null)
                    Flexible(
                      child: Text(
                        DateFormat(
                          'MMM y',
                        ).format(LocalDate.parse(goal.targetDate!)),
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 11,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
