import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _AccountAction { setDefault, archive, restore, delete }

/// Manage accounts: add, rename, choose the default, archive and delete.
class AccountsScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const AccountsScreen({super.key});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  static IconData _iconFor(AccountType type) => switch (type) {
    AccountType.cash => Icons.account_balance_wallet_outlined,
    AccountType.savings => Icons.savings_outlined,
    AccountType.investment => Icons.trending_up_rounded,
  };

  void _openSheet([Account? account]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AccountSheet(account: account),
    );
  }

  /// Shows the failure of [result], or [success] when it worked.
  void _report(Result<void> result, {String? success}) {
    if (!mounted) return;
    final message = result.failureOrNull?.message ?? success;
    if (message != null) showSnack(ScaffoldMessenger.of(context), message);
  }

  Future<void> _onAction(Account account, _AccountAction action) async {
    final repo = ref.read(accountRepositoryProvider);
    switch (action) {
      case _AccountAction.setDefault:
        ref.read(hapticsProvider).selection();
        _report(await repo.setDefault(account.id));
      case _AccountAction.archive:
        _report(await repo.setArchived(account.id, archived: true));
      case _AccountAction.restore:
        _report(await repo.setArchived(account.id, archived: false));
      case _AccountAction.delete:
        final confirmed = await _confirmDelete(account);
        if (confirmed != true) return;
        ref.read(hapticsProvider).warning();
        _report(await repo.delete(account.id), success: 'Account deleted');
    }
  }

  Future<bool?> _confirmDelete(Account account) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete account?',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            '"${account.name}" will be removed. An account that has '
            'transactions cannot be deleted, only archived.',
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
              key: const Key('confirm_delete_account'),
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

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accounts = ref.watch(allAccountsProvider);
    final money = ref.watch(moneyFormatterProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add account',
            onPressed: _openSheet,
          ),
        ],
      ),
      body: accounts.when(
        loading: () =>
            Center(child: CircularProgressIndicator(color: colors.brand)),
        error: (_, _) => Center(
          child: Text(
            'Accounts could not be loaded.',
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ),
        data: (all) => _buildList(context, colors, money, all),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    AppColors colors,
    MoneyFormatter money,
    List<Account> all,
  ) {
    final active = all.where((a) => !a.isArchived).toList();
    final archived = all.where((a) => a.isArchived).toList();
    final total = all.fold<int>(0, (sum, a) => sum + a.balanceMinor);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: [
        StaggeredItem(
          index: 0,
          child: _buildTotalCard(colors, money, total, all.length),
        ),
        const SizedBox(height: 24),
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: EmptyStateWidget(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No accounts yet',
              description: 'Add an account to start recording transactions.',
              ctaLabel: 'Add account',
              onCta: _openSheet,
            ),
          ),
        if (active.isNotEmpty) ...[
          StaggeredItem(
            index: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionLabel(colors, 'Active'),
                const SizedBox(height: 8),
                _buildGroup(colors, money, active),
              ],
            ),
          ),
        ],
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 20),
          StaggeredItem(
            index: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionLabel(colors, 'Archived'),
                const SizedBox(height: 8),
                Opacity(
                  opacity: 0.6,
                  child: _buildGroup(colors, money, archived),
                ),
                const SizedBox(height: 8),
                Text(
                  'Archived accounts are hidden when adding transactions but still '
                  'count towards your total.',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 11,
                    height: 1.5,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _sectionLabel(AppColors colors, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: AppFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  Widget _buildTotalCard(
    AppColors colors,
    MoneyFormatter money,
    int total,
    int count,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total Balance',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              minor: total,
              formatter: money,
              textKey: const Key('accounts_total'),
              style: AppFonts.ibmPlexSans(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: colors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            count == 1 ? 'Across 1 account' : 'Across $count accounts',
            style: AppFonts.ibmPlexSans(
              fontSize: 11,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroup(
    AppColors colors,
    MoneyFormatter money,
    List<Account> accounts,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          for (final (index, account) in accounts.indexed) ...[
            _buildRow(
              colors,
              money,
              account,
              isFirst: index == 0,
              isLast: index == accounts.length - 1,
            ),
            if (index != accounts.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 66,
                color: colors.outlineMuted,
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(
    AppColors colors,
    MoneyFormatter money,
    Account account, {
    required bool isFirst,
    required bool isLast,
  }) {
    return InkWell(
      key: Key('account_row_${account.id}'),
      onTap: () => _openSheet(account),
      borderRadius: BorderRadius.vertical(
        top: isFirst ? const Radius.circular(20) : Radius.zero,
        bottom: isLast ? const Radius.circular(20) : Radius.zero,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: colors.brandContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _iconFor(account.type),
                size: 18,
                color: colors.brand,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          account.name,
                          key: Key('account_name_${account.id}'),
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.ibmPlexSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                      if (account.isDefault) ...[
                        const SizedBox(width: 8),
                        Container(
                          key: Key('account_default_${account.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.brandContainer.withValues(
                              alpha: 0.55,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Default',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: colors.brand,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    account.type.label,
                    key: Key('account_type_${account.id}'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 11,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              money.format(account.balanceMinor),
              key: Key('account_balance_${account.id}'),
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: account.balanceMinor < 0
                    ? colors.danger
                    : colors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            PopupMenuButton<_AccountAction>(
              key: Key('account_menu_${account.id}'),
              tooltip: 'Account options',
              icon: Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: colors.textSecondary,
              ),
              onSelected: (action) => _onAction(account, action),
              itemBuilder: (_) => [
                if (!account.isDefault && !account.isArchived)
                  const PopupMenuItem(
                    value: _AccountAction.setDefault,
                    child: Text('Set as default'),
                  ),
                if (account.isArchived)
                  const PopupMenuItem(
                    value: _AccountAction.restore,
                    child: Text('Restore'),
                  )
                else
                  const PopupMenuItem(
                    value: _AccountAction.archive,
                    child: Text('Archive'),
                  ),
                const PopupMenuItem(
                  value: _AccountAction.delete,
                  child: Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Add / edit sheet ──────────────────────────────────────────────────────────
class _AccountSheet extends ConsumerStatefulWidget {
  const _AccountSheet({this.account});

  /// The account to edit, or `null` to create one.
  final Account? account;

  @override
  ConsumerState<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends ConsumerState<_AccountSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _balanceCtrl;
  late AccountType _type;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final account = widget.account;
    _type = account?.type ?? AccountType.cash;
    _nameCtrl = TextEditingController(text: account?.name ?? '');
    _balanceCtrl = TextEditingController(
      text: account == null
          ? ''
          : ref
                .read(moneyFormatterProvider)
                .formatPlain(account.openingBalanceMinor),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  /// Opening balance in minor units; empty text means zero.
  int? _parseBalance(String text) {
    if (text.trim().isEmpty) return 0;
    return MoneyParser.tryParse(
      text,
      decimalDigits: ref.read(moneyFormatterProvider).currency.decimalDigits,
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final balance = _parseBalance(_balanceCtrl.text);
    if (balance == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(accountRepositoryProvider);
    final account = widget.account;
    final result = account == null
        ? await repo.create(
            name: _nameCtrl.text,
            type: _type,
            openingBalanceMinor: balance,
          )
        : await repo.update(
            account.id,
            name: _nameCtrl.text,
            type: _type,
            openingBalanceMinor: balance,
          );
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
      return;
    }
    ref.read(hapticsProvider).success();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnack(messenger, account == null ? 'Account added' : 'Account saved');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final isNew = widget.account == null;
    return Form(
      key: _formKey,
      child: SheetFrame(
        title: isNew ? 'Add Account' : 'Edit Account',
        children: [
          TextFormField(
            key: const Key('account_name_field'),
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Enter a name' : null,
            decoration: const InputDecoration(
              labelText: 'Name',
              counterText: '',
              prefixIcon: Icon(Icons.label_outline_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 16),
          const SheetLabel('Type'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final type in AccountType.values)
                ChoiceChip(
                  key: Key('account_type_chip_${type.name}'),
                  label: Text(type.label),
                  selected: _type == type,
                  showCheckmark: false,
                  selectedColor: colors.brandContainer,
                  backgroundColor: colors.surfaceMuted,
                  side: BorderSide.none,
                  labelStyle: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _type == type ? colors.brand : colors.textSecondary,
                  ),
                  onSelected: (_) {
                    ref.read(hapticsProvider).selection();
                    setState(() => _type = type);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('account_balance_field'),
            controller: _balanceCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => _parseBalance(value ?? '') == null
                ? 'Enter a valid amount'
                : null,
            decoration: InputDecoration(
              labelText: 'Opening Balance',
              hintText: money.formatPlain(0),
              prefixText: money.currency.symbol,
            ),
          ),
          const SizedBox(height: 24),
          SheetError(_error),
          SheetPrimaryButton(
            key: const Key('account_save_button'),
            label: isNew ? 'Add Account' : 'Save Changes',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
