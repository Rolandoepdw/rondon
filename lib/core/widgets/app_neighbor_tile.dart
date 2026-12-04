import 'package:flutter/material.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';

class AppNeighborTile extends StatelessWidget {
  final NeighborEntity neighbor;
  final VoidCallback onTap;

  const AppNeighborTile({
    super.key,
    required this.neighbor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSizes.md),
      child: Row(
        children: [
          _buildAvatar(context),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        neighbor.fullName,
                        style: context.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (!neighbor.isActive) ...[
                      const SizedBox(width: AppSizes.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(
                            AppSizes.radiusFull,
                          ),
                        ),
                        child: Text(
                          'Inactivo',
                          style: context.textTheme.bodySmall?.copyWith(
                            fontSize: 10,
                            color: AppColors.onSurfaceMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _ProfileDot(
                      isActive:
                          neighbor.operationalProfile ==
                          OperationalProfile.active,
                    ),
                    const SizedBox(width: AppSizes.xs),
                    Text(
                      neighbor.operationalProfile.displayName,
                      style: context.textTheme.bodySmall,
                    ),
                    const SizedBox(width: AppSizes.sm),
                    const _MetaDot(),
                    const SizedBox(width: AppSizes.sm),
                    Icon(
                      neighbor.gender == Gender.female
                          ? Icons.female
                          : Icons.male,
                      size: 13,
                      color: AppColors.onSurfaceMuted,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      neighbor.gender.displayName,
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSizes.sm),
          _buildBalance(context),
        ],
      ),
    );
  }

  Widget _buildAvatar(BuildContext context) {
    final isActive = neighbor.operationalProfile == OperationalProfile.active;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.primarySoft
                : AppColors.surfaceContainerHighest,
            shape: BoxShape.circle,
            border: Border.all(
              color: isActive
                  ? AppColors.primary.withValues(alpha: 0.35)
                  : AppColors.outlineSoft,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            _initials(neighbor.fullName),
            style: context.textTheme.titleSmall?.copyWith(
              color: isActive ? AppColors.primary : AppColors.onSurfaceMuted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Positioned(
          right: -1,
          bottom: -1,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              color: neighbor.isActive
                  ? AppColors.success
                  : AppColors.onSurfaceMuted,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.surfaceBase, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBalance(BuildContext context) {
    final balance = neighbor.balance;
    final color = balance < 0
        ? AppColors.error
        : balance > 0
        ? AppColors.success
        : AppColors.onSurfaceMuted;
    final label = balance < 0
        ? 'debe'
        : balance > 0
        ? 'a favor'
        : 'al día';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '${balance > 0 ? '+' : ''}$balance',
          style: context.design.scoreNum.copyWith(color: color, fontSize: 22),
        ),
        Text(label, style: context.textTheme.bodySmall?.copyWith(fontSize: 11)),
      ],
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.characters.take(2).toString().toUpperCase();
    }
    return '${parts.first.characters.first}${parts[1].characters.first}'
        .toUpperCase();
  }
}

class _ProfileDot extends StatelessWidget {
  final bool isActive;

  const _ProfileDot({required this.isActive});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 6,
      height: 6,
      decoration: BoxDecoration(
        color: isActive ? AppColors.success : AppColors.sky,
        shape: BoxShape.circle,
      ),
    );
  }
}

class _MetaDot extends StatelessWidget {
  const _MetaDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: 3,
      decoration: const BoxDecoration(
        color: AppColors.outline,
        shape: BoxShape.circle,
      ),
    );
  }
}
