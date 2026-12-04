import 'package:flutter/material.dart';

import 'app_colors.dart';

abstract class AppTextStyles {
  static const String _fontFamily = 'Inter';

  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  static TextStyle get display => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 42,
    fontWeight: FontWeight.w700,
    height: 1.05,
    letterSpacing: -1.6,
    color: AppColors.onSurface,
  );

  static TextStyle get headlineLg => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.7,
    color: AppColors.onSurface,
  );

  static TextStyle get titleLg => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w600,
    height: 1.25,
    letterSpacing: -0.3,
    color: AppColors.onSurface,
  );

  static TextStyle get titleMd => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.35,
    letterSpacing: -0.1,
    color: AppColors.onSurface,
  );

  static TextStyle get bodyLg => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.55,
    color: AppColors.onSurface,
  );

  static TextStyle get bodySm => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: AppColors.onSurfaceVariant,
  );

  static TextStyle get labelCaps => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: 0.15,
    color: AppColors.onSurfaceMuted,
  );

  static TextStyle get scoreNum => const TextStyle(
    fontFamily: _fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.0,
    letterSpacing: -0.4,
    fontFeatures: _tabular,
    color: AppColors.primary,
  );
}
