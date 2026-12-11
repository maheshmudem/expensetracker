import 'dart:ui';

import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class _TabSpec {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _TabSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });
}

/// Floating glass tab bar. The selected tab always mirrors the router's
/// current branch, so it stays correct when a screen navigates with
/// `context.go`.
class AppNavigation extends ConsumerWidget {
  /// Creates the bar for [navigationShell].
  const AppNavigation({required this.navigationShell, super.key});

  /// The tab shell this bar controls.
  final StatefulNavigationShell navigationShell;

  /// Height of the pill.
  static const double barHeight = 64;

  /// Gap between the pill and the screen edges.
  static const double margin = 16;

  /// Bottom padding a scrollable tab screen needs so its last item can scroll
  /// clear of the floating bar.
  ///
  /// Inside the tab shell the Scaffold already reports the bar's height as
  /// bottom padding (`extendBody`), so this is that padding plus a gap.
  static double bottomClearance(BuildContext context) =>
      MediaQuery.paddingOf(context).bottom + 16;

  static const List<_TabSpec> _tabs = [
    _TabSpec(
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
    _TabSpec(
      label: 'Add',
      icon: Icons.add_circle_outline_rounded,
      selectedIcon: Icons.add_circle_rounded,
    ),
    _TabSpec(
      label: 'Reports',
      icon: Icons.bar_chart_outlined,
      selectedIcon: Icons.bar_chart_rounded,
    ),
    _TabSpec(
      label: 'Budget',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
    ),
    _TabSpec(
      label: 'Profile',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
    ),
  ];

  void _onTap(WidgetRef ref, int index) {
    if (index != navigationShell.currentIndex) {
      ref.read(hapticsProvider).selection();
    }
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final selected = navigationShell.currentIndex;
    final radius = BorderRadius.circular(28);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(margin, 0, margin, margin),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 28,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                color: colors.glass,
                borderRadius: radius,
                border: Border.all(
                  color: colors.outline.withValues(alpha: 0.6),
                ),
              ),
              padding: const EdgeInsets.all(6),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tabWidth = constraints.maxWidth / _tabs.length;
                  return Stack(
                    children: [
                      // Sliding indicator behind the selected tab.
                      AnimatedPositioned(
                        duration: motion.medium,
                        curve: AppMotion.overshoot,
                        left: tabWidth * selected,
                        top: 0,
                        bottom: 0,
                        width: tabWidth,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: colors.brandContainer,
                              borderRadius: BorderRadius.circular(22),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < _tabs.length; i++)
                            Expanded(
                              child: _NavTab(
                                spec: _tabs[i],
                                selected: i == selected,
                                onTap: () => _onTap(ref, i),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.spec,
    required this.selected,
    required this.onTap,
  });

  final _TabSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final color = selected ? colors.brand : colors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.12 : 1,
              duration: motion.short,
              curve: AppMotion.overshoot,
              child: AnimatedSwitcher(
                duration: motion.fast,
                transitionBuilder: (child, animation) =>
                    ScaleTransition(scale: animation, child: child),
                child: Icon(
                  selected ? spec.selectedIcon : spec.icon,
                  key: ValueKey(selected),
                  size: 22,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: motion.fast,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.1,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
              child: Text(
                spec.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
