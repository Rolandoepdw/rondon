import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';

enum AppBadgeType { info, success, warning, error }

class AppBadge extends StatelessWidget {
  final String label;
  final AppBadgeType type;

  const AppBadge({
    super.key,
    required this.label,
    this.type = AppBadgeType.info,
  });

  @override
  Widget build(BuildContext context) {
    final (color, background) = _colors(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.design.labelCaps.copyWith(
          color: color,
          fontSize: 11,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  (Color, Color) _colors(BuildContext context) {
    switch (type) {
      case AppBadgeType.success:
        return (AppColors.success, AppColors.successContainer);
      case AppBadgeType.warning:
        return (AppColors.warning, AppColors.warningContainer);
      case AppBadgeType.error:
        return (AppColors.error, AppColors.errorContainer);
      case AppBadgeType.info:
        return (AppColors.sky, AppColors.surfaceContainerHighest);
    }
  }
}
