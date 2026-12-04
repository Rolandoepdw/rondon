import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;
  final bool showBorder;
  final EdgeInsetsGeometry? margin;

  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.color,
    this.showBorder = true,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: Material(
        color: color ?? AppColors.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSizes.radiusLg),
          side: showBorder
              ? const BorderSide(color: AppColors.outlineSoft, width: 1)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          hoverColor: AppColors.surfaceContainerHigh.withValues(alpha: 0.5),
          splashColor: AppColors.primary.withValues(alpha: 0.06),
          child: Padding(
            padding: padding ?? const EdgeInsets.all(AppSizes.containerPadding),
            child: child,
          ),
        ),
      ),
    );
  }
}
