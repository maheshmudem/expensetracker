import 'package:expensetracker/features/insights/application/insight_providers.dart';
import 'package:expensetracker/features/insights/domain/insight.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A single rounded-18 insight card tinted by [Insight.tone].
///
/// Formats amounts lazily with `moneyFormatterProvider` so privacy mode
/// hides figures immediately.
class InsightCard extends ConsumerWidget {
  /// Creates a card for [insight].
  const InsightCard({required this.insight, super.key});

  /// Insight to display.
  final Insight insight;

  static IconData _iconFor(InsightKind kind) => switch (kind) {
    InsightKind.categoryUp => Icons.trending_up_rounded,
    InsightKind.categoryDown => Icons.trending_down_rounded,
    InsightKind.projectedOverBudget => Icons.warning_amber_rounded,
    InsightKind.projectedUnderBudget => Icons.verified_outlined,
    InsightKind.biggestExpense => Icons.receipt_long_rounded,
    InsightKind.noSpendStreak => Icons.local_fire_department_rounded,
    InsightKind.subscriptionsShare => Icons.repeat_rounded,
    InsightKind.goalBehind => Icons.flag_outlined,
    InsightKind.goalOnTrack => Icons.savings_outlined,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final (accent, container) = switch (insight.tone) {
      InsightTone.positive => (colors.success, colors.successContainer),
      InsightTone.neutral => (colors.info, colors.surfaceMuted),
      InsightTone.warning => (colors.warning, colors.warningContainer),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: container,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_iconFor(insight.kind), size: 20, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  insight.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  insight.message(money),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Swipeable carousel of ranked monthly insights with animated dot indicators.
///
/// Renders [SizedBox.shrink] while loading or when there are no insights.
class InsightCarousel extends ConsumerStatefulWidget {
  /// Creates the carousel.
  const InsightCarousel({
    this.padding = const EdgeInsets.only(top: 16),
    super.key,
  });

  /// Outer padding applied only when at least one insight is visible.
  final EdgeInsetsGeometry padding;

  @override
  ConsumerState<InsightCarousel> createState() => _InsightCarouselState();
}

class _InsightCarouselState extends ConsumerState<InsightCarousel> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insights = ref.watch(insightsProvider).value;
    if (insights == null || insights.isEmpty) return const SizedBox.shrink();

    final colors = context.colors;
    final motion = AppMotion.of(context);
    final activeIndex = _page.clamp(0, insights.length - 1);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.35);
    final cardHeight = 108.0 * scale;

    return Padding(
      padding: widget.padding,
      child: Column(
        key: const Key('home_insights_carousel'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: cardHeight,
            child: PageView.builder(
              controller: _controller,
              itemCount: insights.length,
              onPageChanged: (index) => setState(() => _page = index),
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: InsightCard(
                  key: Key('insight_card_${insights[index].kind.name}'),
                  insight: insights[index],
                ),
              ),
            ),
          ),
          if (insights.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < insights.length; i++)
                  AnimatedContainer(
                    duration: motion.short,
                    curve: AppMotion.standard,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == activeIndex ? 18 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == activeIndex ? colors.brand : colors.outline,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
