import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Horizontal strip of recurring bills due in the next 7 days.
///
/// Renders [SizedBox.shrink] when no recurring items are upcoming.
class UpcomingBillsWidget extends ConsumerWidget {
  /// Creates the strip.
  const UpcomingBillsWidget({super.key});

  static String _relativeDate(String date, String today) {
    if (date == today) return 'Today';
    if (date == LocalDate.addDays(today, 1)) return 'Tomorrow';
    return DateFormat('MMM d').format(LocalDate.parse(date));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(upcomingRecurringProvider).value;
    if (items == null || items.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = context.colors;
    final today = ref.watch(todayProvider);
    final haptics = ref.read(hapticsProvider);

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        key: const Key('home_upcoming_bills'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Upcoming bills',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                TextButton(
                  key: const Key('upcoming_bills_see_all'),
                  onPressed: () {
                    haptics.selection();
                    context.push(AppRoutes.recurringScreen);
                  },
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'See all',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.brand,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < items.length; i++) ...[
                    _UpcomingBillCard(
                      key: Key(
                        'upcoming_bill_${items[i].rule.id}_${items[i].date}',
                      ),
                      occurrence: items[i],
                      dateLabel: _relativeDate(items[i].date, today),
                      onTap: () {
                        haptics.selection();
                        context.push(AppRoutes.recurringScreen);
                      },
                    ),
                    if (i < items.length - 1) const SizedBox(width: 10),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingBillCard extends StatelessWidget {
  const _UpcomingBillCard({
    required this.occurrence,
    required this.dateLabel,
    required this.onTap,
    super.key,
  });

  final UpcomingOccurrence occurrence;
  final String dateLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rule = occurrence.rule;
    final isTransfer = rule.type == TransactionType.transfer;
    final isIncome = rule.type == TransactionType.income;
    final iconColor = rule.color;

    return SizedBox(
      width: 152,
      child: Material(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: colors.brandContainer.withValues(alpha: 0.35),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.outlineMuted),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isTransfer
                            ? Icons.swap_horiz_rounded
                            : CategoryIcons.of(rule.iconKey),
                        size: 15,
                        color: iconColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        dateLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: dateLabel == 'Today'
                              ? colors.warning
                              : colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  rule.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedMoney(
                  minor: rule.amountMinor,
                  format: (money, minor) => isIncome
                      ? '+${money.format(minor)}'
                      : money.format(minor),
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isIncome ? colors.success : colors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
