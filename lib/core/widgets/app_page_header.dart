import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';

class AppPageHeader extends StatelessWidget {
  final String? eyebrow;
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final bool compact;

  const AppPageHeader({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleWidget = Text(
      title,
      style: (compact
          ? context.textTheme.headlineLarge
          : context.textTheme.displayLarge),
    );
    final subtitleWidget = subtitle == null
        ? null
        : Text(
            subtitle!,
            style: context.textTheme.bodyLarge?.copyWith(
              color: AppColors.onSurfaceMuted,
            ),
          );

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final textBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (eyebrow != null) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 18, height: 2, color: AppColors.primary),
                  const SizedBox(width: AppSizes.sm),
                  Text(
                    eyebrow!,
                    style: context.textTheme.labelMedium?.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.sm),
            ],
            titleWidget,
            if (subtitleWidget != null) ...[
              const SizedBox(height: AppSizes.sm),
              subtitleWidget,
            ],
          ],
        );

        if (actions.isEmpty) return textBlock;
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              textBlock,
              const SizedBox(height: AppSizes.md),
              Wrap(
                spacing: AppSizes.sm,
                runSpacing: AppSizes.sm,
                children: actions,
              ),
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: textBlock),
            const SizedBox(width: AppSizes.lg),
            Wrap(
              spacing: AppSizes.sm,
              runSpacing: AppSizes.sm,
              children: actions,
            ),
          ],
        );
      },
    );
  }
}

class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? action;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.textTheme.titleLarge),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: context.textTheme.bodySmall),
              ],
            ],
          ),
        ),
        ?action,
      ],
    );
  }
}
