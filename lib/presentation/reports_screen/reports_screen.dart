import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/category_breakdown_widget.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/money_overview_widget.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/spent_summary_widget.dart';
import 'package:expensetracker/presentation/reports_screen/widgets/total_assets_widget.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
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
    final theme = Theme.of(context);
    final month = ref.watch(selectedReportMonthProvider);
    final currentMonth = ref.watch(currentMonthProvider);
    final isTablet = MediaQuery.of(context).size.width >= 600;

    // The same section widgets feed both layouts.
    final spent = SpentSummaryWidget(month: month);
    const assets = TotalAssetsWidget();
    final overview = MoneyOverviewWidget(month: month);
    final categoriesTitle = Text(
      'By Category',
      style: AppFonts.ibmPlexSans(
        fontSize: 17,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF1A1A1A),
      ),
    );
    final categories = CategoryBreakdownWidget(month: month);

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundLight,
        elevation: 0,
        scrolledUnderElevation: 1,
        automaticallyImplyLeading: false,
        title: Text(
          'Analytics',
          style: AppFonts.ibmPlexSans(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
        actions: [
          // Month selector: calendar icon + month label
          InkWell(
            key: const Key('report_month_chip'),
            onTap: () => _showMonthPicker(context, currentMonth),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.outlineLight),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    size: 16,
                    color: AppTheme.primary,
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
                      color: AppTheme.primary,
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
        child: isTablet
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 8, 100),
                      child: Column(
                        children: [spent, const SizedBox(height: 16), overview],
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(8, 8, 16, 100),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          assets,
                          const SizedBox(height: 16),
                          categoriesTitle,
                          const SizedBox(height: 10),
                          categories,
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    spent,
                    const SizedBox(height: 16),
                    assets,
                    const SizedBox(height: 16),
                    overview,
                    const SizedBox(height: 24),
                    categoriesTitle,
                    const SizedBox(height: 10),
                    categories,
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
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Month',
                style: AppFonts.ibmPlexSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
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
                            ref
                                .read(selectedReportMonthProvider.notifier)
                                .select(m);
                            Navigator.pop(sheetContext);
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: m == selected
                                  ? AppTheme.primary
                                  : AppTheme.surfaceVariantLight,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              m.longLabel,
                              style: AppFonts.ibmPlexSans(
                                fontWeight: FontWeight.w600,
                                color: m == selected
                                    ? Colors.white
                                    : const Color(0xFF555555),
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
      ),
    );
  }
}
