import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';

enum AppButtonType { primary, secondary, tertiary, danger }

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppButtonType type;
  final IconData? icon;
  final bool isLoading;

  const AppButton.primary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
  }) : type = AppButtonType.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
  }) : type = AppButtonType.secondary;

  const AppButton.tertiary({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
  }) : type = AppButtonType.tertiary;

  const AppButton.danger({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
  }) : type = AppButtonType.danger;

  @override
  Widget build(BuildContext context) {
    switch (type) {
      case AppButtonType.primary:
        return ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          child: _buildContent(context, AppColors.onPrimary),
        );
      case AppButtonType.secondary:
        return OutlinedButton(
          onPressed: isLoading ? null : onPressed,
          child: _buildContent(context, AppColors.onSurface),
        );
      case AppButtonType.danger:
        return ElevatedButton(
          onPressed: isLoading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.errorContainer,
            foregroundColor: AppColors.onErrorContainer,
          ),
          child: _buildContent(context, AppColors.onErrorContainer),
        );
      case AppButtonType.tertiary:
        return TextButton(
          onPressed: isLoading ? null : onPressed,
          child: _buildContent(context, AppColors.primary),
        );
    }
  }

  Widget _buildContent(BuildContext context, Color foreground) {
    if (isLoading) {
      return SizedBox(
        width: AppSizes.lg,
        height: AppSizes.lg,
        child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
      );
    }

    final text = Text(
      label,
      style: TextStyle(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.1,
        color: foreground,
      ),
    );

    if (icon == null) return text;
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: foreground),
        const SizedBox(width: AppSizes.sm),
        text,
      ],
    );
  }
}
