import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_card.dart';

class AppShiftCard extends StatelessWidget {
  final String title;
  final String timeRange;
  final List<String>? details;
  final List<Widget>? badges;
  final List<Widget>? actions;
  final VoidCallback? onMenuPressed;
  final Widget? trailing;
  final bool isDisabled;
  final IconData detailIcon;
  final Color? accentColor;

  const AppShiftCard({
    super.key,
    required this.title,
    required this.timeRange,
    this.details,
    this.badges,
    this.actions,
    this.onMenuPressed,
    this.trailing,
    this.isDisabled = false,
    this.detailIcon = Icons.person_outline,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: isDisabled ? 0.55 : 1.0,
      child: AppCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 3,
              decoration: BoxDecoration(
                color: accentColor ?? AppColors.primary,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppSizes.radiusLg),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSizes.containerPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context),
                  const SizedBox(height: AppSizes.sm),
                  _buildTime(context),
                  if (details != null && details!.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.md),
                    Wrap(
                      spacing: AppSizes.sm,
                      runSpacing: AppSizes.sm,
                      children: details!
                          .map(
                            (detail) =>
                                _DetailPill(icon: detailIcon, text: detail),
                          )
                          .toList(),
                    ),
                  ],
                  if (badges != null && badges!.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.md),
                    Wrap(
                      spacing: AppSizes.sm,
                      runSpacing: AppSizes.xs,
                      children: badges!,
                    ),
                  ],
                  if (actions != null && actions!.isNotEmpty) ...[
                    const SizedBox(height: AppSizes.md),
                    const Divider(),
                    const SizedBox(height: AppSizes.sm),
                    Wrap(
                      spacing: AppSizes.sm,
                      runSpacing: AppSizes.sm,
                      children: actions!,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: context.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (trailing == null && onMenuPressed == null)
                const SizedBox.shrink(),
            ],
          ),
        ),
        if (trailing != null)
          trailing!
        else if (onMenuPressed != null)
          IconButton(
            onPressed: onMenuPressed,
            icon: const Icon(Icons.more_horiz, size: 20),
            color: AppColors.onSurfaceMuted,
            tooltip: 'Más opciones',
          ),
      ],
    );
  }

  Widget _buildTime(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.schedule, size: 16, color: AppColors.primary),
        const SizedBox(width: AppSizes.sm),
        Text(
          timeRange,
          style: context.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _DetailPill extends StatelessWidget {
  final IconData icon;
  final String text;

  const _DetailPill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        border: Border.all(color: AppColors.outlineSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.onSurfaceMuted),
          const SizedBox(width: AppSizes.xs),
          Text(
            text,
            style: context.textTheme.bodySmall?.copyWith(
              color: AppColors.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
