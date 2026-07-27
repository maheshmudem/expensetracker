import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../theme/app_theme.dart';

class _CategoryItem {
  final String label;
  final IconData icon;
  final Color color;

  const _CategoryItem({
    required this.label,
    required this.icon,
    required this.color,
  });
}

class CategoryGridWidget extends StatelessWidget {
  final String selectedCategory;
  final ValueChanged<String> onCategorySelected;

  const CategoryGridWidget({
    super.key,
    required this.selectedCategory,
    required this.onCategorySelected,
  });

  static const List<_CategoryItem> _categories = [
    _CategoryItem(
      label: 'Food',
      icon: Icons.restaurant_rounded,
      color: AppTheme.catFood,
    ),
    _CategoryItem(
      label: 'Transport',
      icon: Icons.directions_car_rounded,
      color: AppTheme.catTransport,
    ),
    _CategoryItem(
      label: 'Shopping',
      icon: Icons.shopping_bag_rounded,
      color: AppTheme.catShopping,
    ),
    _CategoryItem(
      label: 'Health',
      icon: Icons.local_pharmacy_rounded,
      color: AppTheme.catHealth,
    ),
    _CategoryItem(
      label: 'Entertainment',
      icon: Icons.play_circle_rounded,
      color: AppTheme.catEntertainment,
    ),
    _CategoryItem(
      label: 'Bills',
      icon: Icons.receipt_long_rounded,
      color: AppTheme.catBills,
    ),
    _CategoryItem(
      label: 'Travel',
      icon: Icons.flight_rounded,
      color: AppTheme.catTravel,
    ),
    _CategoryItem(
      label: 'Other',
      icon: Icons.more_horiz_rounded,
      color: AppTheme.catOther,
    ),
  ];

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
      itemCount: _categories.length,
      itemBuilder: (context, index) {
        final cat = _categories[index];
        final isSelected = selectedCategory == cat.label;
        return _CategoryTile(
          item: cat,
          isSelected: isSelected,
          onTap: () => onCategorySelected(cat.label),
        );
      },
    );
  }
}

class _CategoryTile extends StatefulWidget {
  final _CategoryItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _CategoryTile({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  @override
  State<_CategoryTile> createState() => _CategoryTileState();
}

class _CategoryTileState extends State<_CategoryTile>
    with SingleTickerProviderStateMixin {
  late AnimationController _scaleCtrl;

  @override
  void initState() {
    super.initState();
    _scaleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      lowerBound: 0.92,
      upperBound: 1.0,
      value: 1.0,
    );
  }

  @override
  void dispose() {
    _scaleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ScaleTransition(
      scale: _scaleCtrl,
      child: GestureDetector(
        onTapDown: (_) => _scaleCtrl.reverse(),
        onTapUp: (_) {
          _scaleCtrl.forward();
          widget.onTap();
        },
        onTapCancel: () => _scaleCtrl.forward(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: widget.isSelected
                ? widget.item.color.withAlpha(38)
                : AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: widget.isSelected
                  ? widget.item.color
                  : AppTheme.outlineLight,
              width: widget.isSelected ? 2 : 1,
            ),
            boxShadow: widget.isSelected
                ? [
                    BoxShadow(
                      color: widget.item.color.withAlpha(51),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withAlpha(10),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.item.icon,
                size: 26,
                color: widget.isSelected
                    ? widget.item.color
                    : const Color(0xFF888888),
              ),
              const SizedBox(height: 6),
              Text(
                widget.item.label,
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 11,
                  fontWeight: widget.isSelected
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: widget.isSelected
                      ? widget.item.color
                      : theme.colorScheme.onSurfaceVariant,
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
