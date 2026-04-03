import 'package:flutter/material.dart';

/// Bundled UI font — must match [pubspec.yaml] `fonts:` → `family`.
abstract final class AppFonts {
  static const String family = 'Inter';

  static TextStyle style({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    FontStyle? fontStyle,
    TextDecoration? decoration,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      fontStyle: fontStyle,
      decoration: decoration,
    );
  }
}
