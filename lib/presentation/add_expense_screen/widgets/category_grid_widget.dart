import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';

/// Grid of selectable categories; the selection is a category id.
class CategoryGridWidget extends StatelessWidget {
  /// Creates the grid for [categories].
  const CategoryGridWidget({
    super.key,
    required this.categories,
    required this.selectedCategoryId,
    required this.onCategorySelected,
  });

  /// Categories to offer, in display order.
  final List<Category> categories;

  /// Id of the selected category, or `null`.
  final String? selectedCategoryId;

  /// Called with the tapped category.
  final ValueChanged<Category> onCategorySelected;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: categories.length,
      itemBuilder: (context, index) {
        final cat = categories[index];
        return _CategoryTile(
          key: ValueKey(cat.id),
          item: cat,
          isSelected: selectedCategoryId == cat.id,
          onTap: () => onCategorySelected(cat),
        );
      },
    );
  }
}

class _CategoryTile extends StatefulWidget {
  final Category item;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryTile({
    super.key,
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    return AnimatedScale(
      scale: _pressed ? 0.93 : 1,
      duration: motion.fast,
      curve: AppMotion.standard,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onTap();
        },
        onTapCancel: () => setState(() => _pressed = false),
        child: AnimatedContainer(
          duration: motion.short,
          curve: AppMotion.standard,
          decoration: BoxDecoration(
            color: widget.isSelected
                ? widget.item.color.withValues(alpha: 0.16)
                : colors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: widget.isSelected ? widget.item.color : colors.outline,
              width: widget.isSelected ? 2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: widget.isSelected
                    ? widget.item.color.withValues(alpha: 0.2)
                    : colors.shadow.withValues(alpha: 0.05),
                blurRadius: widget.isSelected ? 10 : 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                CategoryIcons.of(widget.item.iconKey),
                size: 26,
                color: widget.isSelected
                    ? widget.item.color
                    : colors.textSecondary,
              ),
              const SizedBox(height: 6),
              Text(
                widget.item.label,
                style: AppFonts.ibmPlexSans(
                  fontSize: 11,
                  fontWeight: widget.isSelected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: widget.isSelected
                      ? widget.item.color
                      : colors.textSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
