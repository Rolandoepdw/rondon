import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/presentation/cubit/base_squads_cubit.dart';
import 'package:rondon/features/neighbors/presentation/cubit/neighbors_cubit.dart';
import 'package:rondon/features/neighbors/presentation/pages/neighbor_form_page.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

class NeighborDetailPage extends StatefulWidget {
  final String neighborId;

  const NeighborDetailPage({super.key, required this.neighborId});

  @override
  State<NeighborDetailPage> createState() => _NeighborDetailPageState();
}

class _NeighborDetailPageState extends State<NeighborDetailPage> {
  @override
  void initState() {
    super.initState();
    context.read<BaseSquadsCubit>().loadBaseSquads();
    context.read<NeighborsCubit>().loadLedgerHistory(widget.neighborId);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<NeighborsCubit, NeighborsState>(
      listenWhen: (prev, curr) => prev.neighbors != curr.neighbors,
      listener: (context, state) {
        final stillExists = state.neighbors.any(
          (n) => n.id == widget.neighborId,
        );
        if (!stillExists && state.neighbors.isNotEmpty) {
          Navigator.pop(context);
        }
      },
      builder: (context, state) {
        final neighbor = state.neighbors.cast<NeighborEntity?>().firstWhere(
          (n) => n?.id == widget.neighborId,
          orElse: () => null,
        );

        if (neighbor == null) {
          return const Scaffold(
            body: Center(child: Text('Vecino no encontrado')),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('Ficha del Colaborador'),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NeighborFormPage(neighbor: neighbor),
                  ),
                ),
                tooltip: 'Editar',
              ),
              IconButton(
                icon: Icon(
                  neighbor.isActive
                      ? Icons.person_off_outlined
                      : Icons.person_add_alt_1_outlined,
                  color: neighbor.isActive ? AppColors.error : null,
                ),
                onPressed: () => _showActiveConfirmation(context, neighbor),
                tooltip: neighbor.isActive ? 'Dar de baja' : 'Reactivar',
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () async {
              context.read<NeighborsCubit>().loadNeighbors();
              context.read<NeighborsCubit>().loadLedgerHistory(
                widget.neighborId,
              );
            },
            child: ListView(
              padding: const EdgeInsets.all(AppSizes.md),
              children: [
                _buildHeroHeader(context, neighbor),
                const SizedBox(height: AppSizes.md),
                _buildStatsGrid(context, neighbor),
                const SizedBox(height: AppSizes.md),
                _buildDetailsCard(context, neighbor),
                const SizedBox(height: AppSizes.xl),
                _buildLedgerSection(context, state),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showActiveConfirmation(
    BuildContext context,
    NeighborEntity neighbor,
  ) async {
    final deactivating = neighbor.isActive;
    final futureCount = deactivating
        ? await context.read<NeighborsCubit>().countFutureAssignments(
            neighbor.id,
          )
        : 0;
    if (!context.mounted) return;

    final message = deactivating
        ? '¿Dar de baja a ${neighbor.fullName}? '
              '${futureCount == 0 ? 'No tiene turnos futuros asignados. ' : 'Se retirará de $futureCount turno(s) futuro(s) pendiente(s). '}'
              'Su historial, saldo y auditorías se conservan. '
              'Puedes reactivarlo cuando quieras.'
        : '¿Reactivar a ${neighbor.fullName}? Volverá a entrar en los '
              'repartos de guardia.';

    context.showThemedDialog(
      title: Text(deactivating ? 'Dar de baja' : 'Reactivar vecino'),
      content: Text(message),
      actions: [
        AppButton.tertiary(
          label: 'CANCELAR',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.primary(
          label: deactivating ? 'DAR DE BAJA' : 'REACTIVAR',
          onPressed: () async {
            final neighborsCubit = context.read<NeighborsCubit>();
            final shiftsCubit = context.read<ShiftsCubit>();
            Navigator.pop(context);
            await neighborsCubit.setActive(neighbor.id, !deactivating);
            await shiftsCubit.refreshAfterChange();
          },
        ),
      ],
    );
  }

  Widget _buildHeroHeader(BuildContext context, NeighborEntity neighbor) {
    final bool isActive =
        neighbor.operationalProfile == OperationalProfile.active;

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Row(
        children: [
          Stack(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.primaryContainer
                      : AppColors.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isActive ? Icons.shield : Icons.person,
                  size: 32,
                  color: isActive
                      ? AppColors.onPrimaryContainer
                      : AppColors.onSurfaceVariant,
                ),
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppColors.surfaceContainer,
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    neighbor.gender == Gender.male ? Icons.male : Icons.female,
                    size: 12,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  neighbor.fullName,
                  style: context.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(
                      Icons.phone_outlined,
                      size: 13,
                      color: AppColors.onSurfaceMuted,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      neighbor.phone ?? 'Sin teléfono registrado',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSizes.sm),
                Row(
                  children: [
                    AppBadge(
                      label: neighbor.operationalProfile.displayName,
                      type: isActive ? AppBadgeType.success : AppBadgeType.info,
                    ),
                    const SizedBox(width: AppSizes.xs),
                    AppBadge(
                      label: neighbor.isActive ? 'ACTIVO' : 'INACTIVO',
                      type: neighbor.isActive
                          ? AppBadgeType.success
                          : AppBadgeType.info,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsGrid(BuildContext context, NeighborEntity neighbor) {
    final isNegative = neighbor.balance < 0;

    return Row(
      children: [
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(AppSizes.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('BALANCE ACTUAL', style: context.design.labelCaps),
                const SizedBox(height: AppSizes.xs),
                Text(
                  '${neighbor.balance > 0 ? '+' : ''}${neighbor.balance}',
                  style: context.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: isNegative ? AppColors.error : AppColors.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: AppSizes.sm),
        Expanded(
          child: AppCard(
            padding: const EdgeInsets.all(AppSizes.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('CUADRILLA BASE', style: context.design.labelCaps),
                const SizedBox(height: AppSizes.xs),
                Text(
                  _getSquadName(neighbor),
                  style: context.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: context.colorScheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsCard(BuildContext context, NeighborEntity neighbor) {
    if (neighbor.notes == null || neighbor.notes!.isEmpty) {
      return const SizedBox.shrink();
    }

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('OBSERVACIONES', style: context.design.labelCaps),
          const SizedBox(height: AppSizes.sm),
          Text(neighbor.notes!, style: context.textTheme.bodyMedium),
        ],
      ),
    );
  }

  String _getSquadName(NeighborEntity neighbor) {
    final state = context.watch<BaseSquadsCubit>().state;
    if (state is BaseSquadsLoaded && neighbor.baseSquadId != null) {
      final squad = state.squads.cast<BaseSquadEntity?>().firstWhere(
        (s) => s?.id == neighbor.baseSquadId,
        orElse: () => null,
      );
      if (squad != null) return squad.name;
    }
    return 'Ninguna';
  }

  Widget _buildLedgerSection(BuildContext context, NeighborsState state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'HISTORIAL DE PUNTOS Y MOVIMIENTOS',
          style: context.design.labelCaps,
        ),
        const SizedBox(height: AppSizes.md),
        if (state.isLoading && state.ledgerHistory.isEmpty)
          const Center(child: CircularProgressIndicator())
        else if (state.ledgerHistory.isEmpty)
          AppCard(
            padding: const EdgeInsets.all(AppSizes.lg),
            child: Center(
              child: Column(
                children: [
                  const Icon(
                    Icons.receipt_long_outlined,
                    size: 36,
                    color: AppColors.onSurfaceMuted,
                  ),
                  const SizedBox(height: AppSizes.sm),
                  Text(
                    'Sin movimientos registrados.',
                    style: context.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceMuted,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...state.ledgerHistory.map((record) {
            final isPositive = record.delta > 0;
            return AppCard(
              margin: const EdgeInsets.only(bottom: AppSizes.xs),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSizes.md,
                vertical: AppSizes.sm,
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isPositive
                          ? AppColors.primaryContainer
                          : AppColors.errorContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isPositive ? Icons.add : Icons.remove,
                      size: 16,
                      color: isPositive ? AppColors.primary : AppColors.error,
                    ),
                  ),
                  const SizedBox(width: AppSizes.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          record.reason.displayName,
                          style: context.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat(
                            'd MMM yyyy, HH:mm',
                            'es_ES',
                          ).format(record.createdAt),
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${isPositive ? '+' : ''}${record.delta}',
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isPositive ? Colors.greenAccent : AppColors.error,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
