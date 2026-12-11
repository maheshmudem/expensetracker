import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Home's quick actions: crisp surface chips for Add, Reports and Transfer.
class ActionButtonsWidget extends ConsumerWidget {
  /// Creates the row.
  const ActionButtonsWidget({
    super.key,
    required this.onAdd,
    required this.onReports,
    required this.onTransfer,
  });

  /// Opens the Add screen.
  final VoidCallback onAdd;

  /// Opens the Reports tab.
  final VoidCallback onReports;

  /// Opens the Add screen preset to a transfer.
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final haptics = ref.read(hapticsProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _ActionChip(
              label: 'Add',
              icon: Icons.add_rounded,
              emphasized: true,
              onTap: () {
                haptics.selection();
                onAdd();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ActionChip(
              label: 'Reports',
              icon: Icons.bar_chart_rounded,
              onTap: () {
                haptics.selection();
                onReports();
              },
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Tooltip(
              message: 'Transfer',
              child: _ActionChip(
                label: 'Transfer',
                icon: Icons.swap_vert_rounded,
                onTap: () {
                  haptics.selection();
                  onTransfer();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatefulWidget {
  const _ActionChip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.emphasized = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool emphasized;

  @override
  State<_ActionChip> createState() => _ActionChipState();
}

class _ActionChipState extends State<_ActionChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final bg = widget.emphasized ? colors.brandStrong : colors.surface;
    final fg = widget.emphasized ? colors.onBrand : colors.textPrimary;
    final iconBg = widget.emphasized
        ? colors.onBrand.withValues(alpha: 0.18)
        : colors.brandContainer.withValues(alpha: 0.5);
    final iconColor = widget.emphasized ? colors.onBrand : colors.brand;

    return AnimatedScale(
      scale: _pressed ? 0.96 : 1,
      duration: motion.fast,
      curve: AppMotion.standard,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: widget.onTap,
          onHighlightChanged: (value) {
            if (_pressed != value) setState(() => _pressed = value);
          },
          borderRadius: BorderRadius.circular(16),
          splashColor: colors.brandContainer.withValues(alpha: 0.35),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: widget.emphasized
                  ? null
                  : Border.all(color: colors.outline.withValues(alpha: 0.7)),
              boxShadow: [
                BoxShadow(
                  color: colors.shadow.withValues(
                    alpha: widget.emphasized ? 0.25 : 0.08,
                  ),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(widget.icon, size: 17, color: iconColor),
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
