import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_empty_state.dart';
import 'package:rondon/core/widgets/app_neighbor_tile.dart';
import 'package:rondon/core/widgets/app_page_header.dart';
import 'package:rondon/core/widgets/app_text_field.dart';
import 'package:rondon/features/neighbors/domain/entities/base_squad.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/presentation/cubit/base_squads_cubit.dart';
import 'package:rondon/features/neighbors/presentation/cubit/neighbors_cubit.dart';
import 'package:rondon/features/neighbors/presentation/pages/base_squad_form_page.dart';
import 'package:rondon/features/neighbors/presentation/pages/neighbor_detail_page.dart';
import 'package:rondon/features/neighbors/presentation/pages/neighbor_form_page.dart';
import 'package:rondon/features/settings/presentation/pages/shift_templates_page.dart';
import 'package:rondon/features/shifts/presentation/cubit/shift_templates_cubit.dart';

class NeighborsPage extends StatefulWidget {
  const NeighborsPage({super.key});

  @override
  State<NeighborsPage> createState() => _NeighborsPageState();
}

class _NeighborsPageState extends State<NeighborsPage> {
  @override
  void initState() {
    super.initState();
    context.read<NeighborsCubit>().loadNeighbors();
    context.read<BaseSquadsCubit>().loadBaseSquads();
    context.read<ShiftTemplatesCubit>().loadShiftTemplates();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppSizes.contentMaxWidth,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.lg,
                      AppSizes.lg,
                      AppSizes.lg,
                      AppSizes.md,
                    ),
                    child: AppPageHeader(
                      compact: true,
                      eyebrow: 'Directorio',
                      title: 'Comunidad',
                      subtitle: 'Vecinos, cuadrillas y plantillas que sostienen la guardia.',
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: AppSizes.lg),
                    child: TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [
                        Tab(text: 'Vecinos'),
                        Tab(text: 'Cuadrillas'),
                        Tab(text: 'Plantillas'),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSizes.sm),
                  const Expanded(
                    child: TabBarView(
                      children: [
                        _NeighborsListTab(),
                        _BaseSquadsListTab(),
                        ShiftTemplatesPage(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _NeighborFilter { all, active, debt, credit }

class _NeighborsListTab extends StatefulWidget {
  const _NeighborsListTab();

  @override
  State<_NeighborsListTab> createState() => _NeighborsListTabState();
}

class _NeighborsListTabState extends State<_NeighborsListTab> {
  final _searchController = TextEditingController();
  _NeighborFilter _filter = _NeighborFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<NeighborsCubit, NeighborsState>(
      listenWhen: (previous, current) =>
          previous.errorMessage != current.errorMessage,
      listener: (context, state) {
        if (state.errorMessage == null) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(state.errorMessage!)));
      },
      child: BlocBuilder<NeighborsCubit, NeighborsState>(
        builder: (context, state) {
          if (state.isLoading && state.neighbors.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          final filtered = _applyFilter(state.neighbors);
          final activeCount = state.neighbors.where((n) => n.isActive).length;
          final debtCount = state.neighbors.where((n) => n.balance < 0).length;
          final creditCount = state.neighbors
              .where((n) => n.balance > 0)
              .length;

          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.lg,
                    AppSizes.sm,
                    AppSizes.lg,
                    AppSizes.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppTextField(
                        label: 'Buscar vecino',
                        hint: 'Nombre o teléfono',
                        prefixIcon: Icons.search,
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: AppSizes.sm),
                      Wrap(
                        spacing: AppSizes.sm,
                        runSpacing: AppSizes.xs,
                        children: [
                          _FilterChip(
                            label: 'Todos',
                            count: state.neighbors.length,
                            selected: _filter == _NeighborFilter.all,
                            onTap: () =>
                                setState(() => _filter = _NeighborFilter.all),
                          ),
                          _FilterChip(
                            label: 'Activos',
                            count: activeCount,
                            selected: _filter == _NeighborFilter.active,
                            onTap: () => setState(
                              () => _filter = _NeighborFilter.active,
                            ),
                          ),
                          _FilterChip(
                            label: 'Con deuda',
                            count: debtCount,
                            selected: _filter == _NeighborFilter.debt,
                            onTap: () =>
                                setState(() => _filter = _NeighborFilter.debt),
                            color: AppColors.error,
                          ),
                          _FilterChip(
                            label: 'Con crédito',
                            count: creditCount,
                            selected: _filter == _NeighborFilter.credit,
                            onTap: () => setState(
                              () => _filter = _NeighborFilter.credit,
                            ),
                            color: AppColors.success,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? AppEmptyState(
                          icon: Icons.people_outline,
                          title: state.neighbors.isEmpty
                              ? 'Aún no hay vecinos'
                              : 'Sin resultados',
                          description: state.neighbors.isEmpty
                              ? 'Agrega a la primera persona que participa en las guardias.'
                              : 'Prueba con otro nombre o cambia el filtro.',
                          action: state.neighbors.isEmpty
                              ? AppButton.primary(
                                  label: 'Agregar vecino',
                                  icon: Icons.person_add_alt_1,
                                  onPressed: () => _openForm(context),
                                )
                              : null,
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSizes.lg,
                            0,
                            AppSizes.lg,
                            AppSizes.xxl,
                          ),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSizes.sm),
                          itemBuilder: (context, index) {
                            final neighbor = filtered[index];
                            return AppNeighborTile(
                              neighbor: neighbor,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => NeighborDetailPage(
                                    neighborId: neighbor.id,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            floatingActionButton: state.neighbors.isEmpty
                ? null
                : FloatingActionButton(
                    onPressed: () => _openForm(context),
                    tooltip: 'Agregar vecino',
                    child: const Icon(Icons.person_add_alt_1),
                  ),
          );
        },
      ),
    );
  }

  List<NeighborEntity> _applyFilter(List<NeighborEntity> neighbors) {
    final query = _searchController.text.trim().toLowerCase();
    return neighbors.where((neighbor) {
      final matchesQuery =
          query.isEmpty ||
          neighbor.fullName.toLowerCase().contains(query) ||
          (neighbor.phone?.toLowerCase().contains(query) ?? false);
      if (!matchesQuery) return false;
      switch (_filter) {
        case _NeighborFilter.all:
          return true;
        case _NeighborFilter.active:
          return neighbor.isActive;
        case _NeighborFilter.debt:
          return neighbor.balance < 0;
        case _NeighborFilter.credit:
          return neighbor.balance > 0;
      }
    }).toList();
  }

  void _openForm(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NeighborFormPage()),
    );
  }
}

class _BaseSquadsListTab extends StatelessWidget {
  const _BaseSquadsListTab();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BaseSquadsCubit, BaseSquadsState>(
      builder: (context, state) {
        if (state is BaseSquadsLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is BaseSquadsError) {
          return AppEmptyState(
            icon: Icons.error_outline,
            title: 'No se pudieron cargar las cuadrillas',
            description: state.message,
            action: AppButton.primary(
              label: 'Reintentar',
              onPressed: () => context.read<BaseSquadsCubit>().loadBaseSquads(),
            ),
          );
        }

        if (state is BaseSquadsLoaded) {
          final squads = state.squads;
          final isEmpty = squads.isEmpty;

          return Scaffold(
            backgroundColor: Colors.transparent,
            body: isEmpty
                ? AppEmptyState(
                    icon: Icons.groups_2_outlined,
                    title: 'Aún no hay cuadrillas',
                    description: 'Organiza afinidades en grupos para que la rotación respete a las familias y amigos.',
                    action: AppButton.primary(
                      label: 'Crear cuadrilla',
                      icon: Icons.group_add,
                      onPressed: () => _openForm(context),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.lg,
                      AppSizes.sm,
                      AppSizes.lg,
                      AppSizes.xxl,
                    ),
                    itemCount: squads.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: AppSizes.sm),
                    itemBuilder: (context, index) {
                      final squad = squads[index];
                      return _SquadCard(squad: squad);
                    },
                  ),
            floatingActionButton: isEmpty
                ? null
                : FloatingActionButton(
                    onPressed: () => _openForm(context),
                    tooltip: 'Crear cuadrilla',
                    child: const Icon(Icons.group_add),
                  ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  void _openForm(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BaseSquadFormPage()),
    );
  }
}

class _SquadCard extends StatelessWidget {
  final BaseSquadEntity squad;

  const _SquadCard({required this.squad});

  @override
  Widget build(BuildContext context) {
    final templateState = context.watch<ShiftTemplatesCubit>().state;
    String? templateName;
    if (templateState is ShiftTemplatesLoaded &&
        squad.shiftTemplateId != null) {
      for (final template in templateState.templates) {
        if (template.id == squad.shiftTemplateId) {
          templateName = template.name;
          break;
        }
      }
    }

    return AppCard(
      padding: EdgeInsets.zero,
      child: ExpansionTile(
        shape: const RoundedRectangleBorder(side: BorderSide.none),
        collapsedShape: const RoundedRectangleBorder(side: BorderSide.none),
        tilePadding: const EdgeInsets.symmetric(
          horizontal: AppSizes.md,
          vertical: 2,
        ),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSizes.md,
          0,
          AppSizes.md,
          AppSizes.md,
        ),
        title: Text(squad.name, style: context.textTheme.titleMedium),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: AppSizes.sm,
            runSpacing: AppSizes.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${squad.members.length} integrantes',
                style: context.textTheme.bodySmall,
              ),
              if (templateName != null)
                AppBadge(label: templateName, type: AppBadgeType.info)
              else
                const AppBadge(
                  label: 'Rotación general',
                  type: AppBadgeType.warning,
                ),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 19),
              tooltip: 'Editar cuadrilla',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BaseSquadFormPage(squad: squad),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(
                Icons.delete_outline,
                size: 19,
                color: AppColors.error,
              ),
              tooltip: 'Eliminar cuadrilla',
              onPressed: () => _confirmDelete(context),
            ),
          ],
        ),
        children: [
          if (squad.members.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
              child: Text(
                'Sin integrantes asignados.',
                style: context.textTheme.bodySmall,
              ),
            )
          else
            Wrap(
              spacing: AppSizes.sm,
              runSpacing: AppSizes.sm,
              children: squad.members.map((member) {
                return Material(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                  child: InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            NeighborDetailPage(neighborId: member.id),
                      ),
                    ),
                    borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, AppSizes.sm, 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 13,
                            backgroundColor:
                                member.operationalProfile ==
                                    OperationalProfile.active
                                ? AppColors.primarySoft
                                : AppColors.surfaceContainerHighest,
                            child: Icon(
                              member.gender == Gender.female
                                  ? Icons.female
                                  : Icons.male,
                              size: 12,
                              color:
                                  member.operationalProfile ==
                                      OperationalProfile.active
                                  ? AppColors.primary
                                  : AppColors.onSurfaceMuted,
                            ),
                          ),
                          const SizedBox(width: AppSizes.xs),
                          Text(
                            member.fullName,
                            style: context.textTheme.bodySmall?.copyWith(
                              color: AppColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context) {
    context.showThemedDialog(
      title: const Text('Eliminar cuadrilla'),
      content: Text(
        'La cuadrilla "${squad.name}" se eliminará. Sus integrantes seguirán en la comunidad y pasarán a rotación general.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Eliminar',
          onPressed: () {
            context.read<BaseSquadsCubit>().removeBaseSquad(squad.id);
            Navigator.pop(context);
          },
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;

  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.primary;
    return Material(
      color: selected
          ? tint.withValues(alpha: 0.14)
          : AppColors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppSizes.radiusFull),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSizes.sm + 2,
            vertical: AppSizes.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSizes.radiusFull),
            border: Border.all(
              color: selected
                  ? tint.withValues(alpha: 0.5)
                  : AppColors.outlineSoft,
            ),
          ),
          child: Text(
            '$label · $count',
            style: context.textTheme.labelSmall?.copyWith(
              color: selected ? tint : AppColors.onSurfaceVariant,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
