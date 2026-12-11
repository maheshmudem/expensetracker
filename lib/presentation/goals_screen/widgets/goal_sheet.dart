import 'package:clock/clock.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/goals/application/goal_providers.dart';
import 'package:expensetracker/features/goals/domain/goal.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// User-selectable goal swatch colours stored in the database as ARGB ints.
const List<Color> _goalPalette = [
  AppTheme.catTravel,
  AppTheme.secondary,
  AppTheme.catTransport,
  AppTheme.catFood,
  AppTheme.catShopping,
  AppTheme.catHealth,
  AppTheme.catEntertainment,
  AppTheme.catBills,
  AppTheme.catOther,
  AppTheme.error,
  Color(0xFFF9A825),
  Color(0xFF283593),
];

/// Bottom sheet for creating or editing a savings [Goal].
class GoalSheet extends ConsumerStatefulWidget {
  /// Creates the sheet. Pass [goal] to edit an existing goal.
  const GoalSheet({this.goal, super.key});

  /// Goal being edited, or `null` to create a new goal.
  final Goal? goal;

  @override
  ConsumerState<GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<GoalSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _targetCtrl;
  String? _targetDate;
  late String _iconKey;
  late int _colorArgb;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    final money = ref.read(moneyFormatterProvider);
    _nameCtrl = TextEditingController(text: goal?.name ?? '');
    _targetCtrl = TextEditingController(
      text: goal == null ? '' : money.formatPlain(goal.targetMinor),
    );
    _targetDate = goal?.targetDate;
    _iconKey = goal?.iconKey ?? 'savings';
    _colorArgb = goal?.colorArgb ?? _goalPalette.first.toARGB32();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    super.dispose();
  }

  int? _parseTarget(String text) {
    final minor = MoneyParser.tryParse(
      text,
      decimalDigits: ref.read(moneyFormatterProvider).currency.decimalDigits,
    );
    return minor != null && minor > 0 ? minor : null;
  }

  Future<void> _pickTargetDate() async {
    final now = clock.now();
    final initial = _targetDate != null
        ? LocalDate.parse(_targetDate!)
        : DateTime(now.year, now.month + 6, now.day);
    final picked = await showDatePicker(
      context: context,
      currentDate: now,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _targetDate = LocalDate.of(picked));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final targetMinor = _parseTarget(_targetCtrl.text);
    if (targetMinor == null) return;

    final draft = GoalDraft(
      name: _nameCtrl.text,
      targetMinor: targetMinor,
      targetDate: _targetDate,
      iconKey: _iconKey,
      colorArgb: _colorArgb,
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

    final repo = ref.read(goalRepositoryProvider);
    final existing = widget.goal;
    final result = existing == null
        ? await repo.create(draft)
        : await repo.update(existing.id, draft);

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
    showSnack(messenger, existing == null ? 'Goal created' : 'Goal saved');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final isNew = widget.goal == null;
    final selectedColor = Color(_colorArgb);
    final swatches = [
      if (!_goalPalette.any((c) => c.toARGB32() == _colorArgb)) selectedColor,
      ..._goalPalette,
    ];

    return Form(
      key: _formKey,
      child: SheetFrame(
        title: isNew ? 'New Goal' : 'Edit Goal',
        children: [
          TextFormField(
            key: const Key('goal_name_field'),
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            validator: (value) =>
                (value?.trim().isEmpty ?? true) ? 'Enter a goal name' : null,
            decoration: const InputDecoration(
              labelText: 'Goal name',
              hintText: 'e.g. Emergency Fund, Vacation',
              counterText: '',
              prefixIcon: Icon(Icons.flag_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('goal_target_field'),
            controller: _targetCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => _parseTarget(value ?? '') == null
                ? 'Enter a target greater than zero'
                : null,
            decoration: InputDecoration(
              labelText: 'Target amount',
              hintText: money.formatPlain(0),
              prefixText: money.currency.symbol,
            ),
          ),
          const SizedBox(height: 14),
          const SheetLabel('Target Date (optional)'),
          InkWell(
            key: const Key('goal_target_date'),
            onTap: _pickTargetDate,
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
                  Expanded(
                    child: Text(
                      _targetDate == null
                          ? 'No target date'
                          : DateFormat(
                              'MMM d, y',
                            ).format(LocalDate.parse(_targetDate!)),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        color: _targetDate == null
                            ? colors.textTertiary
                            : colors.textPrimary,
                      ),
                    ),
                  ),
                  if (_targetDate != null)
                    GestureDetector(
                      key: const Key('goal_clear_target_date'),
                      onTap: () => setState(() => _targetDate = null),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const SheetLabel('Icon'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in CategoryIcons.keys)
                InkWell(
                  key: Key('goal_icon_$key'),
                  onTap: () {
                    ref.read(hapticsProvider).selection();
                    setState(() => _iconKey = key);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: key == _iconKey
                          ? selectedColor.withValues(alpha: 0.16)
                          : colors.surfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: key == _iconKey
                            ? selectedColor
                            : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      CategoryIcons.of(key),
                      size: 20,
                      color: key == _iconKey
                          ? selectedColor
                          : colors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const SheetLabel('Colour'),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final color in swatches)
                InkWell(
                  key: Key('goal_color_${color.toARGB32()}'),
                  onTap: () {
                    ref.read(hapticsProvider).selection();
                    setState(() => _colorArgb = color.toARGB32());
                  },
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                    child: color.toARGB32() == _colorArgb
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: colors.onBrand,
                          )
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          SheetError(_error),
          SheetPrimaryButton(
            key: const Key('goal_save_button'),
            label: isNew ? 'Create Goal' : 'Save Changes',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
