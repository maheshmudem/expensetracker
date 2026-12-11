import 'dart:async';

import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/tags/application/tag_providers.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/transactions_screen/widgets/calendar_view_widget.dart';
import 'package:expensetracker/presentation/transactions_screen/widgets/filter_widgets.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:expensetracker/widget/transaction_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Choices of the date-range sheet.
enum _DatePreset { thisMonth, lastMonth, last30Days, custom }

/// Display mode of the history screen.
enum _TransactionsView { list, calendar }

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

  _TransactionsView _view = _TransactionsView.list;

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
    ref.read(hapticsProvider).selection();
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
    ref.read(hapticsProvider).selection();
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
    ref.read(hapticsProvider).selection();
    final filter = ref.read(transactionFilterProvider);
    final id = choice.value;
    _setFilter(
      id == null
          ? filter.copyWith(clearAccount: true)
          : filter.copyWith(accountId: id),
    );
  }

  Future<void> _pickTag(List<Tag> tags) async {
    final choice = await showFilterSheet<String>(
      context,
      title: 'Tag',
      selected: ref.read(transactionFilterProvider).tagId,
      options: [
        const FilterSheetOption(null, 'All tags'),
        for (final tag in tags)
          FilterSheetOption(
            tag.id,
            tag.name,
            icon: Icons.label_outline_rounded,
            color: tag.color,
          ),
      ],
    );
    if (choice == null || !mounted) return;
    ref.read(hapticsProvider).selection();
    final filter = ref.read(transactionFilterProvider);
    final id = choice.value;
    _setFilter(
      id == null ? filter.copyWith(clearTag: true) : filter.copyWith(tagId: id),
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
      ref.read(hapticsProvider).selection();
      _setFilter(
        ref.read(transactionFilterProvider).copyWith(clearDates: true),
      );
      return;
    }
    if (preset != _DatePreset.custom) {
      ref.read(hapticsProvider).selection();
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
    ref.read(hapticsProvider).selection();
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
    ref.read(hapticsProvider).warning();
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
    final colors = context.colors;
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
    final tags = ref.watch(tagsProvider).value ?? const <Tag>[];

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
      backgroundColor: colors.background,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back',
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(AppRoutes.homeScreen),
        ),
        title: const Text('Transactions'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: _ViewToggle(
              selected: _view,
              onSelected: (next) {
                if (next == _view) return;
                ref.read(hapticsProvider).selection();
                setState(() => _view = next);
              },
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _view == _TransactionsView.calendar
            ? const CalendarViewWidget()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    child: _buildSearchField(colors),
                  ),
                  _buildFilterBar(
                    filter: filter,
                    today: today,
                    expenseCategories: expenseCategories,
                    incomeCategories: incomeCategories,
                    accounts: accounts,
                    tags: tags,
                  ),
                  _buildSummary(
                    colors: colors,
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
                      error: (_, _) => _buildError(theme, colors),
                      data: (rows) => _buildData(
                        theme: theme,
                        colors: colors,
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

  Widget _buildSearchField(AppColors colors) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      style: AppFonts.ibmPlexSans(fontSize: 15, color: colors.textPrimary),
      decoration: InputDecoration(
        hintText: 'Search merchant, note or category',
        prefixIcon: Icon(
          Icons.search_rounded,
          size: 20,
          color: colors.textSecondary,
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Icons.close_rounded, size: 20),
                tooltip: 'Clear search',
                color: colors.textSecondary,
                onPressed: _clearSearch,
              ),
        filled: true,
        fillColor: colors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: border(colors.outline, 1),
        enabledBorder: border(colors.outline, 1),
        focusedBorder: border(colors.brand, 2),
      ),
    );
  }

  Widget _buildFilterBar({
    required TransactionFilter filter,
    required String today,
    required List<Category> expenseCategories,
    required List<Category> incomeCategories,
    required List<Account> accounts,
    required List<Tag> tags,
  }) {
    String? categoryName;
    for (final category in [...expenseCategories, ...incomeCategories]) {
      if (category.id == filter.categoryId) categoryName = category.name;
    }
    String? accountName;
    for (final account in accounts) {
      if (account.id == filter.accountId) accountName = account.name;
    }
    String? tagName;
    for (final tag in tags) {
      if (tag.id == filter.tagId) tagName = tag.name;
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
            key: const Key('tag_chip'),
            label: filter.tagId == null ? 'Tag' : tagName ?? 'Tag',
            icon: Icons.label_outline_rounded,
            selected: filter.tagId != null,
            opensSheet: true,
            onTap: () => _pickTag(tags),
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

  Widget _buildError(ThemeData theme, AppColors colors) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Could not load your transactions.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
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

  Widget _buildEmpty(
    ThemeData theme,
    AppColors colors, {
    required bool isFiltering,
  }) {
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
              color: colors.textTertiary,
            ),
            const SizedBox(height: 16),
            Text(
              'No transactions match',
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Try a different search or remove some filters.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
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
    required AppColors colors,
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
                color: colors.textSecondary,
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
                  color: colors.brand,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildData({
    required ThemeData theme,
    required AppColors colors,
    required MoneyFormatter money,
    required String today,
    required List<TransactionEntry> rows,
    required bool hasMore,
    required bool isReloading,
    required int pageSize,
    required bool isFiltering,
  }) {
    final visible = _visible(rows);
    if (visible.isEmpty) {
      return _buildEmpty(theme, colors, isFiltering: isFiltering);
    }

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
        return StaggeredItem(
          key: ValueKey('day_stagger_${groups[index].date}'),
          index: index,
          offset: 16,
          child: _buildGroup(colors, money, today, groups[index]),
        );
      },
    );
  }

  Widget _buildGroup(
    AppColors colors,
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
                    color: colors.textSecondary,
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
                      ? colors.success
                      : colors.textSecondary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        Container(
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
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                Dismissible(
                  key: ValueKey('txn_${rows[i].id}'),
                  direction: DismissDirection.horizontal,
                  background: Container(
                    color: colors.brandStrong,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.edit_outlined, color: colors.onBrand),
                        const SizedBox(width: 8),
                        Text(
                          'Edit',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.onBrand,
                          ),
                        ),
                      ],
                    ),
                  ),
                  secondaryBackground: Container(
                    color: colors.danger,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      color: colors.onBrand,
                    ),
                  ),
                  confirmDismiss: (direction) async {
                    if (direction == DismissDirection.startToEnd) {
                      ref.read(hapticsProvider).selection();
                      if (mounted) {
                        unawaited(
                          context.push(AppRoutes.editTransaction(rows[i].id)),
                        );
                      }
                      return false;
                    }
                    return true;
                  },
                  onDismissed: (_) => _delete(rows[i]),
                  child: Material(
                    color: colors.surface,
                    child: TransactionTile(
                      transaction: rows[i],
                      onTap: () =>
                          context.push(AppRoutes.editTransaction(rows[i].id)),
                    ),
                  ),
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

/// Segmented List / Calendar toggle in the Transactions AppBar.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.selected, required this.onSelected});

  final _TransactionsView selected;
  final ValueChanged<_TransactionsView> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineMuted),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _segment(
            colors: colors,
            key: const Key('transactions_view_list'),
            icon: Icons.view_list_rounded,
            tooltip: 'List view',
            isSelected: selected == _TransactionsView.list,
            onTap: () => onSelected(_TransactionsView.list),
          ),
          _segment(
            colors: colors,
            key: const Key('transactions_view_calendar'),
            icon: Icons.calendar_month_rounded,
            tooltip: 'Calendar view',
            isSelected: selected == _TransactionsView.calendar,
            onTap: () => onSelected(_TransactionsView.calendar),
          ),
        ],
      ),
    );
  }

  Widget _segment({
    required AppColors colors,
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isSelected ? colors.brandContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: SizedBox(
            width: 34,
            height: 30,
            child: Icon(
              icon,
              size: 18,
              color: isSelected ? colors.brand : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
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
    final colors = context.colors;
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Container(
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
