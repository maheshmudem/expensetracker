import 'dart:math' as math;

import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';

/// Fades and slides [children] in one after another.
///
/// Returns the children wrapped in [StaggeredItem]s, laid out in a [Column].
/// Under reduced motion the children are shown as they are.
class StaggeredEntrance extends StatelessWidget {
  /// Creates a staggered column.
  const StaggeredEntrance({
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
    super.key,
  });

  /// Items, in order of appearance.
  final List<Widget> children;

  /// Cross-axis alignment of the column.
  final CrossAxisAlignment crossAxisAlignment;

  /// Wraps each of [children] in a [StaggeredItem] with its index, for use
  /// inside an existing `Column` or `ListView`.
  static List<Widget> wrap(List<Widget> children) => [
    for (var i = 0; i < children.length; i++)
      StaggeredItem(index: i, child: children[i]),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: crossAxisAlignment,
      mainAxisSize: MainAxisSize.min,
      children: wrap(children),
    );
  }
}

/// One item of a staggered entrance: waits `index * AppMotion.stagger`, then
/// fades in while sliding up a little. No timers are used, so it is safe in
/// widget tests; the delay is capped so long lists do not wait.
class StaggeredItem extends StatefulWidget {
  /// Creates the item.
  const StaggeredItem({
    required this.index,
    required this.child,
    this.offset = 24,
    super.key,
  });

  /// Position in the list; drives the delay.
  final int index;

  /// Content.
  final Widget child;

  /// Initial downward offset in logical pixels.
  final double offset;

  /// Items after this index share the same (maximum) delay.
  static const int maxStaggeredIndex = 8;

  @override
  State<StaggeredItem> createState() => _StaggeredItemState();
}

class _StaggeredItemState extends State<StaggeredItem>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  Animation<double>? _progress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final motion = AppMotion.of(context);
    if (!motion.enabled) return;
    final steps = math.min(widget.index, StaggeredItem.maxStaggeredIndex);
    final delay = motion.stagger * steps;
    final total = delay + motion.medium;
    final start = delay.inMicroseconds / total.inMicroseconds;
    final controller = AnimationController(vsync: this, duration: total);
    _controller = controller;
    _progress = CurvedAnimation(
      parent: controller,
      curve: Interval(start, 1, curve: AppMotion.emphasized),
    );
    controller.forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    if (progress == null) return widget.child;
    return AnimatedBuilder(
      animation: progress,
      builder: (context, child) => Opacity(
        opacity: progress.value,
        child: Transform.translate(
          offset: Offset(0, (1 - progress.value) * widget.offset),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}
