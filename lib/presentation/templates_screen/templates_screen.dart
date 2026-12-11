import 'package:clock/clock.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/templates/application/template_providers.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _TemplateAction { edit, delete }

/// Manage favourite transaction templates with one-tap apply and drag reorder.
class TemplatesScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const TemplatesScreen({super.key});

  @override
  ConsumerState<TemplatesScreen> createState() => _TemplatesScreenState();
}

class _TemplatesScreenState extends ConsumerState<TemplatesScreen> {
  void _openSheet([TransactionTemplate? template]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TemplateSheet(template: template),
    );
  }

  void _report(Result<void> result, {String? success}) {
    if (!mounted) return;
    final message = result.failureOrNull?.message ?? success;
    if (message != null) showSnack(ScaffoldMessenger.of(context), message);
  }

  Future<void> _useTemplate(
    TransactionTemplate template,
    List<Account> accounts,
  ) async {
    if (accounts.isEmpty) {
      showSnack(ScaffoldMessenger.of(context), 'Add an account first.');
      return;
    }
    final defaultAccount = accounts.firstWhere(
      (a) => a.isDefault,
      orElse: () => accounts.first,
    );

    int? overrideAmount;
    if (template.amountMinor == null) {
      overrideAmount = await _promptAmount(template);
      if (overrideAmount == null || !mounted) return;
    }

    final draft = template.toDraft(
      occurredAt: clock.now(),
      fallbackAccountId: defaultAccount.id,
      amountMinor: overrideAmount,
    );
    if (draft == null) {
      if (!mounted) return;
      final hint = template.type == TransactionType.transfer
          ? 'Edit this favourite to pick two different accounts.'
          : 'Edit this favourite to choose a category first.';
      showSnack(ScaffoldMessenger.of(context), hint);
      return;
    }

    final result = await ref.read(transactionRepositoryProvider).create(draft);
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      ref.read(hapticsProvider).warning();
      showSnack(ScaffoldMessenger.of(context), failure.message);
      return;
    }

    await ref.read(templateRepositoryProvider).markUsed(template.id);
    if (!mounted) return;
    ref.read(hapticsProvider).success();
    showSnack(ScaffoldMessenger.of(context), 'Added ${template.name}');
  }

  Future<int?> _promptAmount(TransactionTemplate template) {
    return showDialog<int>(
      context: context,
      builder: (_) => _AskAmountDialog(title: template.name),
    );
  }

  Future<void> _onReorder(
    List<TransactionTemplate> templates,
    int oldIndex,
    int newIndex,
  ) async {
    if (newIndex == oldIndex) return;
    final reordered = [...templates];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    ref.read(hapticsProvider).selection();
    final res = await ref.read(templateRepositoryProvider).reorder([
      for (final item in reordered) item.id,
    ]);
    _report(res);
  }

  Future<void> _onAction(
    TransactionTemplate template,
    _TemplateAction action,
  ) async {
    switch (action) {
      case _TemplateAction.edit:
        _openSheet(template);
      case _TemplateAction.delete:
        final confirmed = await _confirmDelete(template);
        if (confirmed != true || !mounted) return;
        final res = await ref
            .read(templateRepositoryProvider)
            .delete(template.id);
        if (!mounted) return;
        if (res.isOk) ref.read(hapticsProvider).warning();
        _report(res, success: 'Favourite deleted');
    }
  }

  Future<bool?> _confirmDelete(TransactionTemplate template) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete favourite?',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            '"${template.name}" will be removed. Past transactions created '
            'from it are kept.',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: AppFonts.ibmPlexSans(color: colors.brand),
              ),
            ),
            TextButton(
              key: const Key('confirm_delete_template'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'Delete',
                style: AppFonts.ibmPlexSans(
                  color: colors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  String _subtitle(
    TransactionTemplate template,
    Map<String, Account> accountsById,
  ) {
    final parts = <String>[];
    if (template.type == TransactionType.transfer) {
      final from = accountsById[template.accountId]?.name;
      final to = accountsById[template.transferAccountId]?.name;
      if (from != null && to != null) {
        parts.add('$from → $to');
      } else {
        parts.add('Transfer');
      }
    } else {
      if (template.categoryName != null) parts.add(template.categoryName!);
      final account = accountsById[template.accountId]?.name;
      if (account != null) parts.add(account);
    }
    final merchant = template.merchant?.trim();
    if (merchant != null && merchant.isNotEmpty && merchant != template.name) {
      parts.add(merchant);
    }
    return parts.isEmpty ? template.type.label : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final templatesAsync = ref.watch(templatesProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final money = ref.watch(moneyFormatterProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Favourites')),
      floatingActionButton: FloatingActionButton(
        key: const Key('templates_add_fab'),
        onPressed: _openSheet,
        backgroundColor: colors.brandStrong,
        foregroundColor: colors.onBrand,
        tooltip: 'New favourite',
        child: const Icon(Icons.add_rounded),
      ),
      body: templatesAsync.when(
        loading: _buildLoading,
        error: (_, _) => Center(
          child: Text(
            'Favourites could not be loaded.',
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ),
        data: (templates) => _buildBody(colors, money, templates, accounts),
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 82,
          borderRadius: 18,
        ),
        SizedBox(height: 10),
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 82,
          borderRadius: 18,
        ),
      ],
    );
  }

  Widget _buildBody(
    AppColors colors,
    MoneyFormatter money,
    List<TransactionTemplate> templates,
    List<Account> accounts,
  ) {
    if (templates.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.star_outline_rounded,
        title: 'No favourites yet',
        description:
            'Save frequent coffee runs, bills, or transfers for one-tap entry.',
        ctaLabel: 'New favourite',
        onCta: _openSheet,
      );
    }

    final accountsById = {for (final a in accounts) a.id: a};

    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      buildDefaultDragHandles: false,
      itemCount: templates.length,
      onReorderItem: (oldIndex, newIndex) =>
          _onReorder(templates, oldIndex, newIndex),
      proxyDecorator: (child, index, animation) => Material(
        color: Colors.transparent,
        elevation: 6,
        borderRadius: BorderRadius.circular(18),
        child: child,
      ),
      itemBuilder: (context, index) {
        final template = templates[index];
        return Padding(
          key: ValueKey(template.id),
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildCard(
            colors,
            money,
            template,
            index,
            accounts,
            accountsById,
          ),
        );
      },
    );
  }

  Widget _buildCard(
    AppColors colors,
    MoneyFormatter money,
    TransactionTemplate template,
    int index,
    List<Account> accounts,
    Map<String, Account> accountsById,
  ) {
    final isTransfer = template.type == TransactionType.transfer;
    final accent = isTransfer ? colors.info : template.color;
    final iconData = isTransfer
        ? Icons.swap_horiz_rounded
        : CategoryIcons.of(template.iconKey);
    final amountColor = switch (template.type) {
      TransactionType.income => colors.success,
      TransactionType.transfer => colors.info,
      TransactionType.expense => colors.textPrimary,
    };
    final useLabel = template.useCount == 1
        ? '1 use'
        : '${template.useCount} uses';

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('template_card_${template.id}'),
        onTap: () => _openSheet(template),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 12, 4, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineMuted),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: Icon(
                    Icons.drag_handle_rounded,
                    size: 20,
                    color: colors.textTertiary,
                  ),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(iconData, size: 20, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.name,
                      key: Key('template_name_${template.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _subtitle(template, accountsById),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        if (template.amountMinor != null)
                          Text(
                            money.format(template.amountMinor!),
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: amountColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.brandContainer.withValues(
                                alpha: 0.45,
                              ),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Ask amount',
                              style: AppFonts.ibmPlexSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: colors.brand,
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          '·',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 12,
                            color: colors.textTertiary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            useLabel,
                            key: Key('template_uses_${template.id}'),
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
              const SizedBox(width: 6),
              FilledButton(
                key: Key('template_use_${template.id}'),
                onPressed: () => _useTemplate(template, accounts),
                style: FilledButton.styleFrom(
                  backgroundColor: colors.brandStrong,
                  foregroundColor: colors.onBrand,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  minimumSize: const Size(52, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  'Use',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PopupMenuButton<_TemplateAction>(
                key: Key('template_menu_${template.id}'),
                tooltip: 'Favourite options',
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: colors.textSecondary,
                ),
                onSelected: (action) => _onAction(template, action),
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: _TemplateAction.edit,
                    child: Text('Edit'),
                  ),
                  PopupMenuItem(
                    value: _TemplateAction.delete,
                    child: Text('Delete'),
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

class _AskAmountDialog extends ConsumerStatefulWidget {
  const _AskAmountDialog({required this.title});

  final String title;

  @override
  ConsumerState<_AskAmountDialog> createState() => _AskAmountDialogState();
}

class _AskAmountDialogState extends ConsumerState<_AskAmountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  int? _parse(String text) {
    final minor = MoneyParser.tryParse(
      text,
      decimalDigits: ref.read(moneyFormatterProvider).currency.decimalDigits,
    );
    return minor != null && minor > 0 ? minor : null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final amount = _parse(_amountCtrl.text);
    if (amount == null) return;
    Navigator.of(context).pop(amount);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        widget.title,
        style: AppFonts.ibmPlexSans(
          fontWeight: FontWeight.w700,
          color: colors.textPrimary,
        ),
      ),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('template_prompt_amount_field'),
          controller: _amountCtrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onFieldSubmitted: (_) => _submit(),
          validator: (value) => _parse(value ?? '') == null
              ? 'Enter an amount greater than zero'
              : null,
          decoration: InputDecoration(
            labelText: 'Amount',
            hintText: money.formatPlain(0),
            prefixText: money.currency.symbol,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: AppFonts.ibmPlexSans(color: colors.textSecondary),
          ),
        ),
        FilledButton(
          key: const Key('template_prompt_confirm'),
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: colors.brandStrong,
            foregroundColor: colors.onBrand,
          ),
          child: Text(
            'Add',
            style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _TemplateSheet extends ConsumerStatefulWidget {
  const _TemplateSheet({this.template});

  final TransactionTemplate? template;

  @override
  ConsumerState<_TemplateSheet> createState() => _TemplateSheetState();
}

class _TemplateSheetState extends ConsumerState<_TemplateSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _merchantCtrl;
  late final TextEditingController _noteCtrl;

  late TransactionType _type;
  String? _accountId;
  String? _transferAccountId;
  String? _categoryId;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final t = widget.template;
    final money = ref.read(moneyFormatterProvider);
    _type = t?.type ?? TransactionType.expense;
    _accountId = t?.accountId;
    _transferAccountId = t?.transferAccountId;
    _categoryId = t?.categoryId;

    _nameCtrl = TextEditingController(text: t?.name ?? '');
    _amountCtrl = TextEditingController(
      text: t?.amountMinor == null ? '' : money.formatPlain(t!.amountMinor!),
    );
    _merchantCtrl = TextEditingController(text: t?.merchant ?? '');
    _noteCtrl = TextEditingController(text: t?.note ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  /// Parses an optional amount: empty text returns `null` (ask on use).
  (bool valid, int? minor) _parseOptionalAmount(String text) {
    if (text.trim().isEmpty) return (true, null);
    final minor = MoneyParser.tryParse(
      text,
      decimalDigits: ref.read(moneyFormatterProvider).currency.decimalDigits,
    );
    if (minor == null || minor <= 0) return (false, null);
    return (true, minor);
  }

  String? _resolveAccountId(List<Account> accounts) {
    if (accounts.isEmpty) return null;
    if (_accountId != null && accounts.any((a) => a.id == _accountId)) {
      return _accountId;
    }
    return accounts
        .firstWhere((a) => a.isDefault, orElse: () => accounts.first)
        .id;
  }

  String? _resolveTransferAccountId(
    List<Account> accounts,
    String? sourceAccountId,
  ) {
    if (_type != TransactionType.transfer || accounts.length < 2) return null;
    if (_transferAccountId != null &&
        _transferAccountId != sourceAccountId &&
        accounts.any((a) => a.id == _transferAccountId)) {
      return _transferAccountId;
    }
    for (final a in accounts) {
      if (a.id != sourceAccountId) return a.id;
    }
    return null;
  }

  String? _resolveCategoryId(List<Category> categories) {
    if (_type == TransactionType.transfer || categories.isEmpty) return null;
    if (_categoryId != null && categories.any((c) => c.id == _categoryId)) {
      return _categoryId;
    }
    return categories.first.id;
  }

  Future<void> _save(List<Account> accounts, List<Category> categories) async {
    if (!_formKey.currentState!.validate()) return;
    final (validAmount, amountMinor) = _parseOptionalAmount(_amountCtrl.text);
    if (!validAmount) return;

    final accountId = _resolveAccountId(accounts);
    final transferAccountId = _resolveTransferAccountId(accounts, accountId);
    final categoryId = _resolveCategoryId(categories);

    final draft = TemplateDraft(
      name: _nameCtrl.text,
      type: _type,
      amountMinor: amountMinor,
      accountId: accountId,
      transferAccountId: _type == TransactionType.transfer
          ? transferAccountId
          : null,
      categoryId: _type == TransactionType.transfer ? null : categoryId,
      merchant: _merchantCtrl.text.trim().isEmpty
          ? null
          : _merchantCtrl.text.trim(),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
    );

    final validation = draft.validate();
    if (validation != null) {
      setState(() => _error = validation.message);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final repo = ref.read(templateRepositoryProvider);
    final existing = widget.template;
    final result = existing == null
        ? await repo.create(draft)
        : await repo.update(existing.id, draft);

    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      ref.read(hapticsProvider).warning();
      setState(() {
        _busy = false;
        _error = failure.message;
      });
      return;
    }

    ref.read(hapticsProvider).success();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnack(
      messenger,
      existing == null ? 'Favourite added' : 'Favourite saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final kind = _type == TransactionType.income
        ? CategoryKind.income
        : CategoryKind.expense;
    final categories = _type == TransactionType.transfer
        ? const <Category>[]
        : (ref.watch(categoriesProvider(kind)).value ?? const <Category>[]);

    final selectedAccountId = _resolveAccountId(accounts);
    final selectedTransferId = _resolveTransferAccountId(
      accounts,
      selectedAccountId,
    );
    final selectedCategoryId = _resolveCategoryId(categories);
    final isNew = widget.template == null;

    return Form(
      key: _formKey,
      child: SheetFrame(
        title: isNew ? 'New Favourite' : 'Edit Favourite',
        children: [
          TextFormField(
            key: const Key('template_name_field'),
            controller: _nameCtrl,
            autofocus: isNew,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty || trimmed.length > 30) {
                return 'Enter a name of 1 to 30 characters';
              }
              return null;
            },
            decoration: const InputDecoration(
              labelText: 'Name',
              hintText: 'e.g. Morning Coffee, Bus Ticket',
              counterText: '',
              prefixIcon: Icon(Icons.star_outline_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<TransactionType>(
              key: const Key('template_type_segment'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: TransactionType.expense,
                  label: Text('Expense'),
                ),
                ButtonSegment(
                  value: TransactionType.income,
                  label: Text('Income'),
                ),
                ButtonSegment(
                  value: TransactionType.transfer,
                  label: Text('Transfer'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) {
                ref.read(hapticsProvider).selection();
                setState(() {
                  _type = selection.first;
                  _categoryId = null;
                  _error = null;
                });
              },
              style: SegmentedButton.styleFrom(
                backgroundColor: colors.surfaceMuted,
                selectedBackgroundColor: colors.brandContainer,
                selectedForegroundColor: colors.brand,
                foregroundColor: colors.textSecondary,
                side: BorderSide(color: colors.outline),
                textStyle: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('template_amount_field'),
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) {
              final (valid, _) = _parseOptionalAmount(value ?? '');
              return valid ? null : 'Enter an amount greater than zero';
            },
            decoration: InputDecoration(
              labelText: 'Amount (optional)',
              hintText: 'Leave blank to ask each time',
              prefixText: money.currency.symbol,
            ),
          ),
          const SizedBox(height: 16),
          SheetLabel(
            _type == TransactionType.transfer ? 'From Account' : 'Account',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final account in accounts)
                ChoiceChip(
                  key: Key('template_account_${account.id}'),
                  label: Text(account.name),
                  selected: selectedAccountId == account.id,
                  showCheckmark: false,
                  selectedColor: colors.brandContainer,
                  backgroundColor: colors.surfaceMuted,
                  side: BorderSide.none,
                  labelStyle: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selectedAccountId == account.id
                        ? colors.brand
                        : colors.textSecondary,
                  ),
                  onSelected: (_) {
                    ref.read(hapticsProvider).selection();
                    setState(() => _accountId = account.id);
                  },
                ),
            ],
          ),
          if (_type == TransactionType.transfer) ...[
            const SizedBox(height: 14),
            const SheetLabel('To Account'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final account in accounts)
                  if (account.id != selectedAccountId)
                    ChoiceChip(
                      key: Key('template_to_account_${account.id}'),
                      label: Text(account.name),
                      selected: selectedTransferId == account.id,
                      showCheckmark: false,
                      selectedColor: colors.brandContainer,
                      backgroundColor: colors.surfaceMuted,
                      side: BorderSide.none,
                      labelStyle: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selectedTransferId == account.id
                            ? colors.brand
                            : colors.textSecondary,
                      ),
                      onSelected: (_) {
                        ref.read(hapticsProvider).selection();
                        setState(() => _transferAccountId = account.id);
                      },
                    ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 14),
            const SheetLabel('Category'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in categories)
                  ChoiceChip(
                    key: Key('template_category_${cat.id}'),
                    avatar: Icon(
                      CategoryIcons.of(cat.iconKey),
                      size: 16,
                      color: selectedCategoryId == cat.id
                          ? cat.color
                          : colors.textSecondary,
                    ),
                    label: Text(cat.label),
                    selected: selectedCategoryId == cat.id,
                    showCheckmark: false,
                    selectedColor: cat.color.withValues(alpha: 0.16),
                    backgroundColor: colors.surfaceMuted,
                    side: BorderSide(
                      color: selectedCategoryId == cat.id
                          ? cat.color
                          : Colors.transparent,
                    ),
                    labelStyle: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selectedCategoryId == cat.id
                          ? cat.color
                          : colors.textSecondary,
                    ),
                    onSelected: (_) {
                      ref.read(hapticsProvider).selection();
                      setState(() => _categoryId = cat.id);
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('template_merchant_field'),
            controller: _merchantCtrl,
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Merchant (optional)',
              counterText: '',
              prefixIcon: Icon(Icons.storefront_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('template_note_field'),
            controller: _noteCtrl,
            maxLength: 500,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              counterText: '',
              prefixIcon: Icon(Icons.notes_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 22),
          SheetError(_error),
          SheetPrimaryButton(
            key: const Key('template_save_button'),
            label: isNew ? 'Add Favourite' : 'Save Changes',
            busy: _busy,
            onPressed: () => _save(accounts, categories),
          ),
        ],
      ),
    );
  }
}
