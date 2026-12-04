import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/domain/usecases/get_replacement_candidates.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

class ReplacementBottomSheet extends StatefulWidget {
  final String shiftId;
  final NeighborEntity originalNeighbor;

  const ReplacementBottomSheet({
    super.key,
    required this.shiftId,
    required this.originalNeighbor,
  });

  @override
  State<ReplacementBottomSheet> createState() => _ReplacementBottomSheetState();
}

class _ReplacementBottomSheetState extends State<ReplacementBottomSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ShiftsCubit>().loadReplacementCandidates(
        shiftId: widget.shiftId,
        originalNeighborId: widget.originalNeighbor.id,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.lg,
            AppSizes.md,
            AppSizes.lg,
            AppSizes.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeader(context),
              const SizedBox(height: AppSizes.md),
              Expanded(
                child: BlocBuilder<ShiftsCubit, ShiftsState>(
                  builder: (context, state) {
                    if (state.candidatesLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (state.errorMessage != null &&
                        state.replacementCandidates.isEmpty) {
                      return AppCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.info_outline,
                              color: AppColors.error,
                              size: 28,
                            ),
                            const SizedBox(height: AppSizes.sm),
                            Text(
                              state.errorMessage!,
                              textAlign: TextAlign.center,
                              style: context.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      );
                    }

                    final candidates = state.replacementCandidates;
                    if (candidates.isEmpty) {
                      return AppCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.person_search_outlined,
                              color: AppColors.onSurfaceMuted,
                              size: 32,
                            ),
                            const SizedBox(height: AppSizes.sm),
                            Text(
                              'No hay candidatos elegibles',
                              style: context.textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Todos tienen guardia cercana, no cumplen el descanso o no encajan con el género del turno.',
                              style: context.textTheme.bodySmall,
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: candidates.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSizes.sm),
                      itemBuilder: (context, index) => _CandidateTile(
                        candidate: candidates[index],
                        onAssign: () =>
                            _confirmReplacement(context, candidates[index]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: AppSizes.md),
              const Divider(),
              const SizedBox(height: AppSizes.sm),
              SizedBox(
                width: double.infinity,
                child: AppButton.secondary(
                  label: 'Dejar la vacante sin cubrir',
                  icon: Icons.person_off_outlined,
                  onPressed: () => _confirmEmpty(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.25),
            ),
          ),
          child: const Icon(
            Icons.swap_horiz,
            color: AppColors.primary,
            size: 22,
          ),
        ),
        const SizedBox(width: AppSizes.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Reemplazar a ${widget.originalNeighbor.fullName}',
                style: context.textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                'Solo aparecen personas que cumplen descanso, género y equidad.',
                style: context.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close, size: 20),
        ),
      ],
    );
  }

  void _confirmReplacement(BuildContext context, NeighborCandidate candidate) {
    context.showThemedDialog(
      title: const Text('Confirmar refuerzo'),
      content: Text(
        '${candidate.neighbor.fullName} cubrirá a ${widget.originalNeighbor.fullName}. '
        '${widget.originalNeighbor.fullName} recibe la penalización y el refuerzo suma su punto al auditarlo.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.primary(
          label: 'Asignar',
          onPressed: () {
            final cubit = this.context.read<ShiftsCubit>();
            Navigator.pop(context);
            Navigator.pop(this.context);
            cubit.performSubstitution(
              shiftId: widget.shiftId,
              originalNeighborId: widget.originalNeighbor.id,
              substituteNeighborId: candidate.neighbor.id,
              effectiveProfile: candidate.effectiveProfile,
            );
          },
        ),
      ],
    );
  }

  void _confirmEmpty(BuildContext context) {
    context.showThemedDialog(
      title: const Text('Dejar vacante'),
      content: const Text(
        'El turno operará con una persona menos. El vecino ausente mantiene su penalización y la guardia queda marcada con déficit.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Dejar vacante',
          onPressed: () {
            final cubit = this.context.read<ShiftsCubit>();
            Navigator.pop(context);
            Navigator.pop(this.context);
            cubit.performSubstitution(
              shiftId: widget.shiftId,
              originalNeighborId: widget.originalNeighbor.id,
              substituteNeighborId: null,
              effectiveProfile: OperationalProfile.support,
            );
          },
        ),
      ],
    );
  }
}

class _CandidateTile extends StatelessWidget {
  final NeighborCandidate candidate;
  final VoidCallback onAssign;

  const _CandidateTile({required this.candidate, required this.onAssign});

  @override
  Widget build(BuildContext context) {
    final neighbor = candidate.neighbor;
    final debt = neighbor.balance < 0;

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: debt ? AppColors.errorContainer : AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              _initials(neighbor.fullName),
              style: context.textTheme.bodySmall?.copyWith(
                color: debt ? AppColors.error : AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  neighbor.fullName,
                  style: context.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: AppSizes.sm,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${neighbor.balance > 0 ? '+' : ''}${neighbor.balance}',
                      style: context.design.scoreNum.copyWith(
                        color: debt
                            ? AppColors.error
                            : (neighbor.balance > 0
                                  ? AppColors.success
                                  : AppColors.onSurfaceMuted),
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      candidate.effectiveProfile.displayName,
                      style: context.textTheme.bodySmall,
                    ),
                    if (candidate.lastShiftDate != null)
                      Text(
                        'Última: ${_shortDate(candidate.lastShiftDate!)}',
                        style: context.textTheme.bodySmall,
                      )
                    else
                      Text(
                        'Sin guardias previas',
                        style: context.textTheme.bodySmall,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSizes.sm),
          AppButton.primary(label: 'Asignar', onPressed: onAssign),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  String _shortDate(DateTime date) {
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    return '${date.day} ${months[date.month - 1]}';
  }
}
