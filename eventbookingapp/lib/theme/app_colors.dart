import 'package:flutter/material.dart';

/// Monochrome palette (dark text on white / light gray surfaces).
/// Typography uses bundled Inter (see [AppFonts] and pubspec `fonts:`).
abstract final class AppColors {
  static const Color primary = Color(0xFF222222);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF7F7F7);
  static const Color border = Color(0xFFDDDDDD);
  static const Color textSecondary = Color(0xFF717171);
  static const Color gradientTop = Color(0xFFF7F7F7);
  static const Color gradientBottom = Color(0xFFFFFFFF);
}
