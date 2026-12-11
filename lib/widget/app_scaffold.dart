import 'package:expensetracker/widget/quick_ball/quick_ball.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import './app_navigation.dart';

/// Shell of the five main tabs: the tab content, overlays, and the floating
/// glass navigation bar.
///
/// `extendBody` lets content scroll under the bar; the Scaffold reports the
/// bar's height as bottom padding to the tab screens, which use
/// [AppNavigation.bottomClearance] to keep their last item visible.
class AppScaffold extends StatelessWidget {
  /// The router's tab shell.
  final StatefulNavigationShell navigationShell;

  /// Creates the shell.
  const AppScaffold({required this.navigationShell, super.key});

  @override
  Widget build(BuildContext context) {
    // Read before Scaffold consumes bottom viewInsets when resizing its body.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          navigationShell,
          QuickBall(
            navigationShell: navigationShell,
            keyboardOpen: keyboardOpen,
          ),
        ],
      ),
      bottomNavigationBar: AppNavigation(navigationShell: navigationShell),
    );
  }
}
