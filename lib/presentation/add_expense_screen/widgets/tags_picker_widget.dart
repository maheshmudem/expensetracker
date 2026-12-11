import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/tags/application/tag_providers.dart';
import 'package:expensetracker/features/tags/domain/tag.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// User-selectable tag swatch colours stored in the database as ARGB ints.
const List<Color> _tagPalette = [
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
];

/// Tag selector for the Add / Edit transaction form, with inline tag creation.
class TagsPickerWidget extends ConsumerWidget {
  /// Creates the picker.
  const TagsPickerWidget({
    required this.selectedTagIds,
    required this.onToggle,
    required this.onTagCreated,
    super.key,
  });

  /// Currently selected tag ids.
  final Set<String> selectedTagIds;

  /// Called when a tag chip is tapped.
  final ValueChanged<String> onToggle;

  /// Called with the id of a newly created tag so the form can select it.
  final ValueChanged<String> onTagCreated;

  Future<void> _openCreateDialog(BuildContext context, WidgetRef ref) async {
    final createdId = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateTagDialog(),
    );
    if (createdId != null) {
      onTagCreated(createdId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final tagsAsync = ref.watch(tagsProvider);
    final haptics = ref.read(hapticsProvider);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
      child: tagsAsync.when(
        loading: () => const SizedBox(
          height: 36,
          child: Center(
            child: SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        error: (_, _) => Text(
          'Could not load tags',
          style: AppFonts.ibmPlexSans(
            fontSize: 13,
            color: colors.textSecondary,
          ),
        ),
        data: (tags) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in tags)
              _TagChip(
                key: Key('tag_option_${tag.id}'),
                tag: tag,
                selected: selectedTagIds.contains(tag.id),
                onTap: () {
                  haptics.selection();
                  onToggle(tag.id);
                },
              ),
            _NewTagChip(
              key: const Key('add_new_tag_chip'),
              onTap: () {
                haptics.selection();
                _openCreateDialog(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.tag,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Tag tag;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: selected ? tag.color.withValues(alpha: 0.16) : colors.surfaceMuted,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? tag.color : colors.outline,
          width: selected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
              const SizedBox(width: 6),
              Text(
                tag.name,
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? colors.textPrimary : colors.textSecondary,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 4),
                Icon(Icons.check_rounded, size: 15, color: tag.color),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NewTagChip extends StatelessWidget {
  const _NewTagChip({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.brandContainer.withValues(alpha: 0.35),
      shape: StadiumBorder(
        side: BorderSide(color: colors.brand.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_rounded, size: 16, color: colors.brand),
              const SizedBox(width: 4),
              Text(
                'New tag',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.brand,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateTagDialog extends ConsumerStatefulWidget {
  const _CreateTagDialog();

  @override
  ConsumerState<_CreateTagDialog> createState() => _CreateTagDialogState();
}

class _CreateTagDialogState extends ConsumerState<_CreateTagDialog> {
  final TextEditingController _controller = TextEditingController();
  Color _selectedColor = _tagPalette.first;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a tag name.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await ref
        .read(tagRepositoryProvider)
        .create(name: name, colorArgb: _selectedColor.toARGB32());
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _saving = false;
        _error = failure.message;
      });
      return;
    }
    ref.read(hapticsProvider).success();
    Navigator.of(context).pop(result.valueOrNull);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'New tag',
        style: AppFonts.ibmPlexSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: colors.textPrimary,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('new_tag_name_field'),
            controller: _controller,
            autofocus: true,
            inputFormatters: [LengthLimitingTextInputFormatter(24)],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saving ? null : _submit(),
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              color: colors.textPrimary,
            ),
            decoration: InputDecoration(
              labelText: 'Tag name',
              hintText: 'e.g. Work, Vacation',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final swatch in _tagPalette)
                GestureDetector(
                  onTap: () {
                    ref.read(hapticsProvider).selection();
                    setState(() => _selectedColor = swatch);
                  },
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: swatch,
                      shape: BoxShape.circle,
                      border: _selectedColor == swatch
                          ? Border.all(color: colors.textPrimary, width: 2.5)
                          : null,
                    ),
                    child: _selectedColor == swatch
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: colors.onBrand,
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
        ),
        FilledButton(
          key: const Key('new_tag_create_btn'),
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: colors.brandStrong,
            foregroundColor: colors.onBrand,
          ),
          child: Text(
            'Create',
            style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
