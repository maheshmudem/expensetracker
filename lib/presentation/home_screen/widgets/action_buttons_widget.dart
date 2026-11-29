import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';

/// Home's quick actions: Add, Reports and a square transfer button.
class ActionButtonsWidget extends StatelessWidget {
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
  Widget build(BuildContext context) {
    // Skeleton extracted: Row of 3 — two wide filled buttons + one square icon button
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _ActionButton(
              label: 'Add',
              icon: Icons.add_rounded,
              onTap: onAdd,
              isPrimary: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _ActionButton(
              label: 'Reports',
              icon: Icons.bar_chart_rounded,
              onTap: onReports,
              isPrimary: true,
            ),
          ),
          const SizedBox(width: 10),
          _SquareActionButton(
            icon: Icons.swap_vert_rounded,
            tooltip: 'Transfer',
            onTap: onTransfer,
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isPrimary;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isPrimary = true,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      lowerBound: 0.96,
      upperBound: 1.0,
      value: 1.0,
    );
    _scaleAnim = _scaleController;
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: _scaleAnim,
      child: GestureDetector(
        onTapDown: (_) => _scaleController.reverse(),
        onTapUp: (_) {
          _scaleController.forward();
          widget.onTap();
        },
        onTapCancel: () => _scaleController.forward(),
        child: Container(
          height: 50,
          decoration: BoxDecoration(
            color: widget.isPrimary ? AppTheme.primary : AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: widget.isPrimary ? Colors.white : AppTheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: AppFonts.ibmPlexSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: widget.isPrimary ? Colors.white : AppTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SquareActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _SquareActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(message: tooltip, child: _buildButton());
  }

  Widget _buildButton() {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      splashColor: AppTheme.primaryContainer,
      child: Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: AppTheme.primaryContainer.withAlpha(153),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, size: 22, color: AppTheme.primary),
      ),
    );
  }
}
