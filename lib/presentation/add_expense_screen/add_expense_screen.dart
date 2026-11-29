import 'package:clock/clock.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/amount_input_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/category_grid_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/expense_form_fields_widget.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/app_bar_widget.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Form that creates a transaction (Add tab) or edits an existing one.
class AddExpenseScreen extends ConsumerStatefulWidget {
  /// Creates the form.
  const AddExpenseScreen({super.key, this.transactionId});

  /// Id of the transaction to edit; `null` creates a new one.
  final String? transactionId;

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen>
    with SingleTickerProviderStateMixin {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _merchantController = TextEditingController();

  TransactionType _type = TransactionType.expense;

  /// Selected category; ignored while its kind does not match [_type].
  Category? _category;

  /// Chosen (source) account; `null` means "the default account".
  String? _accountId;

  /// Destination account of a transfer.
  String? _toAccountId;

  /// Day picked by the user; `null` means today.
  DateTime? _pickedDate;

  /// The transaction being edited, once it has loaded.
  TransactionEntry? _original;

  bool _isSubmitting = false;

  late AnimationController _enterAnim;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  bool get _isEdit => widget.transactionId != null;

  bool get _isTransfer => _type == TransactionType.transfer;

  bool get _isTablet => MediaQuery.of(context).size.width >= 600;

  @override
  void initState() {
    super.initState();
    _enterAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _fadeAnim = CurvedAnimation(parent: _enterAnim, curve: Curves.easeOutCubic);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _enterAnim, curve: Curves.easeOutCubic));
    _enterAnim.forward();

    final id = widget.transactionId;
    if (id != null) {
      ref.listenManual(transactionByIdProvider(id), (_, next) {
        final entry = next.value;
        if (entry != null && _original == null) _prefill(entry);
      }, fireImmediately: true);
    } else {
      // A preset requested before this tab was first built.
      final preset = ref.read(addExpensePresetProvider);
      if (preset != null) {
        _type = preset;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(addExpensePresetProvider.notifier).clear();
        });
      }
    }
  }

  @override
  void dispose() {
    _enterAnim.dispose();
    _amountController.dispose();
    _noteController.dispose();
    _merchantController.dispose();
    super.dispose();
  }

  // ── State helpers ─────────────────────────────────────────────────────

  static CategoryKind _kindOf(TransactionType type) =>
      type == TransactionType.income
      ? CategoryKind.income
      : CategoryKind.expense;

  /// The selected category if it fits the current type.
  Category? get _activeCategory {
    final category = _category;
    if (_isTransfer || category == null) return null;
    return category.kind == _kindOf(_type) ? category : null;
  }

  /// The day in effect; [today] is the value of `todayProvider`.
  DateTime _selectedDate(String today) => _pickedDate ?? LocalDate.parse(today);

  /// The (source) account in effect: the user's choice or the default one.
  String? _effectiveAccountId(List<Account> accounts) {
    if (_accountId != null) return _accountId;
    if (accounts.isEmpty) return null;
    return accounts
        .firstWhere((a) => a.isDefault, orElse: () => accounts.first)
        .id;
  }

  String? _accountName(String? id, List<Account> accounts) {
    if (id == null) return null;
    for (final account in accounts) {
      if (account.id == id) return account.name;
    }
    // An archived account of the transaction being edited.
    final original = _original;
    if (original != null) {
      if (original.accountId == id) return original.accountName;
      if (original.transferAccountId == id) return original.transferAccountName;
    }
    return null;
  }

  void _prefill(TransactionEntry entry) {
    final money = ref.read(moneyFormatterProvider);
    final categoryId = entry.categoryId;
    setState(() {
      _original = entry;
      _type = entry.type;
      _amountController.text = money.formatPlain(entry.amountMinor);
      _merchantController.text = entry.merchant ?? '';
      _noteController.text = entry.note ?? '';
      _accountId = entry.accountId;
      _toAccountId = entry.transferAccountId;
      _pickedDate = LocalDate.parse(entry.localDate);
      _category = categoryId == null
          ? null
          : Category(
              id: categoryId,
              kind: _kindOf(entry.type),
              name: entry.categoryName ?? '',
              iconKey: entry.iconKey ?? '',
              colorArgb: entry.color.toARGB32(),
              isSystem: false,
              isArchived: false,
            );
    });
  }

  void _setType(TransactionType type) {
    if (type == _type) return;
    setState(() {
      _type = type;
      // A category of the other kind cannot be used for this type.
      if (!_isTransfer && _category?.kind != _kindOf(type)) _category = null;
    });
  }

  void _resetForm({bool keepType = false}) {
    _formKey.currentState?.reset();
    _amountController.clear();
    _noteController.clear();
    _merchantController.clear();
    setState(() {
      if (!keepType) _type = TransactionType.expense;
      _category = null;
      _accountId = null;
      _toAccountId = null;
      _pickedDate = null;
    });
  }

  /// Leaves the edit page.
  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.homeScreen);
    }
  }

  /// The picked day with a time of day: the original time when the day of
  /// an edited transaction is unchanged, the current time for today, and
  /// noon for any other day.
  DateTime _occurredAt(DateTime day) {
    final original = _original?.occurredAt;
    if (original != null && LocalDate.of(original) == LocalDate.of(day)) {
      return original;
    }
    final now = clock.now();
    if (LocalDate.of(now) == LocalDate.of(day)) {
      return DateTime(
        day.year,
        day.month,
        day.day,
        now.hour,
        now.minute,
        now.second,
      );
    }
    return DateTime(day.year, day.month, day.day, 12);
  }

  SnackBar _snackBar(String message, {bool isError = false}) {
    return SnackBar(
      content: Text(message, style: AppFonts.ibmPlexSans(fontSize: 13)),
      backgroundColor: isError ? AppTheme.error : null,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(_snackBar(message, isError: true));
  }

  // ── Actions ───────────────────────────────────────────────────────────

  Future<void> _selectDate() async {
    final today = LocalDate.parse(ref.read(todayProvider));
    final current = _pickedDate ?? today;
    final earliest = DateTime(2020);
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(today) ? today : current,
      firstDate: current.isBefore(earliest) ? current : earliest,
      lastDate: today,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: AppTheme.primary),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _pickedDate = picked);
    }
  }

  Future<void> _pickAccount({required bool destination}) async {
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final fromId = _effectiveAccountId(accounts);
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppTheme.surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AccountPickerSheet(
        title: destination
            ? 'To account'
            : (_isTransfer ? 'From account' : 'Account'),
        // The two sides of a transfer must differ.
        accounts: destination
            ? accounts.where((a) => a.id != fromId).toList()
            : accounts,
        selectedId: destination ? _toAccountId : fromId,
        money: ref.read(moneyFormatterProvider),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (destination) {
        _toAccountId = picked;
      } else {
        _accountId = picked;
        if (_toAccountId == picked) _toAccountId = null;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final money = ref.read(moneyFormatterProvider);
    final amountMinor = MoneyParser.tryParse(
      _amountController.text,
      decimalDigits: money.currency.decimalDigits,
    );
    if (amountMinor == null || amountMinor <= 0) return;

    final type = _type;
    final category = _activeCategory;
    if (!_isTransfer && category == null) {
      _showError('Please select a category');
      return;
    }
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final accountId = _effectiveAccountId(accounts);
    if (accountId == null) {
      _showError('Please select an account');
      return;
    }
    final toAccountId = _isTransfer ? _toAccountId : null;
    if (_isTransfer) {
      if (toAccountId == null) {
        _showError('Please select the account to transfer to');
        return;
      }
      if (toAccountId == accountId) {
        _showError('Choose two different accounts for a transfer.');
        return;
      }
    }

    final draft = TransactionDraft(
      type: type,
      amountMinor: amountMinor,
      accountId: accountId,
      transferAccountId: toAccountId,
      categoryId: category?.id,
      merchant: _isTransfer ? null : _merchantController.text.trim(),
      note: _noteController.text.trim(),
      occurredAt: _occurredAt(_selectedDate(ref.read(todayProvider))),
    );
    final summary = _isTransfer
        ? '${money.format(amountMinor)} from '
              '${_accountName(accountId, accounts) ?? 'account'} to '
              '${_accountName(toAccountId, accounts) ?? 'account'} '
              'has been logged.'
        : '${money.format(amountMinor)} in ${category?.label ?? ''} '
              'has been logged.';

    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(transactionRepositoryProvider);
    final id = widget.transactionId;
    setState(() => _isSubmitting = true);
    final Failure? failure = id == null
        ? (await repository.create(draft)).failureOrNull
        : (await repository.update(id, draft)).failureOrNull;
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (failure != null) {
      _showError(failure.message);
      return;
    }
    if (id == null) {
      _showSuccessDialog(type, summary);
    } else {
      ref.invalidate(transactionByIdProvider(id));
      _close();
      messenger.showSnackBar(_snackBar('Transaction updated'));
    }
  }

  Future<void> _confirmDelete() async {
    final id = widget.transactionId;
    if (id == null) return;
    // Captured now: both are used after this page has been popped.
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(transactionRepositoryProvider);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete transaction?',
          style: AppFonts.ibmPlexSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppTheme.primary,
          ),
        ),
        content: Text(
          'It will be removed from your balance, budgets and reports.',
          style: AppFonts.ibmPlexSans(
            fontSize: 13,
            color: const Color(0xFF777777),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: AppFonts.ibmPlexSans(
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
            child: Text(
              'Delete',
              style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final failure = (await repository.delete(id)).failureOrNull;
    if (!mounted) return;
    if (failure != null) {
      _showError(failure.message);
      return;
    }
    _close();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Transaction deleted',
          style: AppFonts.ibmPlexSans(fontSize: 13),
        ),
        behavior: SnackBarBehavior.floating,
        persist: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            final undoFailure = (await repository.restore(id)).failureOrNull;
            if (undoFailure != null) {
              messenger.showSnackBar(
                _snackBar(undoFailure.message, isError: true),
              );
            }
          },
        ),
      ),
    );
  }

  void _showSuccessDialog(TransactionType type, String summary) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppTheme.success.withAlpha(31),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppTheme.success,
                size: 32,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${type.label} Added!',
              style: AppFonts.ibmPlexSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              summary,
              textAlign: TextAlign.center,
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                color: const Color(0xFF777777),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              if (mounted) _resetForm(keepType: true);
            },
            child: Text(
              'Add Another',
              style: AppFonts.ibmPlexSans(
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              if (!mounted) return;
              _resetForm();
              context.go(AppRoutes.homeScreen);
            },
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primary),
            child: Text(
              'Done',
              style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = widget.transactionId;

    if (id == null) {
      ref.listen<TransactionType?>(addExpensePresetProvider, (_, next) {
        if (next == null) return;
        _setType(next);
        ref.read(addExpensePresetProvider.notifier).clear();
      });
    }

    Widget? pending;
    if (id != null) {
      final entry = ref.watch(transactionByIdProvider(id));
      if (_original == null) {
        pending = entry.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Text(
              'Could not load this transaction',
              style: theme.textTheme.bodyMedium,
            ),
          ),
          data: (value) => value == null
              ? const EmptyStateWidget(
                  icon: Icons.receipt_long_outlined,
                  title: 'Transaction not found',
                  description: 'It may have been deleted.',
                )
              : const Center(child: CircularProgressIndicator()),
        );
      }
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBarWidget(
        title: _isEdit ? 'Edit Transaction' : 'Add ${_type.label}',
        leading: _isEdit
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Back',
                onPressed: _close,
                color: theme.colorScheme.onSurface,
              )
            : null,
        actions: [
          if (!_isEdit)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Clear',
              onPressed: _resetForm,
              color: theme.colorScheme.onSurface,
            )
          else if (pending == null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Delete',
              onPressed: _isSubmitting ? null : _confirmDelete,
              color: theme.colorScheme.onSurface,
            ),
        ],
      ),
      body: SafeArea(
        child:
            pending ??
            FadeTransition(
              opacity: _fadeAnim,
              child: SlideTransition(
                position: _slideAnim,
                child: _isTablet
                    ? Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 480),
                          child: _buildForm(
                            theme,
                            const EdgeInsets.fromLTRB(0, 8, 0, 32),
                          ),
                        ),
                      )
                    : _buildForm(
                        theme,
                        const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      ),
              ),
            ),
      ),
    );
  }

  /// The form, shared by the phone and tablet layouts.
  Widget _buildForm(ThemeData theme, EdgeInsets padding) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final accountId = _effectiveAccountId(accounts);

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _TypeSelector(selected: _type, onSelected: _setType),
            const SizedBox(height: 16),
            AmountInputWidget(controller: _amountController),
            const SizedBox(height: 24),
            if (!_isTransfer) ...[
              _buildSectionLabel(theme, 'Category'),
              const SizedBox(height: 10),
              _buildCategories(theme),
              const SizedBox(height: 24),
            ],
            _buildSectionLabel(theme, 'Details'),
            const SizedBox(height: 10),
            ExpenseFormFieldsWidget(
              type: _type,
              merchantController: _merchantController,
              noteController: _noteController,
              selectedDate: _selectedDate(ref.watch(todayProvider)),
              onDateTap: _selectDate,
              accountName: _accountName(accountId, accounts),
              onAccountTap: () => _pickAccount(destination: false),
              toAccountName: _accountName(_toAccountId, accounts),
              onToAccountTap: () => _pickAccount(destination: true),
            ),
            const SizedBox(height: 32),
            _buildSubmitButton(theme),
          ],
        ),
      ),
    );
  }

  Widget _buildCategories(ThemeData theme) {
    final kind = _kindOf(_type);
    return ref
        .watch(categoriesProvider(kind))
        .when(
          loading: () => const SizedBox(
            height: 96,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => Text(
            'Could not load categories',
            style: theme.textTheme.bodyMedium,
          ),
          data: (categories) {
            final selected = _activeCategory;
            // Keep an archived category of an edited transaction selectable.
            final items = [
              ...categories,
              if (selected != null &&
                  !categories.any((c) => c.id == selected.id))
                selected,
            ];
            if (items.isEmpty) {
              return Text(
                'No categories available',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              );
            }
            return CategoryGridWidget(
              categories: items,
              selectedCategoryId: selected?.id,
              onCategorySelected: (category) =>
                  setState(() => _category = category),
            );
          },
        );
  }

  Widget _buildSectionLabel(ThemeData theme, String label) {
    return Text(
      label,
      style: AppFonts.ibmPlexSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: theme.colorScheme.onSurfaceVariant,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildSubmitButton(ThemeData theme) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        onPressed: _isSubmitting ? null : _submit,
        style: FilledButton.styleFrom(
          backgroundColor: AppTheme.primary,
          disabledBackgroundColor: AppTheme.primary.withAlpha(153),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _isSubmitting
              ? const SizedBox(
                  key: ValueKey('loading'),
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Text(
                  key: const ValueKey('label'),
                  _isEdit ? 'Save Changes' : 'Add ${_type.label}',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Expense / Income / Transfer switch in the style of the login tabs.
class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.selected, required this.onSelected});

  final TransactionType selected;
  final ValueChanged<TransactionType> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceVariantLight,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final type in TransactionType.values)
            Expanded(
              child: GestureDetector(
                key: Key('type_${type.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(type),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: type == selected ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: type == selected
                        ? [
                            BoxShadow(
                              color: Colors.black.withAlpha(15),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    type.label,
                    textAlign: TextAlign.center,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: type == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: type == selected
                          ? AppTheme.primary
                          : const Color(0xFF888888),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet listing [accounts]; pops with the id of the tapped one.
class _AccountPickerSheet extends StatelessWidget {
  const _AccountPickerSheet({
    required this.title,
    required this.accounts,
    required this.selectedId,
    required this.money,
  });

  final String title;
  final List<Account> accounts;
  final String? selectedId;
  final MoneyFormatter money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (accounts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No other account available',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final account in accounts)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryContainer.withAlpha(153),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 20,
                            color: AppTheme.primary,
                          ),
                        ),
                        title: Text(
                          account.name,
                          style: AppFonts.ibmPlexSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        subtitle: Text(
                          '${account.type.label} · '
                          '${money.format(account.balanceMinor)}',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: account.id == selectedId
                            ? const Icon(
                                Icons.check_rounded,
                                color: AppTheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(context).pop(account.id),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
