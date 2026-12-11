import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/tags/application/tag_providers.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// User-selectable tag swatch colours stored in the database as ARGB ints.
const List<Color> _tagPalette = [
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

/// Manage user-defined transaction tags: create, rename, recolour and delete.
class TagsScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const TagsScreen({super.key});

  @override
  ConsumerState<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends ConsumerState<TagsScreen> {
  void _openSheet([Tag? tag]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _TagSheet(tag: tag),
    );
  }

  void _report(Result<void> result, {String? success}) {
    if (!mounted) return;
    final message = result.failureOrNull?.message ?? success;
    if (message != null) showSnack(ScaffoldMessenger.of(context), message);
  }

  Future<void> _delete(Tag tag) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete tag?',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            '"${tag.name}" will be removed from every transaction that uses it.',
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
              key: const Key('confirm_delete_tag'),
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
    if (confirmed != true || !mounted) return;
    final res = await ref.read(tagRepositoryProvider).delete(tag.id);
    if (!mounted) return;
    if (res.isOk) ref.read(hapticsProvider).warning();
    _report(res, success: 'Tag deleted');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tagsAsync = ref.watch(tagsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Tags')),
      floatingActionButton: FloatingActionButton(
        key: const Key('tags_add_fab'),
        onPressed: _openSheet,
        backgroundColor: colors.brandStrong,
        foregroundColor: colors.onBrand,
        tooltip: 'New tag',
        child: const Icon(Icons.add_rounded),
      ),
      body: tagsAsync.when(
        loading: _buildLoading,
        error: (_, _) => Center(
          child: Text(
            'Tags could not be loaded.',
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ),
        data: (tags) => _buildBody(colors, tags),
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 60,
          borderRadius: 16,
        ),
        SizedBox(height: 10),
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 60,
          borderRadius: 16,
        ),
        SizedBox(height: 10),
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 60,
          borderRadius: 16,
        ),
      ],
    );
  }

  Widget _buildBody(AppColors colors, List<Tag> tags) {
    if (tags.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.label_outline_rounded,
        title: 'No tags yet',
        description:
            'Create tags like Work, Vacation, or Tax to group transactions '
            'across categories.',
        ctaLabel: 'New tag',
        onCta: _openSheet,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      itemCount: tags.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final tag = tags[index];
        return StaggeredItem(
          index: index,
          child: Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: Key('tag_row_${tag.id}'),
              onTap: () => _openSheet(tag),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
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
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: tag.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: tag.color.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: tag.color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  tag.name,
                                  key: Key('tag_name_${tag.id}'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.ibmPlexSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('tag_edit_${tag.id}'),
                      tooltip: 'Edit tag',
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: colors.textSecondary,
                      ),
                      onPressed: () => _openSheet(tag),
                    ),
                    IconButton(
                      key: Key('tag_delete_${tag.id}'),
                      tooltip: 'Delete tag',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: colors.danger,
                      ),
                      onPressed: () => _delete(tag),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TagSheet extends ConsumerStatefulWidget {
  const _TagSheet({this.tag});

  final Tag? tag;

  @override
  ConsumerState<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends ConsumerState<_TagSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late int _colorArgb;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final tag = widget.tag;
    _nameCtrl = TextEditingController(text: tag?.name ?? '');
    _colorArgb = tag?.colorArgb ?? _tagPalette.first.toARGB32();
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

    final repo = ref.read(tagRepositoryProvider);
    final existing = widget.tag;
    final result = existing == null
        ? await repo.create(name: _nameCtrl.text, colorArgb: _colorArgb)
        : await repo.update(
            existing.id,
            name: _nameCtrl.text,
            colorArgb: _colorArgb,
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

    ref.read(hapticsProvider).success();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnack(messenger, existing == null ? 'Tag added' : 'Tag saved');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isNew = widget.tag == null;
    final selectedColor = Color(_colorArgb);
    final swatches = [
      if (!_tagPalette.any((c) => c.toARGB32() == _colorArgb)) selectedColor,
      ..._tagPalette,
    ];

    return Form(
      key: _formKey,
      child: SheetFrame(
        title: isNew ? 'New Tag' : 'Edit Tag',
        children: [
          TextFormField(
            key: const Key('tag_name_field'),
            controller: _nameCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            maxLength: 24,
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty || trimmed.length > 24) {
                return 'Enter a name of 1 to 24 characters';
              }
              return null;
            },
            decoration: const InputDecoration(
              labelText: 'Tag name',
              hintText: 'e.g. Work, Holiday, Reimbursable',
              counterText: '',
              prefixIcon: Icon(Icons.label_outline_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 16),
          const SheetLabel('Colour'),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final color in swatches)
                InkWell(
                  key: Key('tag_color_${color.toARGB32()}'),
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
            key: const Key('tag_save_button'),
            label: isNew ? 'Add Tag' : 'Save Changes',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
