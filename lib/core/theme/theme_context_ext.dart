import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'app_colors.dart';
import 'app_sizes.dart';
import 'app_text_styles.dart';

extension ThemeContextExt on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colorScheme => theme.colorScheme;
  TextTheme get textTheme => theme.textTheme;

  /// Direct access to our custom design tokens.
  AppDesignExtension get design => theme.extension<AppDesignExtension>()!;

  Future<T?> showThemedDialog<T>({
    required Widget title,
    required Widget content,
    List<Widget>? actions,
  }) {
    return showDialog<T>(
      context: this,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
          side: const BorderSide(color: AppColors.outlineSoft),
        ),
        titlePadding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          AppSizes.lg,
          AppSizes.lg,
          AppSizes.sm,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSizes.lg),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          AppSizes.md,
          AppSizes.lg,
          AppSizes.lg,
        ),
        title: DefaultTextStyle(style: AppTextStyles.titleLg, child: title),
        content: DefaultTextStyle(
          style: AppTextStyles.bodyLg.copyWith(
            color: AppColors.onSurfaceVariant,
          ),
          child: content,
        ),
        actions: actions,
      ),
    );
  }

  Future<T?> showThemedBottomSheet<T>({
    required Widget child,
    bool isScrollControlled = true,
  }) {
    return showModalBottomSheet<T>(
      context: this,
      isScrollControlled: isScrollControlled,
      backgroundColor: AppColors.surfaceContainerHigh,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppSizes.radiusXl),
        ),
        side: BorderSide(color: AppColors.outlineSoft),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: child,
      ),
    );
  }
}
