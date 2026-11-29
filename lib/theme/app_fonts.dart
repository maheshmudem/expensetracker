import 'package:flutter/material.dart';

/// Typography helpers for the bundled IBM Plex Sans font.
///
/// The font files live in `assets/fonts/` and are declared in `pubspec.yaml`,
/// so the app renders correctly with no network access.
abstract final class AppFonts {
  /// Family name declared in `pubspec.yaml`.
  static const String family = 'IBMPlexSans';

  /// Returns a [TextStyle] in IBM Plex Sans.
  static TextStyle ibmPlexSans({
    TextStyle? textStyle,
    Color? color,
    Color? backgroundColor,
    double? fontSize,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
    double? letterSpacing,
    double? wordSpacing,
    double? height,
    TextDecoration? decoration,
    Color? decorationColor,
    List<Shadow>? shadows,
    List<FontFeature>? fontFeatures,
  }) {
    return (textStyle ?? const TextStyle()).copyWith(
      fontFamily: family,
      color: color,
      backgroundColor: backgroundColor,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      letterSpacing: letterSpacing,
      wordSpacing: wordSpacing,
      height: height,
      decoration: decoration,
      decorationColor: decorationColor,
      shadows: shadows,
      fontFeatures: fontFeatures,
    );
  }

  /// Applies IBM Plex Sans to every style of [textTheme].
  static TextTheme ibmPlexSansTextTheme([TextTheme? textTheme]) {
    return (textTheme ?? const TextTheme()).apply(fontFamily: family);
  }
}
