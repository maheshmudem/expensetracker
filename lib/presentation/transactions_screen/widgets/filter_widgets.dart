import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';

/// A rounded chip of the history filter bar.
///
/// Filled with the primary colour while [selected].
class FilterPill extends StatelessWidget {
  /// Creates a chip.
  const FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.opensSheet = false,
    super.key,
  });

  /// Text of the chip.
  final String label;

  /// Whether the filter behind this chip is active.
  final bool selected;

  /// Called when the chip is tapped.
  final VoidCallback onTap;

  /// Optional leading icon.
  final IconData? icon;

  /// Shows a small arrow to hint that a picker opens.
  final bool opensSheet;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = selected ? colors.onBrand : colors.textSecondary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? colors.brandStrong : colors.surface,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? colors.brandStrong : colors.outline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: foreground),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: foreground,
                  ),
                ),
                if (opensSheet) ...[
                  const SizedBox(width: 2),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: foreground,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line of [showFilterSheet]: a choice, or a section header.
class FilterSheetOption<T> {
  /// A selectable line that yields [value].
  const FilterSheetOption(this.value, this.label, {this.icon, this.color})
    : isHeader = false;

  /// A non-selectable section title.
  const FilterSheetOption.header(this.label)
    : value = null,
      icon = null,
      color = null,
      isHeader = true;

  /// Value returned when this line is chosen (`null` means "no filter").
  final T? value;

  /// Text of the line.
  final String label;

  /// Optional leading icon.
  final IconData? icon;

  /// Colour of [icon].
  final Color? color;

  /// Whether this is a section title.
  final bool isHeader;
}

/// Shows a bottom sheet with [options] and returns the chosen one, or `null`
/// when the sheet was dismissed.
Future<FilterSheetOption<T>?> showFilterSheet<T>(
  BuildContext context, {
  required String title,
  required List<FilterSheetOption<T>> options,
  required T? selected,
}) {
  return showModalBottomSheet<FilterSheetOption<T>>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) {
      final colors = sheetContext.colors;
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outline,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text(
                    title,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: options.length,
                    itemBuilder: (_, index) {
                      final option = options[index];
                      if (option.isHeader) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                          child: Text(
                            option.label.toUpperCase(),
                            style: AppFonts.ibmPlexSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                              color: colors.textSecondary,
                            ),
                          ),
                        );
                      }
                      final isSelected = option.value == selected;
                      final color = option.color ?? colors.brand;
                      return InkWell(
                        onTap: () => Navigator.of(sheetContext).pop(option),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              if (option.icon != null) ...[
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.14),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    option.icon,
                                    size: 18,
                                    color: color,
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Expanded(
                                child: Text(
                                  option.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppFonts.ibmPlexSans(
                                    fontSize: 15,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    color: isSelected
                                        ? colors.brand
                                        : colors.textPrimary,
                                  ),
                                ),
                              ),
                              if (isSelected)
                                Icon(
                                  Icons.check_rounded,
                                  size: 20,
                                  color: colors.brand,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
