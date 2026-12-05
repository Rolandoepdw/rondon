import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_text_field.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/domain/entities/assignment_change.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/presentation/cubit/shift_editor_cubit.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/change_log_page.dart';
import 'package:rondon/injection_container.dart';

enum _EditorMode { menu, swapTargets, moveTargets, neighbors, preview }

class ShiftEditorSheet extends StatelessWidget {
  final ScheduledShiftEntity shift;

  const ShiftEditorSheet({super.key, required this.shift});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<ShiftEditorCubit>(),
      child: _ShiftEditorView(shift: shift),
    );
  }
}

class _ShiftEditorView extends StatefulWidget {
  final ScheduledShiftEntity shift;

  const _ShiftEditorView({required this.shift});

  @override
  State<_ShiftEditorView> createState() => _ShiftEditorViewState();
}

class _ShiftEditorViewState extends State<_ShiftEditorView> {
  final _reasonController = TextEditingController();
  final _searchController = TextEditingController();
  _EditorMode _mode = _EditorMode.menu;
  AssignmentChangeRequest? _pendingRequest;
  ShiftAssignmentEntity? _sourceAssignment;

  @override
  void dispose() {
    _reasonController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ShiftEditorCubit, ShiftEditorState>(
      listenWhen: (previous, current) => !previous.applied && current.applied,
      listener: (context, state) {
        final shiftsCubit = context.read<ShiftsCubit>();
        Navigator.pop(context);
        shiftsCubit.refreshAfterChange();
      },
      builder: (context, state) {
        return SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.88,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.lg,
                AppSizes.md,
                AppSizes.lg,
                AppSizes.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context),
                  if (state.errorMessage != null) ...[
                    const SizedBox(height: AppSizes.sm),
                    _ErrorBanner(message: state.errorMessage!),
                  ],
                  const SizedBox(height: AppSizes.md),
                  Expanded(child: _buildBody(context, state)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context) {
    final canGoBack = _mode != _EditorMode.menu;
    return Row(
      children: [
        if (canGoBack)
          IconButton(
            onPressed: _backToMenu,
            icon: const Icon(Icons.arrow_back, size: 20),
            tooltip: 'Volver',
          )
        else
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: const Icon(Icons.tune, color: AppColors.primary, size: 20),
          ),
        const SizedBox(width: AppSizes.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_title, style: context.textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(_subtitle, style: context.textTheme.bodySmall),
            ],
          ),
        ),
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close, size: 20),
          tooltip: 'Cerrar',
        ),
      ],
    );
  }

  String get _title {
    switch (_mode) {
      case _EditorMode.menu:
        return 'Ajustar turno';
      case _EditorMode.swapTargets:
        return 'Elegir intercambio';
      case _EditorMode.moveTargets:
        return 'Elegir turno destino';
      case _EditorMode.neighbors:
        return 'Asignar persona';
      case _EditorMode.preview:
        return 'Revisar cambio';
    }
  }

  String get _subtitle {
    final template = widget.shift.template;
    final date = DateFormat(
      "EEE d 'de' MMM",
      'es_ES',
    ).format(widget.shift.date);
    return '${template?.name ?? 'Turno'} · $date · '
        '${template?.startTime ?? '--:--'}–${template?.endTime ?? '--:--'}';
  }

  Widget _buildBody(BuildContext context, ShiftEditorState state) {
    switch (_mode) {
      case _EditorMode.menu:
        return _buildMenu(context, state);
      case _EditorMode.swapTargets:
        return _buildTargets(context, state, forSwap: true);
      case _EditorMode.moveTargets:
        return _buildTargets(context, state, forSwap: false);
      case _EditorMode.neighbors:
        return _buildNeighbors(context, state);
      case _EditorMode.preview:
        return _buildPreview(context, state);
    }
  }

  Widget _buildMenu(BuildContext context, ShiftEditorState state) {
    final audited = widget.shift.status == ShiftStatus.auditado;
    final assignments = widget.shift.assignments;

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSizes.xl),
      children: [
        _ShiftSummary(shift: widget.shift),
        const SizedBox(height: AppSizes.md),
        if (audited) ...[
          const _InfoCard(
            icon: Icons.lock_outline,
            color: AppColors.warning,
            title: 'Turno auditado',
            message:
                'La asistencia ya está cerrada. Reabre la auditoría para '
                'corregirla: los puntos se revierten con un asiento '
                'compensatorio y queda constancia del motivo.',
          ),
          const SizedBox(height: AppSizes.md),
          SizedBox(
            width: double.infinity,
            child: AppButton.secondary(
              label: 'Reabrir auditoría',
              icon: Icons.lock_open_outlined,
              onPressed: state.applying ? null : () => _promptReopen(context),
            ),
          ),
          const SizedBox(height: AppSizes.md),
        ] else ...[
          SizedBox(
            width: double.infinity,
            child: AppButton.primary(
              label: 'Asignar a alguien',
              icon: Icons.person_add_alt_1,
              onPressed: _openNeighbors,
            ),
          ),
          const SizedBox(height: AppSizes.md),
        ],
        if (assignments.isEmpty)
          const _InfoCard(
            icon: Icons.person_off_outlined,
            color: AppColors.onSurfaceMuted,
            title: 'Sin asignaciones',
            message: 'Usa “Asignar a alguien” para cubrir este turno.',
          )
        else
          for (final assignment in assignments) ...[
            _AssignmentEditorRow(
              assignment: assignment,
              audited: audited,
              onSwap: () => _openTargets(assignment, forSwap: true),
              onMove: () => _openTargets(assignment, forSwap: false),
              onRemove: () => _preview(
                AssignmentChangeRequest.remove(
                  shiftId: widget.shift.id,
                  neighborId: assignment.neighborId,
                ),
              ),
            ),
            const SizedBox(height: AppSizes.sm),
          ],
        const SizedBox(height: AppSizes.lg),
        const Divider(),
        Wrap(
          spacing: AppSizes.sm,
          runSpacing: AppSizes.sm,
          children: [
            AppButton.tertiary(
              label: 'Ver historial del turno',
              icon: Icons.history,
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ChangeLogPage(initialShiftId: widget.shift.id),
                ),
              ),
            ),
            if (!audited)
              AppButton.tertiary(
                label: 'Eliminar turno',
                icon: Icons.delete_outline,
                onPressed: state.applying
                    ? null
                    : () => _confirmDelete(context),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTargets(
    BuildContext context,
    ShiftEditorState state, {
    required bool forSwap,
  }) {
    if (state.loadingTargets) {
      return const Center(child: CircularProgressIndicator());
    }

    final source = _sourceAssignment;
    if (source == null) {
      return const _InfoCard(
        icon: Icons.error_outline,
        color: AppColors.error,
        title: 'Sin asignación de origen',
        message: 'Vuelve a abrir el editor del turno.',
      );
    }

    final candidates = state.targets.where((candidate) {
      if (candidate.id == widget.shift.id) return false;
      if (candidate.status == ShiftStatus.auditado) return false;
      if (forSwap) {
        return candidate.assignments.any(
          (assignment) =>
              assignment.attendanceStatus == AttendanceStatus.pendiente &&
              !assignment.isSubstitute &&
              assignment.neighborId != source.neighborId,
        );
      }
      return candidate.currentCount < (candidate.template?.targetQuota ?? 0);
    }).toList()..sort((a, b) => a.date.compareTo(b.date));

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSizes.xl),
      children: [
        _InfoCard(
          icon: forSwap ? Icons.swap_horiz : Icons.drive_file_move_outline,
          color: AppColors.primary,
          title: forSwap
              ? 'Intercambiar a ${source.neighbor?.fullName ?? 'la persona'}'
              : 'Mover a ${source.neighbor?.fullName ?? 'la persona'}',
          message: forSwap
              ? 'Elige la asignación del otro turno. Ambos cambiarán de fecha.'
              : 'Elige un turno con vacante. La persona saldrá del turno actual.',
        ),
        const SizedBox(height: AppSizes.md),
        if (candidates.isEmpty)
          const _InfoCard(
            icon: Icons.search_off,
            color: AppColors.onSurfaceMuted,
            title: 'Sin turnos compatibles',
            message: 'No hay turnos disponibles en la ventana de ±60 días.',
          )
        else
          for (final candidate in candidates) ...[
            _TargetShiftCard(
              shift: candidate,
              forSwap: forSwap,
              source: source,
              onSelectAssignment: (targetAssignment) => _preview(
                AssignmentChangeRequest.swap(
                  shiftId: widget.shift.id,
                  neighborId: source.neighborId,
                  targetShiftId: candidate.id,
                  targetNeighborId: targetAssignment.neighborId,
                ),
              ),
              onSelectShift: () => _preview(
                AssignmentChangeRequest.move(
                  shiftId: widget.shift.id,
                  neighborId: source.neighborId,
                  targetShiftId: candidate.id,
                ),
              ),
            ),
            const SizedBox(height: AppSizes.sm),
          ],
      ],
    );
  }

  Widget _buildNeighbors(BuildContext context, ShiftEditorState state) {
    if (state.loadingNeighbors) {
      return const Center(child: CircularProgressIndicator());
    }

    final assignedIds = widget.shift.assignments
        .map((a) => a.neighborId)
        .toSet();
    final query = _searchController.text.trim().toLowerCase();
    final neighbors = state.neighbors
        .where((neighbor) => !assignedIds.contains(neighbor.id))
        .where(
          (neighbor) =>
              query.isEmpty || neighbor.fullName.toLowerCase().contains(query),
        )
        .toList();

    return Column(
      children: [
        AppTextField(
          label: 'Buscar persona',
          hint: 'Nombre',
          prefixIcon: Icons.search,
          controller: _searchController,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: AppSizes.md),
        Expanded(
          child: neighbors.isEmpty
              ? const _InfoCard(
                  icon: Icons.person_search_outlined,
                  color: AppColors.onSurfaceMuted,
                  title: 'Sin personas disponibles',
                  message: 'Todas las personas activas ya están en este turno o no existen.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: AppSizes.xl),
                  itemCount: neighbors.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSizes.sm),
                  itemBuilder: (context, index) {
                    final neighbor = neighbors[index];
                    return _NeighborCandidateRow(
                      neighbor: neighbor,
                      onTap: () => _preview(
                        AssignmentChangeRequest.add(
                          shiftId: widget.shift.id,
                          neighborId: neighbor.id,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPreview(BuildContext context, ShiftEditorState state) {
    if (state.evaluating) {
      return const Center(child: CircularProgressIndicator());
    }
    final evaluation = state.evaluation;
    final request = _pendingRequest;
    if (evaluation == null || request == null) {
      return const _InfoCard(
        icon: Icons.info_outline,
        color: AppColors.onSurfaceMuted,
        title: 'Sin vista previa',
        message: 'Vuelve a elegir el cambio.',
      );
    }

    final hard = evaluation.hardViolations;
    final soft = evaluation.softViolations;
    final clean = evaluation.violations.isEmpty;

    return ListView(
      padding: const EdgeInsets.only(bottom: AppSizes.xl),
      children: [
        _PreviewSummary(
          request: request,
          shift: widget.shift,
          targets: state.targets,
          neighbors: state.neighbors,
        ),
        const SizedBox(height: AppSizes.md),
        if (clean)
          const _InfoCard(
            icon: Icons.check_circle_outline,
            color: AppColors.success,
            title: 'Sin conflictos',
            message:
                'El cambio cumple las reglas duras y las políticas del turno.',
          )
        else if (hard.isNotEmpty)
          _ViolationCard(
            title: 'No se puede aplicar',
            color: AppColors.error,
            violations: hard,
          )
        else
          _ViolationCard(
            title: 'Requiere una excepción',
            color: AppColors.warning,
            violations: soft,
          ),
        if (soft.isNotEmpty) ...[
          const SizedBox(height: AppSizes.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Motivo de la excepción',
                  style: context.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Obligatorio para dejar constancia en el historial de cambios.',
                  style: context.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSizes.sm),
                TextField(
                  controller: _reasonController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText: 'Ej: el vecino avisó que no puede el día 15...',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSizes.md),
        Row(
          children: [
            AppButton.tertiary(label: 'Volver', onPressed: _backToMenu),
            const Spacer(),
            if (hard.isEmpty)
              AppButton.primary(
                label: soft.isEmpty ? 'Aplicar' : 'Aplicar con excepción',
                icon: Icons.check,
                isLoading: state.applying,
                onPressed:
                    soft.isNotEmpty && _reasonController.text.trim().isEmpty
                    ? null
                    : () => _apply(request, soft.isNotEmpty),
              ),
          ],
        ),
      ],
    );
  }

  Future<void> _promptReopen(BuildContext context) async {
    final controller = TextEditingController();
    await context.showThemedDialog(
      title: const Text('Reabrir auditoría'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Los puntos de esta noche se revertirán con un asiento '
            'compensatorio. Después podrás auditar la asistencia otra vez.',
            style: context.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSizes.md),
          TextField(
            controller: controller,
            minLines: 2,
            maxLines: 4,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Motivo de la reapertura',
              hintText: 'Ej: se marcó una falta por error...',
            ),
          ),
        ],
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Reabrir',
          onPressed: () {
            final reason = controller.text.trim();
            if (reason.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Escribe el motivo de la reapertura.'),
                ),
              );
              return;
            }
            Navigator.pop(context);
            context.read<ShiftEditorCubit>().reopenAudit(
              widget.shift.id,
              reason,
            );
          },
        ),
      ],
    );
    controller.dispose();
  }

  void _confirmDelete(BuildContext context) {
    context.showThemedDialog(
      title: const Text('Eliminar turno'),
      content: Text(
        'Se eliminará el turno del '
        '${DateFormat("d 'de' MMMM", 'es_ES').format(widget.shift.date)} y '
        'sus asignaciones. Los turnos auditados o con movimientos de puntos '
        'no se pueden eliminar.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.danger(
          label: 'Eliminar',
          onPressed: () {
            Navigator.pop(context);
            context.read<ShiftEditorCubit>().deleteShift(
              widget.shift.id,
              reason: 'Eliminación manual desde el editor',
            );
          },
        ),
      ],
    );
  }

  void _openTargets(ShiftAssignmentEntity assignment, {required bool forSwap}) {
    setState(() {
      _sourceAssignment = assignment;
      _mode = forSwap ? _EditorMode.swapTargets : _EditorMode.moveTargets;
    });
    context.read<ShiftEditorCubit>().resetPreview();
    context.read<ShiftEditorCubit>().loadTargets(
      DateTime(
        widget.shift.date.year,
        widget.shift.date.month,
        widget.shift.date.day - 60,
      ),
      DateTime(
        widget.shift.date.year,
        widget.shift.date.month,
        widget.shift.date.day + 60,
      ),
    );
  }

  void _openNeighbors() {
    setState(() => _mode = _EditorMode.neighbors);
    context.read<ShiftEditorCubit>().resetPreview();
    context.read<ShiftEditorCubit>().loadNeighbors();
  }

  void _preview(AssignmentChangeRequest request) {
    setState(() {
      _pendingRequest = request;
      _mode = _EditorMode.preview;
      _reasonController.clear();
    });
    context.read<ShiftEditorCubit>().evaluate(request);
  }

  void _apply(AssignmentChangeRequest request, bool override) {
    final appliedRequest = request.copyWith(
      allowOverride: override,
      reason: override ? _reasonController.text.trim() : null,
    );
    context.read<ShiftEditorCubit>().apply(appliedRequest);
  }

  void _backToMenu() {
    setState(() {
      _mode = _EditorMode.menu;
      _pendingRequest = null;
      _sourceAssignment = null;
    });
    _reasonController.clear();
    context.read<ShiftEditorCubit>().resetPreview();
  }
}

class _ShiftSummary extends StatelessWidget {
  final ScheduledShiftEntity shift;

  const _ShiftSummary({required this.shift});

  @override
  Widget build(BuildContext context) {
    final template = shift.template;
    final deficit = shift.isCoverageDeficit;
    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Row(
        children: [
          Container(
            width: 62,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: deficit ? AppColors.errorContainer : AppColors.primarySoft,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  template?.startTime ?? '--:--',
                  style: context.textTheme.titleMedium?.copyWith(
                    color: deficit ? AppColors.error : AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  template?.endTime ?? '--:--',
                  style: context.textTheme.bodySmall?.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSizes.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  template?.name ?? 'Turno',
                  style: context.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  '${shift.currentCount}/${template?.targetQuota ?? 0} puestos · '
                  '${shift.activeProfilesCount} activos',
                  style: context.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          AppBadge(
            label: deficit ? 'Déficit' : shift.status.displayName,
            type: deficit ? AppBadgeType.error : AppBadgeType.info,
          ),
        ],
      ),
    );
  }
}

class _AssignmentEditorRow extends StatelessWidget {
  final ShiftAssignmentEntity assignment;
  final bool audited;
  final VoidCallback onSwap;
  final VoidCallback onMove;
  final VoidCallback onRemove;

  const _AssignmentEditorRow({
    required this.assignment,
    required this.audited,
    required this.onSwap,
    required this.onMove,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final neighbor = assignment.neighbor;
    final pending = assignment.attendanceStatus == AttendanceStatus.pendiente;
    final substitute = assignment.isSubstitute;
    final canEdit = !audited && pending && !substitute;

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pending
                      ? AppColors.primarySoft
                      : AppColors.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _initials(neighbor?.fullName ?? '?'),
                  style: context.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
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
                      neighbor?.fullName ?? 'Sin asignar',
                      style: context.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Wrap(
                      spacing: AppSizes.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          substitute ? 'Refuerzo' : 'Titular',
                          style: context.textTheme.bodySmall,
                        ),
                        Text(
                          assignment.effectiveOperationalProfile.displayName,
                          style: context.textTheme.bodySmall,
                        ),
                        Text(
                          assignment.attendanceStatus.displayName,
                          style: context.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppBadge(
                label: substitute ? 'Refuerzo' : 'Titular',
                type: substitute ? AppBadgeType.warning : AppBadgeType.info,
              ),
            ],
          ),
          if (!canEdit) ...[
            const SizedBox(height: AppSizes.xs),
            Text(
              audited
                  ? 'Turno auditado: solo lectura.'
                  : substitute
                  ? 'Regulariza la sustitución antes de mover o intercambiar.'
                  : 'La asignación ya tiene asistencia registrada.',
              style: context.textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceMuted,
              ),
            ),
          ] else ...[
            const SizedBox(height: AppSizes.sm),
            Wrap(
              spacing: AppSizes.xs,
              runSpacing: AppSizes.xs,
              children: [
                AppButton.tertiary(
                  label: 'Intercambiar',
                  icon: Icons.swap_horiz,
                  onPressed: onSwap,
                ),
                AppButton.tertiary(
                  label: 'Mover',
                  icon: Icons.drive_file_move_outline,
                  onPressed: onMove,
                ),
                AppButton.tertiary(
                  label: 'Quitar',
                  icon: Icons.person_remove_outlined,
                  onPressed: onRemove,
                ),
              ],
            ),
          ],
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
}

class _TargetShiftCard extends StatelessWidget {
  final ScheduledShiftEntity shift;
  final bool forSwap;
  final ShiftAssignmentEntity source;
  final ValueChanged<ShiftAssignmentEntity> onSelectAssignment;
  final VoidCallback onSelectShift;

  const _TargetShiftCard({
    required this.shift,
    required this.forSwap,
    required this.source,
    required this.onSelectAssignment,
    required this.onSelectShift,
  });

  @override
  Widget build(BuildContext context) {
    final template = shift.template;
    final date = DateFormat("EEE d 'de' MMM", 'es_ES').format(shift.date);
    final assignments = shift.assignments
        .where(
          (assignment) =>
              assignment.attendanceStatus == AttendanceStatus.pendiente &&
              !assignment.isSubstitute &&
              assignment.neighborId != source.neighborId,
        )
        .toList();

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$date · ${template?.name ?? 'Turno'}',
                      style: context.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${template?.startTime ?? '--:--'}–${template?.endTime ?? '--:--'} · '
                      '${shift.currentCount}/${template?.targetQuota ?? 0} puestos',
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (!forSwap)
                AppButton.tertiary(
                  label: 'Mover aquí',
                  onPressed: onSelectShift,
                ),
            ],
          ),
          if (forSwap) ...[
            const SizedBox(height: AppSizes.sm),
            if (assignments.isEmpty)
              Text(
                'Sin titulares disponibles',
                style: context.textTheme.bodySmall,
              )
            else
              Wrap(
                spacing: AppSizes.sm,
                runSpacing: AppSizes.sm,
                children: assignments.map((assignment) {
                  return AppButton.secondary(
                    label: assignment.neighbor?.fullName ?? 'Vecino',
                    icon: Icons.swap_horiz,
                    onPressed: () => onSelectAssignment(assignment),
                  );
                }).toList(),
              ),
          ],
        ],
      ),
    );
  }
}

class _NeighborCandidateRow extends StatelessWidget {
  final NeighborEntity neighbor;
  final VoidCallback onTap;

  const _NeighborCandidateRow({required this.neighbor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final debt = neighbor.balance < 0;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSizes.md),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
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
                Text(
                  '${neighbor.operationalProfile.displayName} · '
                  '${neighbor.gender.displayName}',
                  style: context.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Text(
            '${neighbor.balance > 0 ? '+' : ''}${neighbor.balance}',
            style: context.design.scoreNum.copyWith(
              color: debt
                  ? AppColors.error
                  : (neighbor.balance > 0
                        ? AppColors.success
                        : AppColors.onSurfaceMuted),
              fontSize: 15,
            ),
          ),
          const SizedBox(width: AppSizes.sm),
          const Icon(
            Icons.chevron_right,
            size: 18,
            color: AppColors.onSurfaceMuted,
          ),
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
}

class _PreviewSummary extends StatelessWidget {
  final AssignmentChangeRequest request;
  final ScheduledShiftEntity shift;
  final List<ScheduledShiftEntity> targets;
  final List<NeighborEntity> neighbors;

  const _PreviewSummary({
    required this.request,
    required this.shift,
    required this.targets,
    required this.neighbors,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_headline, style: context.textTheme.titleMedium),
          const SizedBox(height: AppSizes.xs),
          Text(_detail, style: context.textTheme.bodySmall),
        ],
      ),
    );
  }

  String get _headline {
    switch (request.type) {
      case AssignmentChangeType.add:
        return 'Asignar a ${_neighborName(request.neighborId)}';
      case AssignmentChangeType.remove:
        return 'Quitar a ${_neighborName(request.neighborId)}';
      case AssignmentChangeType.move:
        return 'Mover a ${_neighborName(request.neighborId)}';
      case AssignmentChangeType.swap:
        return 'Intercambiar a ${_neighborName(request.neighborId)}';
    }
  }

  String get _detail {
    switch (request.type) {
      case AssignmentChangeType.add:
        return 'Entra en ${_shiftName(request.shiftId)}.';
      case AssignmentChangeType.remove:
        return 'Sale de ${_shiftName(request.shiftId)}. El turno quedará con déficit si no se cubre.';
      case AssignmentChangeType.move:
        return 'Sale de ${_shiftName(request.shiftId)} y entra en ${_shiftName(request.targetShiftId)}.';
      case AssignmentChangeType.swap:
        return '${_neighborName(request.neighborId)} pasa a ${_shiftName(request.targetShiftId)} '
            'y ${_neighborName(request.targetNeighborId)} pasa a ${_shiftName(request.shiftId)}.';
    }
  }

  String _neighborName(String? id) {
    if (id == null) return 'la persona';
    for (final assignment in shift.assignments) {
      if (assignment.neighborId == id) {
        return assignment.neighbor?.fullName ?? 'la persona';
      }
    }
    for (final neighbor in neighbors) {
      if (neighbor.id == id) return neighbor.fullName;
    }
    for (final target in targets) {
      for (final assignment in target.assignments) {
        if (assignment.neighborId == id) {
          return assignment.neighbor?.fullName ?? 'la persona';
        }
      }
    }
    return 'la persona';
  }

  String _shiftName(String? id) {
    if (id == null) return 'el turno';
    if (id == shift.id) {
      return shift.template?.name ?? 'el turno actual';
    }
    for (final target in targets) {
      if (target.id == id) {
        final date = DateFormat("d MMM", 'es_ES').format(target.date);
        return '${target.template?.name ?? 'Turno'} ($date)';
      }
    }
    return 'el turno';
  }
}

class _ViolationCard extends StatelessWidget {
  final String title;
  final Color color;
  final List<RuleViolation> violations;

  const _ViolationCard({
    required this.title,
    required this.color,
    required this.violations,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: color.withValues(alpha: 0.08),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                color == AppColors.error
                    ? Icons.block
                    : Icons.warning_amber_rounded,
                color: color,
                size: 20,
              ),
              const SizedBox(width: AppSizes.sm),
              Text(
                title,
                style: context.textTheme.titleMedium?.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.sm),
          for (final violation in violations)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSizes.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: context.textTheme.bodySmall?.copyWith(color: color),
                  ),
                  Expanded(
                    child: Text(
                      violation.message,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;

  const _InfoCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: color.withValues(alpha: 0.07),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSizes.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(message, style: context.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSizes.sm),
      decoration: BoxDecoration(
        color: AppColors.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
      ),
      child: Text(
        message,
        style: context.textTheme.bodySmall?.copyWith(
          color: AppColors.onErrorContainer,
        ),
      ),
    );
  }
}
