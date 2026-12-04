import 'package:flutter/material.dart';

/// Rondón's visual language: a night watch ledger. Deep slate surfaces,
/// lamp-amber attention, warm bone text and a quiet sky blue for support.
abstract class AppColors {
  // Brand / action
  static const Color primary = Color(0xFFF0B35E);
  static const Color onPrimary = Color(0xFF2A1A06);
  static const Color primaryContainer = Color(0xFFF0B35E);
  static const Color onPrimaryContainer = Color(0xFF2A1A06);
  static const Color primarySoft = Color(0xFF3A2C16);

  // Surfaces (luminance stacking)
  static const Color background = Color(0xFF0B131A);
  static const Color onBackground = Color(0xFFF2EEE4);
  static const Color surface = Color(0xFF0B131A);
  static const Color surfaceBase = Color(0xFF0B131A);
  static const Color surfaceContainerLow = Color(0xFF0F1B24);
  static const Color surfaceContainer = Color(0xFF14232E);
  static const Color surfaceContainerHigh = Color(0xFF1B2E3B);
  static const Color surfaceContainerHighest = Color(0xFF243B49);

  // Text
  static const Color onSurface = Color(0xFFF2EEE4);
  static const Color onSurfaceVariant = Color(0xFFB9C6CC);
  static const Color onSurfaceMuted = Color(0xFF7D929E);

  // Accents & functional
  static const Color accentGlow = Color(0xFFF0B35E);
  static const Color sky = Color(0xFF8FB8C9);
  static const Color outline = Color(0xFF3A4E5A);
  static const Color outlineVariant = Color(0xFF2A3B47);
  static const Color outlineSoft = Color(0xFF22333E);

  static const Color success = Color(0xFF8CC9A8);
  static const Color successContainer = Color(0xFF17382A);
  static const Color warning = Color(0xFFE7A650);
  static const Color warningContainer = Color(0xFF3A2C16);

  static const Color error = Color(0xFFE08B7E);
  static const Color onError = Color(0xFF2E0E09);
  static const Color errorContainer = Color(0xFF4A201B);
  static const Color onErrorContainer = Color(0xFFFFDAD6);

  // Backwards-compatible aliases used across the app.
  static Color outlineTransparent = primaryContainer.withValues(alpha: 0.3);
}
