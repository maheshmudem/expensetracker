import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

const List<String> _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

/// Reactive list of transactions for a single calendar day (`YYYY-MM-DD`).
final _dayTransactionsProvider = StreamProvider.autoDispose
    .family<List<TransactionEntry>, String>(
      (ref, day) => ref
          .watch(transactionRepositoryProvider)
          .watch(
            filter: TransactionFilter(fromDate: day, toDate: day),
            limit: 200,
          ),
    );

/// Monthly calendar heat map of daily spending with a detail list for the
/// selected day.
class CalendarViewWidget extends ConsumerStatefulWidget {
  /// Creates the calendar view.
  const CalendarViewWidget({super.key});

  @override
  ConsumerState<CalendarViewWidget> createState() => _CalendarViewWidgetState();
}

class _CalendarViewWidgetState extends ConsumerState<CalendarViewWidget> {
  late YearMonth _month;
  late String _selectedDay;

  @override
  void initState() {
    super.initState();
    _month = ref.read(currentMonthProvider);
    _selectedDay = ref.read(todayProvider);
  }

  void _changeMonth(YearMonth next) {
    ref.read(hapticsProvider).selection();
    final currentMonth = ref.read(currentMonthProvider);
    setState(() {
      _month = next;
      _selectedDay = next == currentMonth
          ? ref.read(todayProvider)
          : next.startDate;
    });
  }

  void _selectDay(String dateKey) {
    if (_selectedDay == dateKey) return;
    ref.read(hapticsProvider).selection();
    setState(() => _selectedDay = dateKey);
  }

  static Color? _heatColor(AppColors colors, int expenseMinor, int maxExpense) {
    if (expenseMinor <= 0 || maxExpense <= 0) return null;
    final ratio = (expenseMinor / maxExpense).clamp(0.0, 1.0);
    if (ratio >= 0.85) {
      return colors.danger.withValues(
        alpha: 0.24 + 0.20 * ((ratio - 0.85) / 0.15),
      );
    }
    return colors.brand.withValues(alpha: 0.12 + 0.36 * ratio);
  }

  static String _dayHeaderLabel(String date, String today) {
    if (date == today) return 'Today';
    if (date == LocalDate.addDays(today, -1)) return 'Yesterday';
    final sameYear = date.substring(0, 4) == today.substring(0, 4);
    return DateFormat(
      sameYear ? 'EEE, MMM d' : 'EEE, MMM d, y',
    ).format(LocalDate.parse(date));
  }

  static String _dayTotalsSummary(MoneyFormatter money, DayTotals? totals) {
    final expense = totals?.expenseMinor ?? 0;
    final income = totals?.incomeMinor ?? 0;
    if (expense > 0 && income > 0) {
      return '+${money.format(income)} · -${money.format(expense)}';
    }
    if (expense > 0) return '-${money.format(expense)}';
    if (income > 0) return '+${money.format(income)}';
    return 'No activity';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final theme = Theme.of(context);
    final today = ref.watch(todayProvider);
    final money = ref.watch(moneyFormatterProvider);
    final totalsAsync = ref.watch(dailyTotalsProvider(_month));
    final dayTransactionsAsync = ref.watch(
      _dayTransactionsProvider(_selectedDay),
    );

    final dailyTotals = totalsAsync.value ?? const <String, DayTotals>{};
    var maxExpense = 0;
    for (final totals in dailyTotals.values) {
      if (totals.expenseMinor > maxExpense) {
        maxExpense = totals.expenseMinor;
      }
    }

    final selectedTotals = dailyTotals[_selectedDay];

    return ListView(
      key: const Key('transactions_calendar_view'),
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        _buildMonthHeader(colors),
        const SizedBox(height: 12),
        _buildCalendarCard(colors, today, dailyTotals, maxExpense),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _dayHeaderLabel(_selectedDay, today),
                  key: const Key('calendar_selected_day_label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _dayTotalsSummary(money, selectedTotals),
                  key: const Key('calendar_selected_day_totals'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        dayTransactionsAsync.when(
          loading: () => const LoadingSkeletonWidget(
            width: double.infinity,
            height: 84,
            borderRadius: 20,
          ),
          error: (_, _) => _buildCard(
            colors,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Could not load transactions for this day.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ),
          data: (rows) {
            if (rows.isEmpty) {
              return _buildCard(
                colors,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: Text(
                    'No transactions on this day',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              );
            }
            return _buildCard(
              colors,
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    TransactionTile(
                      transaction: rows[i],
                      onTap: () =>
                          context.push(AppRoutes.editTransaction(rows[i].id)),
                    ),
                    if (i < rows.length - 1)
                      Divider(
                        height: 1,
                        indent: 68,
                        endIndent: 16,
                        color: colors.outlineMuted,
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildMonthHeader(AppColors colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineMuted),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('calendar_prev_month'),
            tooltip: 'Previous month',
            icon: const Icon(Icons.chevron_left_rounded),
            color: colors.textPrimary,
            onPressed: () => _changeMonth(_month.previous),
          ),
          Expanded(
            child: Text(
              _month.longLabel,
              key: const Key('calendar_month_label'),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.ibmPlexSans(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
          ),
          IconButton(
            key: const Key('calendar_next_month'),
            tooltip: 'Next month',
            icon: const Icon(Icons.chevron_right_rounded),
            color: colors.textPrimary,
            onPressed: () => _changeMonth(_month.next),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarCard(
    AppColors colors,
    String today,
    Map<String, DayTotals> dailyTotals,
    int maxExpense,
  ) {
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday;
    final leadingEmpty = firstWeekday - 1;
    final totalCells = leadingEmpty + _month.dayCount;
    final weekCount = (totalCells + 6) ~/ 7;

    return _buildCard(
      colors,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        child: Column(
          children: [
            Row(
              children: [
                for (final label in _weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (var week = 0; week < weekCount; week++) ...[
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: _buildDayCell(
                        colors: colors,
                        today: today,
                        dayNumber: week * 7 + col - leadingEmpty + 1,
                        dailyTotals: dailyTotals,
                        maxExpense: maxExpense,
                      ),
                    ),
                ],
              ),
              if (week < weekCount - 1) const SizedBox(height: 4),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDayCell({
    required AppColors colors,
    required String today,
    required int dayNumber,
    required Map<String, DayTotals> dailyTotals,
    required int maxExpense,
  }) {
    if (dayNumber < 1 || dayNumber > _month.dayCount) {
      return const SizedBox(height: 42);
    }
    final dateKey = '${_month.key}-${dayNumber.toString().padLeft(2, '0')}';
    final totals = dailyTotals[dateKey];
    final expenseMinor = totals?.expenseMinor ?? 0;
    final incomeMinor = totals?.incomeMinor ?? 0;
    final isSelected = dateKey == _selectedDay;
    final isToday = dateKey == today;
    final fillColor = _heatColor(colors, expenseMinor, maxExpense);

    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        button: true,
        selected: isSelected,
        label: dateKey,
        child: InkWell(
          onTap: () => _selectDay(dateKey),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            key: Key('calendar_day_$dateKey'),
            height: 40,
            decoration: BoxDecoration(
              color: fillColor,
              borderRadius: BorderRadius.circular(10),
              border: isSelected
                  ? Border.all(color: colors.brand, width: 2)
                  : isToday
                  ? Border.all(color: colors.outline)
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$dayNumber',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: isSelected || isToday
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: colors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                if (incomeMinor > 0)
                  Container(
                    key: Key('calendar_income_dot_$dateKey'),
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: colors.success,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  const SizedBox(height: 5),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard(AppColors colors, {required Widget child}) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}
