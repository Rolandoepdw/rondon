import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';

class AuditShiftPage extends StatefulWidget {
  final ScheduledShiftEntity shift;

  const AuditShiftPage({super.key, required this.shift});

  @override
  State<AuditShiftPage> createState() => _AuditShiftPageState();
}

class _AuditShiftPageState extends State<AuditShiftPage> {
  late Map<String, AttendanceStatus> _attendanceMap;
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _attendanceMap = {
      for (final assignment in widget.shift.assignments)
        assignment.neighborId: assignment.attendanceStatus,
    };
    _notesController.text = widget.shift.notes ?? '';
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shift = widget.shift;
    final dateStr = DateFormat("EEEE d 'de' MMMM", 'es_ES').format(shift.date);
    final present = _attendanceMap.values
        .where((status) => status == AttendanceStatus.presente)
        .length;
    final absent = _attendanceMap.values
        .where((status) => status == AttendanceStatus.falta)
        .length;
    final pending = _attendanceMap.values
        .where((status) => status == AttendanceStatus.pendiente)
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('Auditar guardia')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.lg,
                      AppSizes.sm,
                      AppSizes.lg,
                      AppSizes.lg,
                    ),
                    children: [
                      _buildHeader(context, shift, dateStr, present, absent),
                      const SizedBox(height: AppSizes.lg),
                      ...shift.assignments.map(
                        (assignment) => _buildAssignment(context, assignment),
                      ),
                      if (shift.assignments.isEmpty)
                        AppCard(
                          child: Text(
                            'Este turno no tiene personas asignadas. No hay asistencia que registrar.',
                            style: context.textTheme.bodySmall,
                          ),
                        ),
                      const SizedBox(height: AppSizes.md),
                      AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notas de la noche',
                              style: context.textTheme.titleMedium,
                            ),
                            const SizedBox(height: AppSizes.xs),
                            Text(
                              'Novedades, incidentes o comentarios para el acta.',
                              style: context.textTheme.bodySmall,
                            ),
                            const SizedBox(height: AppSizes.sm),
                            TextField(
                              controller: _notesController,
                              style: context.textTheme.bodyLarge,
                              minLines: 3,
                              maxLines: 5,
                              decoration: const InputDecoration(
                                hintText: 'Ej: noche tranquila, se reportó una puerta abierta...',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                _buildFooter(context, present, absent, pending),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ScheduledShiftEntity shift,
    String dateStr,
    int present,
    int absent,
  ) {
    final template = shift.template;
    final deficit = shift.isCoverageDeficit;

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.lg),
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
                      template?.name ?? 'Turno',
                      style: context.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_capitalize(dateStr)} · ${template?.startTime ?? '--:--'} – ${template?.endTime ?? '--:--'}',
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              AppBadge(
                label: deficit
                    ? 'Déficit'
                    : shift.displayStatus(DateTime.now()),
                type: deficit ? AppBadgeType.error : AppBadgeType.info,
              ),
            ],
          ),
          const SizedBox(height: AppSizes.lg),
          Row(
            children: [
              _AuditFact(
                value: '$present',
                label: 'presentes',
                color: AppColors.success,
              ),
              const SizedBox(width: AppSizes.xl),
              _AuditFact(
                value: '$absent',
                label: 'faltas',
                color: absent > 0 ? AppColors.error : AppColors.onSurfaceMuted,
              ),
              const Spacer(),
              Text(
                '${shift.currentCount}/${template?.targetQuota ?? 0} puestos',
                style: context.textTheme.bodySmall,
              ),
            ],
          ),
          if (deficit) ...[
            const SizedBox(height: AppSizes.md),
            Container(
              padding: const EdgeInsets.all(AppSizes.sm),
              decoration: BoxDecoration(
                color: AppColors.errorContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                border: Border.all(
                  color: AppColors.error.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.error,
                    size: 18,
                  ),
                  const SizedBox(width: AppSizes.sm),
                  Expanded(
                    child: Text(
                      'Esta noche no se cubre el cupo completo. La auditoría registrará las faltas y los puntos.',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: AppColors.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAssignment(
    BuildContext context,
    ShiftAssignmentEntity assignment,
  ) {
    final neighbor = assignment.neighbor;
    final status = _attendanceMap[neighbor?.id] ?? AttendanceStatus.pendiente;
    final impact = _calculateImpact(assignment, status);
    final name = neighbor?.fullName ?? 'Desconocido';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSizes.sm),
      child: AppCard(
        padding: const EdgeInsets.all(AppSizes.md),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: assignment.attendanceStatus == AttendanceStatus.falta
                        ? AppColors.surfaceContainerHighest
                        : AppColors.primarySoft,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    _initials(name),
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
                      Text(name, style: context.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: AppSizes.sm,
                        children: [
                          Text(
                            assignment.isSubstitute ? 'Refuerzo' : 'Titular',
                            style: context.textTheme.bodySmall,
                          ),
                          Text(
                            assignment.effectiveOperationalProfile.displayName,
                            style: context.textTheme.bodySmall,
                          ),
                          Text(
                            'Balance ${neighbor?.balance ?? 0}',
                            style: context.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (impact != 0) _ImpactBadge(impact: impact),
              ],
            ),
            const SizedBox(height: AppSizes.md),
            Row(
              children: [
                _AttendanceButton(
                  label: 'Presente',
                  icon: Icons.check_rounded,
                  isSelected: status == AttendanceStatus.presente,
                  activeColor: AppColors.success,
                  onTap: () => setState(
                    () => _attendanceMap[neighbor!.id] =
                        AttendanceStatus.presente,
                  ),
                ),
                const SizedBox(width: AppSizes.sm),
                _AttendanceButton(
                  label: 'Falta',
                  icon: Icons.close_rounded,
                  isSelected: status == AttendanceStatus.falta,
                  activeColor: AppColors.error,
                  onTap: () => setState(
                    () => _attendanceMap[neighbor!.id] = AttendanceStatus.falta,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    int present,
    int absent,
    int pending,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSizes.lg,
        AppSizes.md,
        AppSizes.lg,
        AppSizes.lg,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        border: Border(top: BorderSide(color: AppColors.outlineSoft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              pending > 0
                  ? '$pending sin decidir. Marca presente o falta para cada persona.'
                  : 'Se cerrará con $present ${present == 1 ? 'presencia' : 'presencias'} y $absent ${absent == 1 ? 'falta' : 'faltas'}.',
              style: context.textTheme.bodySmall?.copyWith(
                color: pending > 0 ? AppColors.warning : null,
              ),
            ),
          ),
          const SizedBox(width: AppSizes.md),
          AppButton.primary(
            label: 'Guardar auditoría',
            icon: Icons.fact_check_outlined,
            onPressed: pending > 0 ? null : () => _confirmAudit(context),
          ),
        ],
      ),
    );
  }

  int _calculateImpact(
    ShiftAssignmentEntity assignment,
    AttendanceStatus status,
  ) {
    if (status == AttendanceStatus.pendiente) return 0;
    if (status == AttendanceStatus.presente) {
      return assignment.isSubstitute && !assignment.balanceImpacted ? 1 : 0;
    }
    if (assignment.balanceImpacted) return 0;
    return -1;
  }

  void _confirmAudit(BuildContext context) {
    context.showThemedDialog(
      title: const Text('Cerrar la auditoría'),
      content: const Text(
        'Se actualizarán los balances de todas las personas del turno. '
        'Si hace falta corregirla después, podrás reabrir la auditoría desde '
        '“Ajustar” y los puntos se revertirán con un asiento compensatorio.',
      ),
      actions: [
        AppButton.tertiary(
          label: 'Cancelar',
          onPressed: () => Navigator.pop(context),
        ),
        AppButton.primary(
          label: 'Cerrar auditoría',
          onPressed: () {
            final cubit = context.read<ShiftsCubit>();
            Navigator.pop(context);
            Navigator.pop(this.context);
            cubit.auditShift(
              shiftId: widget.shift.id,
              attendanceMap: Map.of(_attendanceMap),
              notes: _notesController.text.trim(),
            );
          },
        ),
      ],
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

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}

class _AttendanceButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback onTap;

  const _AttendanceButton({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: isSelected
            ? activeColor.withValues(alpha: 0.12)
            : AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSizes.radiusMd),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: AppSizes.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              border: Border.all(
                color: isSelected ? activeColor : AppColors.outlineSoft,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: isSelected ? activeColor : AppColors.onSurfaceMuted,
                ),
                const SizedBox(width: AppSizes.xs),
                Text(
                  label,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: isSelected ? activeColor : AppColors.onSurfaceMuted,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ImpactBadge extends StatelessWidget {
  final int impact;

  const _ImpactBadge({required this.impact});

  @override
  Widget build(BuildContext context) {
    final color = impact > 0 ? AppColors.success : AppColors.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        impact > 0 ? '+1' : '-1',
        style: context.design.scoreNum.copyWith(color: color, fontSize: 13),
      ),
    );
  }
}

class _AuditFact extends StatelessWidget {
  final String value;
  final String label;
  final Color color;

  const _AuditFact({
    required this.value,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: context.textTheme.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 4),
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(label, style: context.textTheme.bodySmall),
        ),
      ],
    );
  }
}
