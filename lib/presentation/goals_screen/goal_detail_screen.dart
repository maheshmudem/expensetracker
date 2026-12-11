import 'package:clock/clock.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/goals/application/goal_providers.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/goals_screen/widgets/goal_sheet.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/confetti_overlay.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/progress_ring.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

enum _GoalMenuAction { edit, toggleArchive, delete }

/// Detail page for a single savings goal with deposits, withdrawals, history,
/// and a confetti burst when the goal reaches 100%.
class GoalDetailScreen extends ConsumerStatefulWidget {
  /// Creates the detail screen for [goalId].
  const GoalDetailScreen({required this.goalId, super.key});

  /// Primary key of the goal to display.
  final String goalId;

  @override
  ConsumerState<GoalDetailScreen> createState() => _GoalDetailScreenState();
}

class _GoalDetailScreenState extends ConsumerState<GoalDetailScreen> {
  final ConfettiController _confetti = ConfettiController();

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  void _openEditSheet(Goal goal) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GoalSheet(goal: goal),
    );
  }

  Future<void> _openContributionSheet({required bool isWithdrawal}) async {
    final reached = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _ContributionSheet(goalId: widget.goalId, isWithdrawal: isWithdrawal),
    );
    if (!mounted || reached == null) return;
    final messenger = ScaffoldMessenger.of(context);
    if (reached) {
      _confetti.burst();
      ref.read(hapticsProvider).success();
      showSnack(messenger, 'Goal reached!');
    } else if (isWithdrawal) {
      ref.read(hapticsProvider).light();
      showSnack(messenger, 'Withdrawal recorded');
    } else {
      ref.read(hapticsProvider).light();
      showSnack(messenger, 'Money added to goal');
    }
  }

  void _report(Result<void> result, {String? success}) {
    if (!mounted) return;
    final message = result.failureOrNull?.message ?? success;
    if (message != null) showSnack(ScaffoldMessenger.of(context), message);
  }

  Future<void> _onMenuAction(Goal goal, _GoalMenuAction action) async {
    final repo = ref.read(goalRepositoryProvider);
    switch (action) {
      case _GoalMenuAction.edit:
        _openEditSheet(goal);
      case _GoalMenuAction.toggleArchive:
        final nextArchived = !goal.isArchived;
        final res = await repo.setArchived(goal.id, archived: nextArchived);
        if (!mounted) return;
        if (res.isOk) ref.read(hapticsProvider).selection();
        _report(res, success: nextArchived ? 'Goal archived' : 'Goal restored');
      case _GoalMenuAction.delete:
        final confirmed = await _confirmDeleteGoal(goal);
        if (confirmed != true || !mounted) return;
        final res = await repo.delete(goal.id);
        if (!mounted) return;
        final failure = res.failureOrNull;
        if (failure != null) {
          showSnack(ScaffoldMessenger.of(context), failure.message);
          return;
        }
        ref.read(hapticsProvider).warning();
        final messenger = ScaffoldMessenger.of(context);
        Navigator.of(context).pop();
        showSnack(messenger, 'Goal deleted');
    }
  }

  Future<bool?> _confirmDeleteGoal(Goal goal) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete goal?',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            '"${goal.name}" and its entire contribution history will be '
            'permanently removed.',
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
              key: const Key('confirm_delete_goal'),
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

  Future<void> _deleteContribution(GoalContribution entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Remove entry?',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            'This ${entry.isWithdrawal ? 'withdrawal' : 'deposit'} will be '
            'deleted and the goal total updated.',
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
              key: const Key('confirm_delete_contribution'),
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
    if (confirmed != true) return;
    final res = await ref
        .read(goalRepositoryProvider)
        .deleteContribution(entry.id);
    if (res.isOk) ref.read(hapticsProvider).warning();
    _report(res, success: 'Entry removed');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final goalAsync = ref.watch(goalProvider(widget.goalId));
    final contributionsAsync = ref.watch(
      goalContributionsProvider(widget.goalId),
    );
    final money = ref.watch(moneyFormatterProvider);
    final today = ref.watch(todayProvider);
    final goal = goalAsync.value;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: colors.background,
          appBar: AppBar(
            title: Text(goal?.name ?? 'Goal'),
            actions: [
              if (goal != null)
                PopupMenuButton<_GoalMenuAction>(
                  key: const Key('goal_detail_menu'),
                  tooltip: 'Goal options',
                  onSelected: (action) => _onMenuAction(goal, action),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: _GoalMenuAction.edit,
                      child: Text('Edit goal'),
                    ),
                    PopupMenuItem(
                      value: _GoalMenuAction.toggleArchive,
                      child: Text(goal.isArchived ? 'Unarchive' : 'Archive'),
                    ),
                    const PopupMenuItem(
                      value: _GoalMenuAction.delete,
                      child: Text('Delete'),
                    ),
                  ],
                ),
            ],
          ),
          body: goalAsync.when(
            loading: _buildLoading,
            error: (_, _) => Center(
              child: Text(
                'Goal could not be loaded.',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
            ),
            data: (g) {
              if (g == null) {
                return Center(
                  child: Text(
                    'Goal not found.',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      color: colors.textSecondary,
                    ),
                  ),
                );
              }
              return _buildContent(colors, money, today, g, contributionsAsync);
            },
          ),
        ),
        Positioned.fill(child: ConfettiOverlay(controller: _confetti)),
      ],
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 260,
          borderRadius: 20,
        ),
        SizedBox(height: 16),
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 52,
          borderRadius: 14,
        ),
      ],
    );
  }

  Widget _buildContent(
    AppColors colors,
    MoneyFormatter money,
    String today,
    Goal goal,
    AsyncValue<List<GoalContribution>> contributionsAsync,
  ) {
    final accent = goal.isCompleted ? colors.success : goal.color;
    final perMonth = goal.perMonthNeededMinor(today);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        // Hero progress card
        StaggeredItem(
          index: 0,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: goal.isCompleted
                    ? colors.success.withValues(alpha: 0.45)
                    : colors.outlineMuted,
              ),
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
                if (goal.isCompleted || goal.isArchived) ...[
                  Wrap(
                    spacing: 8,
                    children: [
                      if (goal.isCompleted)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.successContainer,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Reached!',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: colors.success,
                            ),
                          ),
                        ),
                      if (goal.isArchived)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceMuted,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Archived',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                ProgressRing(
                  progress: goal.progress,
                  size: 140,
                  stroke: 11,
                  color: accent,
                  trackColor: colors.outlineMuted,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        CategoryIcons.of(goal.iconKey),
                        size: 30,
                        color: accent,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${goal.percent}%',
                        key: const Key('goal_detail_percent'),
                        style: AppFonts.ibmPlexSans(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AnimatedMoney(
                    minor: goal.savedMinor,
                    formatter: money,
                    textKey: const Key('goal_detail_saved'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'saved so far',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _MetricTile(
                        label: 'Target',
                        minor: goal.targetMinor,
                        money: money,
                        valueKey: const Key('goal_detail_target'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MetricTile(
                        label: 'Remaining',
                        minor: goal.remainingMinor,
                        money: money,
                        valueKey: const Key('goal_detail_remaining'),
                      ),
                    ),
                  ],
                ),
                if (goal.targetDate != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.brandContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.event_available_rounded,
                          size: 18,
                          color: colors.brand,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            perMonth != null
                                ? 'Save ${money.format(perMonth)} / month to '
                                      'reach by ${DateFormat('MMM d, y').format(LocalDate.parse(goal.targetDate!))}'
                                : 'Target date: ${DateFormat('MMM d, y').format(LocalDate.parse(goal.targetDate!))}',
                            key: const Key('goal_per_month_callout'),
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.brand,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Add money / Withdraw actions
        StaggeredItem(
          index: 1,
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('goal_add_money'),
                  onPressed: () => _openContributionSheet(isWithdrawal: false),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.brandStrong,
                    foregroundColor: colors.onBrand,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(
                    'Add money',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('goal_withdraw'),
                  onPressed: () => _openContributionSheet(isWithdrawal: true),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.outline),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.remove_rounded, size: 20),
                  label: Text(
                    'Withdraw',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Contribution history
        StaggeredItem(
          index: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'History',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              contributionsAsync.when(
                loading: () => const LoadingSkeletonWidget(
                  width: double.infinity,
                  height: 84,
                  borderRadius: 16,
                ),
                error: (_, _) => Text(
                  'History could not be loaded.',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
                data: (items) => _buildHistory(colors, money, items),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHistory(
    AppColors colors,
    MoneyFormatter money,
    List<GoalContribution> items,
  ) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.outlineMuted),
        ),
        child: Text(
          'No deposits yet. Tap Add money to log your first contribution.',
          textAlign: TextAlign.center,
          style: AppFonts.ibmPlexSans(
            fontSize: 13,
            color: colors.textSecondary,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
      ),
      child: Column(
        children: [
          for (final (index, entry) in items.indexed) ...[
            Padding(
              key: Key('contribution_row_${entry.id}'),
              padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: entry.isWithdrawal
                          ? colors.dangerContainer
                          : colors.successContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      entry.isWithdrawal
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded,
                      size: 18,
                      color: entry.isWithdrawal
                          ? colors.danger
                          : colors.success,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.note ??
                              (entry.isWithdrawal ? 'Withdrawal' : 'Deposit'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppFonts.ibmPlexSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat(
                            'MMM d, y',
                          ).format(LocalDate.parse(entry.localDate)),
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
                    money.formatSigned(entry.amountMinor),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: entry.isWithdrawal
                          ? colors.danger
                          : colors.success,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  IconButton(
                    key: Key('contribution_delete_${entry.id}'),
                    tooltip: 'Delete entry',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      size: 19,
                      color: colors.textSecondary,
                    ),
                    onPressed: () => _deleteContribution(entry),
                  ),
                ],
              ),
            ),
            if (index != items.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 62,
                color: colors.outlineMuted,
              ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.minor,
    required this.money,
    this.valueKey,
  });

  final String label;
  final int minor;
  final MoneyFormatter money;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppFonts.ibmPlexSans(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              minor: minor,
              formatter: money,
              textKey: valueKey,
              style: AppFonts.ibmPlexSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContributionSheet extends ConsumerStatefulWidget {
  const _ContributionSheet({required this.goalId, required this.isWithdrawal});

  final String goalId;
  final bool isWithdrawal;

  @override
  ConsumerState<_ContributionSheet> createState() => _ContributionSheetState();
}

class _ContributionSheetState extends ConsumerState<_ContributionSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  late String _date;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _date = LocalDate.of(clock.now());
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  int? _parseAmount(String text) {
    final minor = MoneyParser.tryParse(
      text,
      decimalDigits: ref.read(moneyFormatterProvider).currency.decimalDigits,
    );
    return minor != null && minor > 0 ? minor : null;
  }

  Future<void> _pickDate() async {
    final now = clock.now();
    final picked = await showDatePicker(
      context: context,
      currentDate: now,
      initialDate: LocalDate.parse(_date),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _date = LocalDate.of(picked));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amountMinor = _parseAmount(_amountCtrl.text);
    if (amountMinor == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    final result = await ref
        .read(goalRepositoryProvider)
        .addContribution(
          widget.goalId,
          amountMinor: widget.isWithdrawal ? -amountMinor : amountMinor,
          localDate: _date,
          note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        );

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

    Navigator.of(context).pop(result.valueOrNull ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final title = widget.isWithdrawal ? 'Withdraw Money' : 'Add Money';

    return Form(
      key: _formKey,
      child: SheetFrame(
        title: title,
        children: [
          TextFormField(
            key: const Key('contribution_amount_field'),
            controller: _amountCtrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => _parseAmount(value ?? '') == null
                ? 'Enter an amount greater than zero'
                : null,
            decoration: InputDecoration(
              labelText: 'Amount',
              hintText: money.formatPlain(0),
              prefixText: money.currency.symbol,
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('contribution_note_field'),
            controller: _noteCtrl,
            maxLength: 200,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              counterText: '',
              prefixIcon: Icon(Icons.notes_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          const SheetLabel('Date'),
          InkWell(
            key: const Key('contribution_date'),
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                color: colors.surfaceMuted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outline),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    DateFormat('MMM d, y').format(LocalDate.parse(_date)),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          SheetError(_error),
          SheetPrimaryButton(
            key: const Key('contribution_save_button'),
            label: title,
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
