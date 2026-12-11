import 'dart:async';
import 'dart:math' as math;

import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/quick_ball/quick_add_sheet.dart';
import 'package:expensetracker/widget/quick_ball/radial_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Floating, draggable quick-add orb overlaid above the tab shell.
///
/// - **Tap** opens [QuickAddSheet].
/// - **Long-press** fans out [RadialMenu]; holding and sliding onto an action
///   invokes it on release, or releasing at the centre leaves it open to tap.
/// - **Drag** repositions the orb within safe bounds and spring-snaps it to
///   the nearest side edge, persisting `(side, yPermille)` in settings.
///
/// Automatically hides when disabled in settings, on the Add tab, or while the
/// soft keyboard is open.
class QuickBall extends ConsumerStatefulWidget {
  /// Creates the Quick Ball overlay for [navigationShell].
  const QuickBall({
    required this.navigationShell,
    this.keyboardOpen = false,
    super.key,
  });

  /// Tab shell used to hide the orb on the Add tab (index `1`).
  final StatefulNavigationShell navigationShell;

  /// Whether the soft keyboard is currently shown, read above the resizing
  /// `Scaffold` so the orb hides even after `Scaffold` consumes `viewInsets`.
  final bool keyboardOpen;

  /// Diameter of the orb in logical pixels.
  static const double diameter = 56;

  /// Horizontal inset from the left and right screen edges.
  static const double edgeMargin = 12;

  /// Physics used when snapping the orb back to a screen edge.
  static const SpringDescription snapSpring = SpringDescription(
    mass: 1,
    stiffness: 320,
    damping: 24,
  );

  @override
  ConsumerState<QuickBall> createState() => _QuickBallState();
}

class _QuickBallState extends ConsumerState<QuickBall>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<RadialAction?> _highlightedAction =
      ValueNotifier<RadialAction?>(null);

  late final AnimationController _snapController;
  Offset _snapStart = Offset.zero;
  Offset _snapTarget = Offset.zero;

  bool _dragging = false;
  Offset? _overrideOffset;
  (QuickBallSide, int)? _pendingPersisted;
  double _lastMaxX = 0;

  OverlayEntry? _radialEntry;
  Offset _radialAnchor = Offset.zero;
  QuickBallSide _radialSide = QuickBallSide.right;
  Size _radialScreenSize = Size.zero;
  EdgeInsets _radialPadding = EdgeInsets.zero;

  @override
  void initState() {
    super.initState();
    _snapController = AnimationController.unbounded(vsync: this)
      ..addListener(_onSnapTick)
      ..addStatusListener(_onSnapStatus);
  }

  @override
  void dispose() {
    _removeRadialOverlay();
    _highlightedAction.dispose();
    _snapController.dispose();
    super.dispose();
  }

  void _onSnapTick() {
    if (!mounted || _dragging) return;
    final lerped = Offset.lerp(_snapStart, _snapTarget, _snapController.value)!;
    final clampedX = lerped.dx
        .clamp(4.0, math.max(4.0, _lastMaxX + 8.0))
        .toDouble();
    setState(() {
      _overrideOffset = Offset(clampedX, lerped.dy);
    });
  }

  void _onSnapStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      if (!mounted) return;
      _maybeReleaseOverride();
    }
  }

  void _maybeReleaseOverride() {
    if (_dragging || _snapController.isAnimating) return;
    final pending = _pendingPersisted;
    final settings = ref.read(settingsProvider).value ?? AppSettings.defaults;
    if (pending == null ||
        (settings.quickBallSide == pending.$1 &&
            settings.quickBallYPermille == pending.$2)) {
      setState(() {
        _overrideOffset = null;
        _pendingPersisted = null;
      });
    } else {
      setState(() {
        _overrideOffset = _snapTarget;
      });
    }
  }

  ({double minX, double maxX, double minY, double maxY}) _bounds(
    Size area,
    MediaQueryData media,
  ) {
    const minX = QuickBall.edgeMargin;
    final maxX = math.max(
      minX,
      area.width - QuickBall.diameter - QuickBall.edgeMargin,
    );
    final minY = media.padding.top + 80.0;
    final clearByView =
        area.height - media.viewPadding.bottom - 110.0 - QuickBall.diameter;
    final clearByPadding =
        area.height - media.padding.bottom - QuickBall.diameter - 16.0;
    final rawMaxY = math.min(clearByView, clearByPadding);
    final maxY = math.max(minY, rawMaxY);
    return (minX: minX, maxX: maxX, minY: minY, maxY: maxY);
  }

  Offset _restOffset(
    AppSettings settings,
    ({double minX, double maxX, double minY, double maxY}) b,
  ) {
    final x = settings.quickBallSide == QuickBallSide.left ? b.minX : b.maxX;
    final fraction = settings.quickBallYPermille.clamp(0, 1000) / 1000.0;
    final y = b.minY + (b.maxY - b.minY) * fraction;
    return Offset(x, y);
  }

  // ── Tap ───────────────────────────────────────────────────────────────────

  void _onTap() {
    if (_radialEntry != null) {
      _removeRadialOverlay();
      return;
    }
    ref.read(hapticsProvider).selection();
    unawaited(showQuickAddSheet(context));
  }

  // ── Drag & spring snap ────────────────────────────────────────────────────

  void _onPanStart(
    DragStartDetails details,
    Offset currentOffset,
    ({double minX, double maxX, double minY, double maxY}) b,
  ) {
    _removeRadialOverlay();
    _snapController.stop();
    _lastMaxX = b.maxX;
    setState(() {
      _dragging = true;
      _overrideOffset = currentOffset;
    });
  }

  void _onPanUpdate(
    DragUpdateDetails details,
    ({double minX, double maxX, double minY, double maxY}) b,
  ) {
    if (!_dragging) return;
    final current = _overrideOffset ?? Offset(b.maxX, b.minY);
    final nextX = (current.dx + details.delta.dx).clamp(b.minX, b.maxX);
    final nextY = (current.dy + details.delta.dy).clamp(b.minY, b.maxY);
    setState(() {
      _overrideOffset = Offset(nextX, nextY);
    });
  }

  void _onPanEnd(
    DragEndDetails details,
    Size area,
    ({double minX, double maxX, double minY, double maxY}) b,
  ) {
    if (!_dragging) return;
    final current = _overrideOffset ?? Offset(b.maxX, b.minY);
    final centerX = current.dx + QuickBall.diameter / 2;
    final side = centerX < area.width / 2
        ? QuickBallSide.left
        : QuickBallSide.right;
    final targetX = side == QuickBallSide.left ? b.minX : b.maxX;
    final targetY = current.dy.clamp(b.minY, b.maxY);
    final target = Offset(targetX, targetY);

    final span = b.maxY - b.minY;
    final yPermille = span <= 0
        ? 700
        : (((targetY - b.minY) / span) * 1000).round().clamp(0, 1000);

    ref.read(hapticsProvider).light();
    final motion = AppMotion.of(context);
    _lastMaxX = b.maxX;
    _snapStart = current;
    _snapTarget = target;
    _pendingPersisted = (side, yPermille);

    setState(() {
      _dragging = false;
      _overrideOffset = motion.enabled ? current : target;
    });

    unawaited(_persistPosition(side, yPermille));

    final delta = target - current;
    final distance = delta.distance;
    if (!motion.enabled || distance < 1.0) {
      _maybeReleaseOverride();
      return;
    }

    final velocityVec = details.velocity.pixelsPerSecond;
    final projected =
        (velocityVec.dx * delta.dx + velocityVec.dy * delta.dy) /
        (distance * distance);
    final simulation = SpringSimulation(
      QuickBall.snapSpring,
      0,
      1,
      projected.clamp(-4.0, 4.0),
      tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
    );
    _snapController.animateWith(simulation);
  }

  Future<void> _persistPosition(QuickBallSide side, int yPermille) async {
    final result = await ref
        .read(settingsRepositoryProvider)
        .setQuickBallPosition(side, yPermille);
    if (!mounted) return;
    if (result.failureOrNull case final failure?) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
      setState(() {
        _pendingPersisted = null;
        if (!_dragging && !_snapController.isAnimating) {
          _overrideOffset = null;
        }
      });
    }
  }

  // ── Long-press & radial pie menu ──────────────────────────────────────────

  void _onLongPressStart(LongPressStartDetails details, Offset position) {
    _snapController.stop();
    _removeRadialOverlay();

    final media = MediaQuery.of(context);
    final box = context.findRenderObject() as RenderBox?;
    final anchor = box != null
        ? box.localToGlobal(
            position +
                const Offset(QuickBall.diameter / 2, QuickBall.diameter / 2),
          )
        : details.globalPosition;
    final side = anchor.dx < media.size.width / 2
        ? QuickBallSide.left
        : QuickBallSide.right;

    _radialAnchor = anchor;
    _radialSide = side;
    _radialScreenSize = media.size;
    _radialPadding = media.padding;
    _highlightedAction.value = null;

    ref.read(hapticsProvider).light();

    final entry = OverlayEntry(
      builder: (_) => RadialMenu(
        anchor: anchor,
        side: side,
        highlightedAction: _highlightedAction,
        onSelect: _selectRadialAction,
        onDismiss: _removeRadialOverlay,
      ),
    );
    _radialEntry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
  }

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_radialEntry == null) return;
    final hit = hitTestRadialAction(
      globalPosition: details.globalPosition,
      anchor: _radialAnchor,
      side: _radialSide,
      screenSize: _radialScreenSize,
      padding: _radialPadding,
    );
    if (hit != _highlightedAction.value) {
      _highlightedAction.value = hit;
      if (hit != null) {
        ref.read(hapticsProvider).selection();
      }
    }
  }

  void _onLongPressEnd(LongPressEndDetails details) {
    if (_radialEntry == null) return;
    final action =
        _highlightedAction.value ??
        hitTestRadialAction(
          globalPosition: details.globalPosition,
          anchor: _radialAnchor,
          side: _radialSide,
          screenSize: _radialScreenSize,
          padding: _radialPadding,
        );
    if (action != null) {
      _selectRadialAction(action, haptic: false);
    }
    // Otherwise leave the menu open so the user can tap any action or backdrop.
  }

  void _selectRadialAction(RadialAction action, {bool haptic = true}) {
    _removeRadialOverlay();
    if (haptic) ref.read(hapticsProvider).selection();
    final router = GoRouter.maybeOf(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    unawaited(
      executeRadialAction(
        action: action,
        context: context,
        ref: ref,
        router: router,
        messenger: messenger,
      ),
    );
  }

  void _removeRadialOverlay() {
    _highlightedAction.value = null;
    final entry = _radialEntry;
    if (entry == null) return;
    _radialEntry = null;
    entry.remove();
    entry.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<AppSettings>>(settingsProvider, (_, next) {
      final settings = next.value;
      if (settings == null || _dragging || _snapController.isAnimating) return;
      final pending = _pendingPersisted;
      if (pending == null ||
          (settings.quickBallSide == pending.$1 &&
              settings.quickBallYPermille == pending.$2)) {
        if (_overrideOffset != null || _pendingPersisted != null) {
          setState(() {
            _overrideOffset = null;
            _pendingPersisted = null;
          });
        }
      }
    });

    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final media = MediaQuery.of(context);
    final keyboardOpen =
        widget.keyboardOpen ||
        media.viewInsets.bottom > 0 ||
        (View.maybeOf(context)?.viewInsets.bottom ?? 0) > 0;
    final isAddTab = widget.navigationShell.currentIndex == 1;
    final visible = settings.quickBallEnabled && !isAddTab && !keyboardOpen;

    if (!visible && _radialEntry != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _removeRadialOverlay();
      });
    }

    final colors = context.colors;
    final motion = AppMotion.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Size(constraints.maxWidth, constraints.maxHeight);
        final bounds = _bounds(area, media);
        final position = _overrideOffset ?? _restOffset(settings, bounds);

        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: position.dx,
              top: position.dy,
              child: IgnorePointer(
                ignoring: !visible,
                child: AnimatedSwitcher(
                  duration: motion.short,
                  switchInCurve: AppMotion.overshoot,
                  switchOutCurve: AppMotion.standard,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: animation, child: child),
                  ),
                  child: visible
                      ? _buildOrb(colors, area, position, bounds)
                      : const SizedBox.shrink(key: ValueKey('quick_ball_off')),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrb(
    AppColors colors,
    Size area,
    Offset position,
    ({double minX, double maxX, double minY, double maxY}) bounds,
  ) {
    return Semantics(
      key: const ValueKey('quick_ball_on'),
      label: 'Quick add',
      button: true,
      child: GestureDetector(
        key: const Key('quick_ball'),
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        onLongPressStart: (details) => _onLongPressStart(details, position),
        onLongPressMoveUpdate: _onLongPressMoveUpdate,
        onLongPressEnd: _onLongPressEnd,
        onPanStart: (details) => _onPanStart(details, position, bounds),
        onPanUpdate: (details) => _onPanUpdate(details, bounds),
        onPanEnd: (details) => _onPanEnd(details, area, bounds),
        onPanCancel: () => _onPanEnd(DragEndDetails(), area, bounds),
        child: Container(
          width: QuickBall.diameter,
          height: QuickBall.diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: colors.heroGradient,
            border: Border.all(
              color: colors.onBrand.withValues(alpha: 0.24),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.heroStart.withValues(alpha: 0.42),
                blurRadius: 18,
                spreadRadius: 1,
                offset: const Offset(0, 6),
              ),
              BoxShadow(
                color: colors.shadow,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Icon(Icons.add_rounded, size: 28, color: colors.onBrand),
        ),
      ),
    );
  }
}
