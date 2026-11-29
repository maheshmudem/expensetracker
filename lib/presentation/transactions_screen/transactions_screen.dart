import 'dart:async';

import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/transactions_screen/widgets/filter_widgets.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Choices of the date-range sheet.
enum _DatePreset { thisMonth, lastMonth, last30Days, custom }

/// Full transaction history with search, filters, swipe-to-delete and
/// "load more" pagination.
class TransactionsScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  static const Duration _debounce = Duration(milliseconds: 300);

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchTimer;

  /// Rows swiped away that the list stream has not removed yet.
  final Set<String> _dismissed = {};

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ── Search ────────────────────────────────────────────────────────────

  void _onSearchChanged(String text) {
    setState(() {}); // shows or hides the clear button
    _searchTimer?.cancel();
    _searchTimer = Timer(_debounce, () {
      if (!mounted) return;
      ref.read(transactionFilterProvider.notifier).setQuery(text.trim());
    });
  }

  void _clearSearch() {
    _searchTimer?.cancel();
    setState(_searchController.clear);
    ref.read(transactionFilterProvider.notifier).setQuery('');
  }

  void _clearAll() {
    _searchTimer?.cancel();
    setState(_searchController.clear);
    ref.read(transactionFilterProvider.notifier).clear();
  }

  // ── Filters ───────────────────────────────────────────────────────────

  void _setFilter(TransactionFilter filter) =>
      ref.read(transactionFilterProvider.notifier).set(filter);

  void _setType(TransactionType? type) {
    final filter = ref.read(transactionFilterProvider);
    _setFilter(
      type == null
          ? filter.copyWith(clearType: true)
          : filter.copyWith(type: type),
    );
  }

  Future<void> _pickCategory(
    List<Category> expenseCategories,
    List<Category> incomeCategories,
  ) async {
    FilterSheetOption<String> option(Category category) => FilterSheetOption(
      category.id,
      category.name,
      icon: CategoryIcons.of(category.iconKey),
      color: category.color,
    );

    final choice = await showFilterSheet<String>(
      context,
      title: 'Category',
      selected: ref.read(transactionFilterProvider).categoryId,
      options: [
        const FilterSheetOption(null, 'All categories'),
        if (expenseCategories.isNotEmpty)
          const FilterSheetOption.header('Expenses'),
        ...expenseCategories.map(option),
        if (incomeCategories.isNotEmpty)
          const FilterSheetOption.header('Income'),
        ...incomeCategories.map(option),
      ],
    );
    if (choice == null || !mounted) return;
    final filter = ref.read(transactionFilterProvider);
    final id = choice.value;
    _setFilter(
      id == null
          ? filter.copyWith(clearCategory: true)
          : filter.copyWith(categoryId: id),
    );
  }

  Future<void> _pickAccount(List<Account> accounts) async {
    final choice = await showFilterSheet<String>(
      context,
      title: 'Account',
      selected: ref.read(transactionFilterProvider).accountId,
      options: [
        const FilterSheetOption(null, 'All accounts'),
        for (final account in accounts)
          FilterSheetOption(
            account.id,
            account.name,
            icon: Icons.account_balance_wallet_outlined,
          ),
      ],
    );
    if (choice == null || !mounted) return;
    final filter = ref.read(transactionFilterProvider);
    final id = choice.value;
    _setFilter(
      id == null
          ? filter.copyWith(clearAccount: true)
          : filter.copyWith(accountId: id),
    );
  }

  Future<void> _pickDates(String today) async {
    final current = ref.read(transactionFilterProvider);
    final choice = await showFilterSheet<_DatePreset>(
      context,
      title: 'Date range',
      selected: _presetOf(current, today),
      options: const [
        FilterSheetOption(null, 'All time'),
        FilterSheetOption(_DatePreset.thisMonth, 'This month'),
        FilterSheetOption(_DatePreset.lastMonth, 'Last month'),
        FilterSheetOption(_DatePreset.last30Days, 'Last 30 days'),
        FilterSheetOption(_DatePreset.custom, 'Custom…'),
      ],
    );
    if (choice == null || !mounted) return;

    final preset = choice.value;
    if (preset == null) {
      _setFilter(
        ref.read(transactionFilterProvider).copyWith(clearDates: true),
      );
      return;
    }
    if (preset != _DatePreset.custom) {
      final (from, to) = _rangeOf(preset, today);
      _setFilter(
        ref
            .read(transactionFilterProvider)
            .copyWith(fromDate: from, toDate: to),
      );
      return;
    }

    final lastDate = LocalDate.parse(today);
    DateTimeRange? initial;
    final from = current.fromDate;
    final to = current.toDate;
    if (from != null && to != null) {
      final end = to.compareTo(today) > 0 ? today : to;
      if (from.compareTo(end) <= 0) {
        initial = DateTimeRange(
          start: LocalDate.parse(from),
          end: LocalDate.parse(end),
        );
      }
    }
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: lastDate,
      currentDate: lastDate,
      initialDateRange: initial,
    );
    if (picked == null || !mounted) return;
    _setFilter(
      ref
          .read(transactionFilterProvider)
          .copyWith(
            fromDate: LocalDate.of(picked.start),
            toDate: LocalDate.of(picked.end),
          ),
    );
  }

  /// First and last day (both inclusive) of a preset.
  static (String, String) _rangeOf(_DatePreset preset, String today) {
    final month = YearMonth.parse(today);
    return switch (preset) {
      _DatePreset.thisMonth => (
        month.startDate,
        LocalDate.addDays(month.endDateExclusive, -1),
      ),
      _DatePreset.lastMonth => (
        month.previous.startDate,
        LocalDate.addDays(month.startDate, -1),
      ),
      _DatePreset.last30Days ||
      _DatePreset.custom => (LocalDate.addDays(today, -29), today),
    };
  }

  /// The preset matching the filter's dates; `null` when no dates are set.
  static _DatePreset? _presetOf(TransactionFilter filter, String today) {
    final from = filter.fromDate;
    final to = filter.toDate;
    if (from == null && to == null) return null;
    for (final preset in const [
      _DatePreset.thisMonth,
      _DatePreset.lastMonth,
      _DatePreset.last30Days,
    ]) {
      if (_rangeOf(preset, today) == (from, to)) return preset;
    }
    return _DatePreset.custom;
  }

  static String _dateChipLabel(TransactionFilter filter, String today) {
    switch (_presetOf(filter, today)) {
      case null:
        return 'Date';
      case _DatePreset.thisMonth:
        return 'This month';
      case _DatePreset.lastMonth:
        return 'Last month';
      case _DatePreset.last30Days:
        return 'Last 30 days';
      case _DatePreset.custom:
        final year = today.substring(0, 4);
        String short(String? date) {
          if (date == null) return '…';
          final pattern = date.startsWith(year) ? 'MMM d' : 'MMM d, y';
          return DateFormat(pattern).format(LocalDate.parse(date));
        }
        return '${short(filter.fromDate)} – ${short(filter.toDate)}';
    }
  }

  // ── Row actions ───────────────────────────────────────────────────────

  Future<void> _delete(TransactionEntry entry) async {
    setState(() => _dismissed.add(entry.id));
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(transactionRepositoryProvider);

    final result = await repository.delete(entry.id);
    final failure = result.failureOrNull;
    if (failure != null) {
      if (mounted) setState(() => _dismissed.remove(entry.id));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
      return;
    }

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Transaction deleted'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              final restored = await repository.restore(entry.id);
              final restoreFailure = restored.failureOrNull;
              if (restoreFailure != null) {
                messenger.showSnackBar(
                  SnackBar(content: Text(restoreFailure.message)),
                );
              } else if (mounted) {
                setState(() => _dismissed.remove(entry.id));
              }
            },
          ),
        ),
      );
  }

  void _loadMore() {
    if (!mounted) return;
    final list = ref.read(transactionListProvider);
    final rows = list.value;
    if (list.isLoading || rows == null) return;
    if (rows.length >= ref.read(transactionPageSizeProvider)) {
      ref.read(transactionPageSizeProvider.notifier).loadMore();
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final today = ref.watch(todayProvider);
    final filter = ref.watch(transactionFilterProvider);
    final pageSize = ref.watch(transactionPageSizeProvider);
    final listAsync = ref.watch(transactionListProvider);
    final expenseCategories =
        ref.watch(categoriesProvider(CategoryKind.expense)).value ??
        const <Category>[];
    final incomeCategories =
        ref.watch(categoriesProvider(CategoryKind.income)).value ??
        const <Category>[];
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];

    // Forget swiped rows once the stream no longer contains them.
    ref.listen(transactionListProvider, (_, next) {
      final rows = next.value;
      if (rows == null || next.isLoading || _dismissed.isEmpty) return;
      final ids = rows.map((row) => row.id).toSet();
      if (_dismissed.any((id) => !ids.contains(id))) {
        setState(() => _dismissed.removeWhere((id) => !ids.contains(id)));
      }
    });

    final isFiltering =
        filter.hasFilters ||
        filter.query.isNotEmpty ||
        _searchController.text.isNotEmpty;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(AppRoutes.homeScreen),
        ),
        title: const Text('Transactions'),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: _buildSearchField(theme),
            ),
            _buildFilterBar(
              filter: filter,
              today: today,
              expenseCategories: expenseCategories,
              incomeCategories: incomeCategories,
              accounts: accounts,
            ),
            _buildSummary(
              theme: theme,
              money: money,
              rows: listAsync.value,
              pageSize: pageSize,
              isFiltering: isFiltering,
            ),
            Expanded(
              child: listAsync.when(
                skipLoadingOnReload: true,
                skipLoadingOnRefresh: true,
                loading: () => const _LoadingList(),
                error: (_, _) => _buildError(theme),
                data: (rows) => _buildData(
                  theme: theme,
                  money: money,
                  today: today,
                  rows: rows,
                  hasMore: rows.length >= pageSize,
                  isReloading: listAsync.isLoading,
                  pageSize: pageSize,
                  isFiltering: isFiltering,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchField(ThemeData theme) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: color, width: width),
    );
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      style: AppFonts.ibmPlexSans(
        fontSize: 15,
        color: theme.colorScheme.onSurface,
      ),
      decoration: InputDecoration(
        hintText: 'Search merchant, note or category',
        prefixIcon: const Icon(
          Icons.search_rounded,
          size: 20,
          color: Color(0xFF777777),
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                tooltip: 'Clear search',
                color: const Color(0xFF777777),
                onPressed: _clearSearch,
              ),
        filled: true,
        fillColor: AppTheme.surfaceLight,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: border(AppTheme.outlineLight, 1),
        enabledBorder: border(AppTheme.outlineLight, 1),
        focusedBorder: border(AppTheme.primary, 2),
      ),
    );
  }

  Widget _buildFilterBar({
    required TransactionFilter filter,
    required String today,
    required List<Category> expenseCategories,
    required List<Category> incomeCategories,
    required List<Account> accounts,
  }) {
    String? categoryName;
    for (final category in [...expenseCategories, ...incomeCategories]) {
      if (category.id == filter.categoryId) categoryName = category.name;
    }
    String? accountName;
    for (final account in accounts) {
      if (account.id == filter.accountId) accountName = account.name;
    }
    final hasDates = filter.fromDate != null || filter.toDate != null;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          FilterPill(
            key: const Key('type_chip_all'),
            label: 'All',
            selected: filter.type == null,
            onTap: () => _setType(null),
          ),
          for (final type in TransactionType.values)
            FilterPill(
              key: Key('type_chip_${type.name}'),
              label: type.label,
              selected: filter.type == type,
              onTap: () => _setType(type),
            ),
          FilterPill(
            key: const Key('category_chip'),
            label: filter.categoryId == null
                ? 'Category'
                : categoryName ?? 'Category',
            selected: filter.categoryId != null,
            opensSheet: true,
            onTap: () => _pickCategory(expenseCategories, incomeCategories),
          ),
          FilterPill(
            key: const Key('account_chip'),
            label: filter.accountId == null
                ? 'Account'
                : accountName ?? 'Account',
            selected: filter.accountId != null,
            opensSheet: true,
            onTap: () => _pickAccount(accounts),
          ),
          FilterPill(
            key: const Key('date_chip'),
            label: _dateChipLabel(filter, today),
            icon: Icons.calendar_today_outlined,
            selected: hasDates,
            opensSheet: true,
            onTap: () => _pickDates(today),
          ),
        ],
      ),
    );
  }

  Widget _buildError(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Could not load your transactions.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(transactionListProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmpty(ThemeData theme, {required bool isFiltering}) {
    if (!isFiltering) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: EmptyStateWidget(
            icon: Icons.receipt_long_outlined,
            title: 'No transactions yet',
            description:
                'Add your first expense or income and it will show up here.',
            ctaLabel: 'Add transaction',
            onCta: () => context.go(AppRoutes.addExpenseScreen),
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 72,
              color: theme.colorScheme.outline,
            ),
            const SizedBox(height: 16),
            Text(
              'No transactions match',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Try a different search or remove some filters.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: _clearAll,
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }

  List<TransactionEntry> _visible(List<TransactionEntry> rows) =>
      _dismissed.isEmpty
      ? rows
      : rows.where((row) => !_dismissed.contains(row.id)).toList();

  /// Count of visible rows, their totals while filtering, and "Clear".
  Widget _buildSummary({
    required ThemeData theme,
    required MoneyFormatter money,
    required List<TransactionEntry>? rows,
    required int pageSize,
    required bool isFiltering,
  }) {
    var summary = '';
    if (rows != null) {
      final visible = _visible(rows);
      final hasMore = rows.length >= pageSize;
      var incomeMinor = 0;
      var expenseMinor = 0;
      for (final row in visible) {
        if (row.type == TransactionType.income) incomeMinor += row.amountMinor;
        if (row.type == TransactionType.expense) {
          expenseMinor += row.amountMinor;
        }
      }
      final count = '${visible.length}${hasMore ? '+' : ''}';
      final noun = visible.length == 1 && !hasMore
          ? 'transaction'
          : 'transactions';
      summary = isFiltering
          ? '$count $noun · Income ${money.format(incomeMinor)} · '
                'Expenses ${money.format(expenseMinor)}'
          : '$count $noun';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              summary,
              key: const Key('transactions_summary'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppFonts.ibmPlexSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (isFiltering)
            TextButton(
              key: const Key('clear_filters'),
              onPressed: _clearAll,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Clear',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildData({
    required ThemeData theme,
    required MoneyFormatter money,
    required String today,
    required List<TransactionEntry> rows,
    required bool hasMore,
    required bool isReloading,
    required int pageSize,
    required bool isFiltering,
  }) {
    final visible = _visible(rows);
    if (visible.isEmpty) return _buildEmpty(theme, isFiltering: isFiltering);

    final groups = <_DayGroup>[];
    for (final row in visible) {
      if (groups.isEmpty || groups.last.date != row.localDate) {
        groups.add(_DayGroup(row.localDate));
      }
      groups.last.rows.add(row);
      switch (row.type) {
        case TransactionType.income:
          groups.last.netMinor += row.amountMinor;
        case TransactionType.expense:
          groups.last.netMinor -= row.amountMinor;
        case TransactionType.transfer:
          break;
      }
    }

    final showFooter = hasMore || isReloading;

    return ListView.builder(
      key: const Key('transactions_list'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      itemCount: groups.length + (showFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == groups.length) {
          return _LoadMoreRow(
            key: ValueKey('more_${pageSize}_$isReloading'),
            onShown: hasMore && !isReloading ? _loadMore : null,
          );
        }
        return _buildGroup(theme, money, today, groups[index]);
      },
    );
  }

  Widget _buildGroup(
    ThemeData theme,
    MoneyFormatter money,
    String today,
    _DayGroup group,
  ) {
    final rows = group.rows;
    return Column(
      key: ValueKey('day_${group.date}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _dayLabel(group.date, today),
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Text(
                money.formatSigned(group.netMinor),
                key: Key('day_total_${group.date}'),
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: group.netMinor > 0
                      ? AppTheme.success
                      : theme.colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Container(
          clipBehavior: Clip.antiAlias,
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
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                Dismissible(
                  key: ValueKey('txn_${rows[i].id}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: AppTheme.error,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      color: Colors.white,
                    ),
                  ),
                  onDismissed: (_) => _delete(rows[i]),
                  child: Material(
                    color: AppTheme.surfaceLight,
                    child: TransactionTile(
                      transaction: rows[i],
                      onTap: () =>
                          context.push(AppRoutes.editTransaction(rows[i].id)),
                    ),
                  ),
                ),
                if (i < rows.length - 1)
                  const Divider(
                    height: 1,
                    indent: 68,
                    endIndent: 16,
                    color: AppTheme.outlineVariantLight,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// `Today`, `Yesterday`, `Fri, Jul 24` or `Wed, Dec 31, 2025`.
  static String _dayLabel(String date, String today) {
    if (date == today) return 'Today';
    if (date == LocalDate.addDays(today, -1)) return 'Yesterday';
    final sameYear = date.substring(0, 4) == today.substring(0, 4);
    return DateFormat(
      sameYear ? 'EEE, MMM d' : 'EEE, MMM d, y',
    ).format(LocalDate.parse(date));
  }
}

/// The visible rows of one calendar day.
class _DayGroup {
  _DayGroup(this.date);

  /// `YYYY-MM-DD`.
  final String date;

  final List<TransactionEntry> rows = [];

  /// Income minus expenses of [rows], in minor units.
  int netMinor = 0;
}

/// Spinner at the end of the list; reports once when it is first built,
/// which happens when the user scrolls near the end.
class _LoadMoreRow extends StatefulWidget {
  const _LoadMoreRow({required this.onShown, super.key});

  final VoidCallback? onShown;

  @override
  State<_LoadMoreRow> createState() => _LoadMoreRowState();
}

class _LoadMoreRowState extends State<_LoadMoreRow> {
  @override
  void initState() {
    super.initState();
    final onShown = widget.onShown;
    if (onShown != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) onShown();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

/// Placeholder rows shown while the first page loads.
class _LoadingList extends StatelessWidget {
  const _LoadingList();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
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
          children: [
            for (var i = 0; i < 6; i++)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                child: Row(
                  children: [
                    LoadingSkeletonWidget(
                      width: 44,
                      height: 44,
                      borderRadius: 22,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          LoadingSkeletonWidget(width: 140, height: 14),
                          SizedBox(height: 6),
                          LoadingSkeletonWidget(width: 90, height: 10),
                        ],
                      ),
                    ),
                    SizedBox(width: 8),
                    LoadingSkeletonWidget(width: 64, height: 14),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
