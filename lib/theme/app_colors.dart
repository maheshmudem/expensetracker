import 'package:flutter/material.dart';

/// Semantic colour tokens for light and dark mode.
///
/// Screens read colours through `context.colors` instead of hard-coded
/// `Color(0x…)` values, so every screen follows the selected theme.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  /// Creates a token set.
  const AppColors({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.surfaceRaised,
    required this.outline,
    required this.outlineMuted,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.brand,
    required this.brandStrong,
    required this.brandContainer,
    required this.onBrand,
    required this.success,
    required this.successContainer,
    required this.warning,
    required this.warningContainer,
    required this.danger,
    required this.dangerContainer,
    required this.info,
    required this.heroStart,
    required this.heroEnd,
    required this.glass,
    required this.shadow,
    required this.chartGrid,
    required this.scrim,
  });

  /// Light mode tokens.
  static const AppColors light = AppColors(
    background: Color(0xFFF8F9FA),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFF5F5F5),
    surfaceRaised: Color(0xFFFFFFFF),
    outline: Color(0xFFE0E0E0),
    outlineMuted: Color(0xFFF0F0F0),
    textPrimary: Color(0xFF1A1A1A),
    textSecondary: Color(0xFF666666),
    textTertiary: Color(0xFF9E9E9E),
    brand: Color(0xFF1B5E20),
    brandStrong: Color(0xFF1B5E20),
    brandContainer: Color(0xFFA5D6A7),
    onBrand: Color(0xFFFFFFFF),
    success: Color(0xFF2E7D32),
    successContainer: Color(0xFFE8F5E9),
    warning: Color(0xFFE65100),
    warningContainer: Color(0xFFFFE0B2),
    danger: Color(0xFFC62828),
    dangerContainer: Color(0xFFFFCDD2),
    info: Color(0xFF1565C0),
    heroStart: Color(0xFF1B5E20),
    heroEnd: Color(0xFF00897B),
    glass: Color(0xD9FFFFFF),
    shadow: Color(0x1A1B5E20),
    chartGrid: Color(0xFFEEEEEE),
    scrim: Color(0x66000000),
  );

  /// Dark mode tokens: deep green-black surfaces, lighter green accents.
  static const AppColors dark = AppColors(
    background: Color(0xFF0F1510),
    surface: Color(0xFF18211A),
    surfaceMuted: Color(0xFF212C23),
    surfaceRaised: Color(0xFF1F2A21),
    outline: Color(0xFF2F3B31),
    outlineMuted: Color(0xFF243026),
    textPrimary: Color(0xFFE8ECE8),
    textSecondary: Color(0xFFADB5AE),
    textTertiary: Color(0xFF7D877F),
    brand: Color(0xFF81C784),
    brandStrong: Color(0xFF2E7D32),
    brandContainer: Color(0xFF1E4620),
    onBrand: Color(0xFFFFFFFF),
    success: Color(0xFF81C784),
    successContainer: Color(0xFF1C3A1E),
    warning: Color(0xFFFFB74D),
    warningContainer: Color(0xFF3D2A12),
    danger: Color(0xFFEF9A9A),
    dangerContainer: Color(0xFF3E1A1A),
    info: Color(0xFF90CAF9),
    heroStart: Color(0xFF1B5E20),
    heroEnd: Color(0xFF00695C),
    glass: Color(0xD918211A),
    shadow: Color(0x66000000),
    chartGrid: Color(0xFF263128),
    scrim: Color(0x99000000),
  );

  /// Scaffold background.
  final Color background;

  /// Cards, sheets, app bars.
  final Color surface;

  /// Inputs, chips, subtle fills.
  final Color surfaceMuted;

  /// Elevated cards on top of [surface].
  final Color surfaceRaised;

  /// Borders and dividers.
  final Color outline;

  /// Faint dividers and tracks.
  final Color outlineMuted;

  /// Main text.
  final Color textPrimary;

  /// Secondary text and icons.
  final Color textSecondary;

  /// Hints and disabled text.
  final Color textTertiary;

  /// Accent for text, icons and outlines (readable on [surface]).
  final Color brand;

  /// Filled brand backgrounds (buttons, hero cards) with [onBrand] content.
  final Color brandStrong;

  /// Soft brand fill (selected chips, indicators).
  final Color brandContainer;

  /// Content on [brandStrong].
  final Color onBrand;

  /// Income, success states.
  final Color success;

  /// Soft success fill.
  final Color successContainer;

  /// Near-limit and warning states.
  final Color warning;

  /// Soft warning fill.
  final Color warningContainer;

  /// Errors, over-budget, destructive actions.
  final Color danger;

  /// Soft danger fill.
  final Color dangerContainer;

  /// Neutral informative accent.
  final Color info;

  /// Hero card gradient start.
  final Color heroStart;

  /// Hero card gradient end.
  final Color heroEnd;

  /// Translucent fill for frosted-glass surfaces.
  final Color glass;

  /// Card shadows.
  final Color shadow;

  /// Chart grid lines.
  final Color chartGrid;

  /// Dimmed background behind overlays.
  final Color scrim;

  /// Gradient used by hero cards.
  LinearGradient get heroGradient => LinearGradient(
    colors: [heroStart, heroEnd],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  @override
  AppColors copyWith({Color? background, Color? surface, Color? brand}) {
    return AppColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceMuted: surfaceMuted,
      surfaceRaised: surfaceRaised,
      outline: outline,
      outlineMuted: outlineMuted,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textTertiary: textTertiary,
      brand: brand ?? this.brand,
      brandStrong: brandStrong,
      brandContainer: brandContainer,
      onBrand: onBrand,
      success: success,
      successContainer: successContainer,
      warning: warning,
      warningContainer: warningContainer,
      danger: danger,
      dangerContainer: dangerContainer,
      info: info,
      heroStart: heroStart,
      heroEnd: heroEnd,
      glass: glass,
      shadow: shadow,
      chartGrid: chartGrid,
      scrim: scrim,
    );
  }

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceMuted: mix(surfaceMuted, other.surfaceMuted),
      surfaceRaised: mix(surfaceRaised, other.surfaceRaised),
      outline: mix(outline, other.outline),
      outlineMuted: mix(outlineMuted, other.outlineMuted),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textTertiary: mix(textTertiary, other.textTertiary),
      brand: mix(brand, other.brand),
      brandStrong: mix(brandStrong, other.brandStrong),
      brandContainer: mix(brandContainer, other.brandContainer),
      onBrand: mix(onBrand, other.onBrand),
      success: mix(success, other.success),
      successContainer: mix(successContainer, other.successContainer),
      warning: mix(warning, other.warning),
      warningContainer: mix(warningContainer, other.warningContainer),
      danger: mix(danger, other.danger),
      dangerContainer: mix(dangerContainer, other.dangerContainer),
      info: mix(info, other.info),
      heroStart: mix(heroStart, other.heroStart),
      heroEnd: mix(heroEnd, other.heroEnd),
      glass: mix(glass, other.glass),
      shadow: mix(shadow, other.shadow),
      chartGrid: mix(chartGrid, other.chartGrid),
      scrim: mix(scrim, other.scrim),
    );
  }
}

/// `context.colors` shortcut.
extension AppColorsContext on BuildContext {
  /// The [AppColors] of the current theme (light tokens as a fallback).
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ?? AppColors.light;
}
