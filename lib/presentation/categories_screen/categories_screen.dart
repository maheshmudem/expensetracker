import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _CategoryAction { edit, archive }

/// User-selectable category swatch colours stored in the database as ARGB ints.
const List<Color> _palette = [
  AppTheme.catFood,
  AppTheme.catTransport,
  AppTheme.catShopping,
  AppTheme.catHealth,
  AppTheme.catEntertainment,
  AppTheme.catBills,
  AppTheme.catTravel,
  AppTheme.catOther,
  AppTheme.secondary,
  AppTheme.error,
  Color(0xFFF9A825),
  Color(0xFF283593),
];

/// Manage expense and income categories: add, rename, restyle, archive.
class CategoriesScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen> {
  CategoryKind _kind = CategoryKind.expense;

  void _openSheet([Category? category]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategorySheet(kind: _kind, category: category),
    );
  }

  void _report(Result<void> result) {
    final failure = result.failureOrNull;
    if (failure == null || !mounted) return;
    showSnack(ScaffoldMessenger.of(context), failure.message);
  }

  Future<void> _setArchived(Category category, {required bool archived}) async {
    _report(
      await ref
          .read(categoryRepositoryProvider)
          .setArchived(category.id, archived: archived),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final categories = ref.watch(allCategoriesProvider(_kind));

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('Categories'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: 'Add category',
            onPressed: _openSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<CategoryKind>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: CategoryKind.expense,
                    label: Text('Expense'),
                  ),
                  ButtonSegment(
                    value: CategoryKind.income,
                    label: Text('Income'),
                  ),
                ],
                selected: {_kind},
                onSelectionChanged: (selection) {
                  ref.read(hapticsProvider).selection();
                  setState(() => _kind = selection.first);
                },
                style: SegmentedButton.styleFrom(
                  backgroundColor: colors.surface,
                  selectedBackgroundColor: colors.brandContainer,
                  selectedForegroundColor: colors.brand,
                  foregroundColor: colors.textSecondary,
                  side: BorderSide(color: colors.outline),
                  textStyle: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: categories.when(
              loading: () =>
                  Center(child: CircularProgressIndicator(color: colors.brand)),
              error: (_, _) => Center(
                child: Text(
                  'Categories could not be loaded.',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
              ),
              data: (all) => _buildList(colors, all),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(AppColors colors, List<Category> all) {
    final active = all.where((c) => !c.isArchived).toList();
    final archived = all.where((c) => c.isArchived).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text(
          'Archived categories stay on past transactions; they are only '
          'hidden when you add new ones.',
          style: AppFonts.ibmPlexSans(
            fontSize: 11,
            height: 1.5,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 16),
        if (all.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: EmptyStateWidget(
              icon: Icons.category_outlined,
              title: 'No categories yet',
              description: 'Add a category to organise your transactions.',
              ctaLabel: 'Add category',
              onCta: _openSheet,
            ),
          ),
        if (active.isNotEmpty) ...[
          StaggeredItem(
            index: 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionLabel(colors, 'Active'),
                const SizedBox(height: 8),
                _buildGroup(colors, active),
              ],
            ),
          ),
        ],
        if (archived.isNotEmpty) ...[
          const SizedBox(height: 20),
          StaggeredItem(
            index: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionLabel(colors, 'Archived'),
                const SizedBox(height: 8),
                _buildGroup(colors, archived),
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

  Widget _buildGroup(AppColors colors, List<Category> categories) {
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
          for (final (index, category) in categories.indexed) ...[
            _buildRow(
              colors,
              category,
              isFirst: index == 0,
              isLast: index == categories.length - 1,
            ),
            if (index != categories.length - 1)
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
    Category category, {
    required bool isFirst,
    required bool isLast,
  }) {
    final archived = category.isArchived;
    final Widget identity = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: category.color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            CategoryIcons.of(category.iconKey),
            size: 18,
            color: category.color,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            category.name,
            overflow: TextOverflow.ellipsis,
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.textPrimary,
            ),
          ),
        ),
      ],
    );

    return InkWell(
      key: Key('category_row_${category.id}'),
      onTap: () => _openSheet(category),
      borderRadius: BorderRadius.vertical(
        top: isFirst ? const Radius.circular(20) : Radius.zero,
        bottom: isLast ? const Radius.circular(20) : Radius.zero,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          children: [
            Expanded(
              child: archived
                  ? Opacity(opacity: 0.5, child: identity)
                  : identity,
            ),
            if (archived)
              TextButton(
                key: Key('category_restore_${category.id}'),
                onPressed: () => _setArchived(category, archived: false),
                child: Text(
                  'Restore',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.brand,
                  ),
                ),
              )
            else
              PopupMenuButton<_CategoryAction>(
                key: Key('category_menu_${category.id}'),
                tooltip: 'Category options',
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: colors.textSecondary,
                ),
                onSelected: (action) {
                  switch (action) {
                    case _CategoryAction.edit:
                      _openSheet(category);
                    case _CategoryAction.archive:
                      _setArchived(category, archived: true);
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: _CategoryAction.edit,
                    child: Text('Edit'),
                  ),
                  // System categories are the fallback for old transactions.
                  if (!category.isSystem)
                    const PopupMenuItem(
                      value: _CategoryAction.archive,
                      child: Text('Archive'),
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
class _CategorySheet extends ConsumerStatefulWidget {
  const _CategorySheet({required this.kind, this.category});

  /// Kind of a new category; ignored when editing.
  final CategoryKind kind;

  /// The category to edit, or `null` to create one.
  final Category? category;

  @override
  ConsumerState<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends ConsumerState<_CategorySheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late String _iconKey;
  late int _colorArgb;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final category = widget.category;
    _nameCtrl = TextEditingController(text: category?.name ?? '');
    _iconKey = category?.iconKey ?? 'category';
    _colorArgb = category?.colorArgb ?? _palette.first.toARGB32();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = ref.read(categoryRepositoryProvider);
    final category = widget.category;
    final result = category == null
        ? await repo.create(
            kind: widget.kind,
            name: _nameCtrl.text,
            iconKey: _iconKey,
            colorArgb: _colorArgb,
          )
        : await repo.update(
            category.id,
            name: _nameCtrl.text,
            iconKey: _iconKey,
            colorArgb: _colorArgb,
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
    showSnack(
      messenger,
      category == null ? 'Category added' : 'Category saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final appColors = context.colors;
    final isNew = widget.category == null;
    final selectedColor = Color(_colorArgb);
    // A colour saved by an older palette stays selectable.
    final swatches = [
      if (!_palette.any((c) => c.toARGB32() == _colorArgb)) selectedColor,
      ..._palette,
    ];
    final kindLabel =
        (widget.category?.kind ?? widget.kind) == CategoryKind.expense
        ? 'Expense'
        : 'Income';

    return Form(
      key: _formKey,
      child: SheetFrame(
        title: isNew ? 'Add $kindLabel Category' : 'Edit Category',
        children: [
          TextFormField(
            key: const Key('category_name_field'),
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
          const SheetLabel('Icon'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final key in CategoryIcons.keys)
                InkWell(
                  key: Key('category_icon_$key'),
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
                          : appColors.surfaceMuted,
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
                          : appColors.textSecondary,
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
                  key: Key('category_color_${color.toARGB32()}'),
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
                            color: appColors.onBrand,
                          )
                        : null,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          SheetError(_error),
          SheetPrimaryButton(
            key: const Key('category_save_button'),
            label: isNew ? 'Add Category' : 'Save Changes',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
