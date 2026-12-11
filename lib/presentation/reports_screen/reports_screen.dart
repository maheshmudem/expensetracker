import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/category_breakdown_widget.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/money_overview_widget.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/spent_summary_widget.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/total_assets_widget.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// "Analytics": spending, assets, cashflow and categories of one month.
///
/// Every section watches its own provider, so one failing section does not
/// blank the others.
class ReportsScreen extends ConsumerWidget {
  /// Creates the screen.
  const ReportsScreen({super.key});

  /// Number of months offered in the month picker, ending with the current.
  static const int _pickerMonths = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final month = ref.watch(selectedReportMonthProvider);
    final currentMonth = ref.watch(currentMonthProvider);
    final isTablet = MediaQuery.of(context).size.width >= 600;
    final bottomPad = AppNavigation.bottomClearance(context) + 16;

    // The same section widgets feed both layouts.
    final spent = SpentSummaryWidget(month: month);
    const assets = TotalAssetsWidget();
    final overview = MoneyOverviewWidget(month: month);
    final categoriesTitle = Text(
      'By Category',
      style: AppFonts.ibmPlexSans(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: colors.textPrimary,
      ),
    );
    final categories = CategoryBreakdownWidget(month: month);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 1,
        automaticallyImplyLeading: false,
        title: Text(
          'Analytics',
          style: AppFonts.ibmPlexSans(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        actions: [
          // Month selector: calendar icon + month label
          InkWell(
            key: const Key('report_month_chip'),
            onTap: () => _showMonthPicker(context, currentMonth),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.calendar_month_outlined,
                    size: 16,
                    color: colors.brand,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    month.year == currentMonth.year
                        ? month.shortLabel
                        : '${month.shortLabel} ${month.year}',
                    key: const Key('report_month_label'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.brand,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: isTablet
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(16, 8, 8, bottomPad),
                      child: Column(
                        children: [
                          StaggeredItem(index: 0, child: spent),
                          const SizedBox(height: 16),
                          StaggeredItem(index: 1, child: overview),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(8, 8, 16, bottomPad),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const StaggeredItem(index: 0, child: assets),
                          const SizedBox(height: 16),
                          StaggeredItem(index: 1, child: categoriesTitle),
                          const SizedBox(height: 10),
                          StaggeredItem(index: 2, child: categories),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    StaggeredItem(index: 0, child: spent),
                    const SizedBox(height: 16),
                    const StaggeredItem(index: 1, child: assets),
                    const SizedBox(height: 16),
                    StaggeredItem(index: 2, child: overview),
                    const SizedBox(height: 24),
                    StaggeredItem(index: 3, child: categoriesTitle),
                    const SizedBox(height: 10),
                    StaggeredItem(index: 4, child: categories),
                  ],
                ),
              ),
      ),
    );
  }

  void _showMonthPicker(BuildContext context, YearMonth currentMonth) {
    // Newest first: the current month, then the eleven before it.
    final months = [
      for (var i = 0; i < _pickerMonths; i++) currentMonth.addMonths(-i),
    ];
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        final motion = AppMotion.of(sheetContext);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Select Month',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                Consumer(
                  builder: (context, ref, _) {
                    final selected = ref.watch(selectedReportMonthProvider);
                    return Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final m in months)
                          InkWell(
                            onTap: () {
                              ref.read(hapticsProvider).selection();
                              ref
                                  .read(selectedReportMonthProvider.notifier)
                                  .select(m);
                              Navigator.pop(sheetContext);
                            },
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: motion.short,
                              curve: AppMotion.standard,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: m == selected
                                    ? colors.brandStrong
                                    : colors.surfaceMuted,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                m.longLabel,
                                style: AppFonts.ibmPlexSans(
                                  fontWeight: FontWeight.w600,
                                  color: m == selected
                                      ? colors.onBrand
                                      : colors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}
