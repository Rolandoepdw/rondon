import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/services/whatsapp_service.dart';
import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_empty_state.dart';
import 'package:rondon/core/widgets/app_page_header.dart';
import 'package:rondon/features/messaging/domain/usecases/build_reminder_message.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/audit_shift_page.dart';
import 'package:rondon/features/shifts/presentation/widgets/generate_range_dialog.dart';
import 'package:rondon/features/shifts/presentation/widgets/replacement_bottom_sheet.dart';
import 'package:rondon/features/shifts/presentation/widgets/shift_editor_sheet.dart';
import 'package:rondon/injection_container.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ShiftsCubit, ShiftsState>(
      builder: (context, state) {
        return Scaffold(
          body: SafeArea(
            child: RefreshIndicator(
              color: AppColors.primary,
              backgroundColor: AppColors.surfaceContainerHigh,
              onRefresh: () => context.read<ShiftsCubit>().loadDashboard(),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSizes.contentMaxWidth,
                  ),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.lg,
                      AppSizes.lg,
                      AppSizes.lg,
                      AppSizes.xxl,
                    ),
                    children: [
                      _buildHeader(context, state),
                      const SizedBox(height: AppSizes.lg),
                      _buildSummary(context, state),
                      const SizedBox(height: AppSizes.xl),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 960;
                          final shifts = _buildTonightSection(context, state);
                          final pending = _buildPendingSection(context, state);

                          if (!wide) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                shifts,
                                if (state.hasPendingAudit) ...[
                                  const SizedBox(height: AppSizes.xl),
                                  pending,
                                ],
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 3, child: shifts),
                              const SizedBox(width: AppSizes.lg),
                              SizedBox(width: 340, child: pending),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, ShiftsState state) {
    final now = DateTime.now();
    final date = DateFormat("EEEE d 'de' MMMM", 'es_ES').format(now);
    final subtitle = state.todayShifts.isEmpty
        ? 'No hay guardias generadas para esta noche.'
        : '${state.todayShifts.length} turno${state.todayShifts.length == 1 ? '' : 's'} en la calle. '
              'Todo lo que necesitas para cerrar la noche está aquí.';

    return AppPageHeader(
      eyebrow: _capitalize(date),
      title: _greeting(now),
      subtitle: subtitle,
      compact: MediaQuery.sizeOf(context).width < 700,
      actions: [
        IconButton.outlined(
          onPressed: () => context.read<ShiftsCubit>().loadDashboard(),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Actualizar',
        ),
        AppButton.primary(
          label: 'Planificar',
          icon: Icons.auto_awesome_motion,
          onPressed: () => showGenerateRangeDialog(context),
        ),
      ],
    );
  }

  Widget _buildSummary(BuildContext context, ShiftsState state) {
    final shifts = state.todayShifts;
    final people = shifts.fold<int>(
      0,
      (sum, shift) => sum + shift.currentCount,
    );
    final slots = shifts.fold<int>(
      0,
      (sum, shift) => sum + (shift.template?.targetQuota ?? 0),
    );
    final deficits = shifts.where((shift) => shift.isCoverageDeficit).length;
    final coverage = slots == 0 ? 0.0 : (people / slots).clamp(0.0, 1.0);

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 640;
          final coverageBlock = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cobertura de esta noche',
                style: context.textTheme.labelMedium,
              ),
              const SizedBox(height: AppSizes.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${(coverage * 100).round()}%',
                    style: context.textTheme.headlineLarge?.copyWith(
                      color: coverage >= 1
                          ? AppColors.success
                          : AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: AppSizes.sm),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      '$people de $slots puestos',
                      style: context.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSizes.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                child: LinearProgressIndicator(
                  value: coverage,
                  minHeight: 6,
                  backgroundColor: AppColors.surfaceContainerHighest,
                  valueColor: AlwaysStoppedAnimation(
                    coverage >= 1 ? AppColors.success : AppColors.primary,
                  ),
                ),
              ),
            ],
          );

          final facts = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Fact(label: 'Turnos', value: '${shifts.length}'),
              const _FactDivider(),
              _Fact(label: 'Vecinos', value: '$people'),
              const _FactDivider(),
              _Fact(
                label: 'Déficit',
                value: '$deficits',
                color: deficits > 0 ? AppColors.error : AppColors.success,
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                coverageBlock,
                const SizedBox(height: AppSizes.lg),
                facts,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: coverageBlock),
              const SizedBox(width: AppSizes.xl),
              facts,
            ],
          );
        },
      ),
    );
  }

  Widget _buildTonightSection(BuildContext context, ShiftsState state) {
    if (state.dashboardLoading && state.todayShifts.isEmpty) {
      return const AppCard(
        child: Padding(
          padding: EdgeInsets.all(AppSizes.xl),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    if (state.todayShifts.isEmpty) {
      return AppCard(
        padding: EdgeInsets.zero,
        child: AppEmptyState(
          icon: Icons.nightlight_outlined,
          title: 'Esta noche no hay guardias',
          description: 'Genera la planificación del mes y el motor repartirá los turnos con descanso y equidad.',
          action: AppButton.primary(
            label: 'Generar planificación',
            icon: Icons.auto_awesome_motion,
            onPressed: () => showGenerateRangeDialog(context),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: 'Turnos de hoy',
          subtitle: 'Toca a una persona para reemplazarla.',
          action: _CountPill(count: state.todayShifts.length, label: 'turnos'),
        ),
        const SizedBox(height: AppSizes.md),
        for (final shift in state.todayShifts) ...[
          _ShiftTicket(shift: shift),
          const SizedBox(height: AppSizes.md),
        ],
      ],
    );
  }

  Widget _buildPendingSection(BuildContext context, ShiftsState state) {
    if (state.pendingAuditShifts.isEmpty) {
      return AppCard(
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: AppColors.successContainer,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                color: AppColors.success,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSizes.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Todo al día', style: context.textTheme.titleMedium),
                  Text(
                    'No hay guardias pasadas pendientes de cerrar.',
                    style: context.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final pending = state.pendingAuditShifts;
    final visible = pending.take(7).toList();

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, AppSizes.sm),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Auditorías pendientes',
                    style: context.textTheme.titleMedium,
                  ),
                ),
                _CountPill(
                  count: state.pendingAuditTotal,
                  label: 'abiertas',
                  color: AppColors.error,
                ),
              ],
            ),
          ),
          for (final shift in visible)
            _PendingRow(shift: shift, onTap: () => _openAudit(context, shift)),
          if (state.pendingAuditTotal > visible.length) ...[
            const SizedBox(height: AppSizes.xs),
            TextButton.icon(
              onPressed: () => _showAllPending(context),
              icon: const Icon(Icons.unfold_more, size: 18),
              label: Text('Ver las ${state.pendingAuditTotal} pendientes'),
            ),
          ],
        ],
      ),
    );
  }

  void _openAudit(BuildContext context, ScheduledShiftEntity shift) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => AuditShiftPage(shift: shift)));
  }

  void _showAllPending(BuildContext context) {
    context.showThemedBottomSheet(child: const _AllPendingAuditsSheet());
  }

  String _greeting(DateTime now) {
    if (now.hour < 12) return 'Buenos días. La ronda empieza aquí.';
    if (now.hour < 20) return 'Buenas tardes. Prepara la noche.';
    return 'Buenas noches. La ronda de hoy.';
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}

class _AllPendingAuditsSheet extends StatefulWidget {
  const _AllPendingAuditsSheet();

  @override
  State<_AllPendingAuditsSheet> createState() => _AllPendingAuditsSheetState();
}

class _AllPendingAuditsSheetState extends State<_AllPendingAuditsSheet> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(append: false));
  }

  Future<void> _load({required bool append}) async {
    if (!mounted) return;
    setState(() => _loading = true);
    final cubit = context.read<ShiftsCubit>();
    await cubit.loadPendingAudits(
      limit: 100,
      offset: append ? cubit.state.pendingSheetShifts.length : 0,
      append: append,
    );
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSizes.lg,
          AppSizes.lg,
          AppSizes.lg,
          AppSizes.lg,
        ),
        child: BlocBuilder<ShiftsCubit, ShiftsState>(
          builder: (context, state) {
            final pending = state.pendingSheetShifts;
            final total = state.pendingAuditTotal;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Guardias pendientes de auditar',
                  style: context.textTheme.titleLarge,
                ),
                const SizedBox(height: AppSizes.xs),
                Text(
                  'Mostrando ${pending.isEmpty ? 0 : 1}–${pending.length} '
                  'de $total. Cierra cada noche para actualizar los balances.',
                  style: context.textTheme.bodySmall,
                ),
                if (_loading) ...[
                  const SizedBox(height: AppSizes.sm),
                  const LinearProgressIndicator(minHeight: 2),
                ],
                const SizedBox(height: AppSizes.md),
                Flexible(
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * 0.5,
                    child: pending.isEmpty && _loading
                        ? const Center(child: CircularProgressIndicator())
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: pending.length,
                            separatorBuilder: (_, _) => const Divider(),
                            itemBuilder: (context, index) {
                              final shift = pending[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(shift.template?.name ?? 'Turno'),
                                subtitle: Text(
                                  DateFormat(
                                    "EEE d 'de' MMM",
                                    'es_ES',
                                  ).format(shift.date),
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () {
                                  final navigator = Navigator.of(context);
                                  navigator.pop();
                                  navigator.push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          AuditShiftPage(shift: shift),
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ),
                if (pending.length < total) ...[
                  const SizedBox(height: AppSizes.sm),
                  Center(
                    child: AppButton.secondary(
                      label: 'Cargar más',
                      icon: Icons.unfold_more,
                      isLoading: _loading,
                      onPressed: _loading ? null : () => _load(append: true),
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ShiftTicket extends StatelessWidget {
  final ScheduledShiftEntity shift;

  const _ShiftTicket({required this.shift});

  @override
  Widget build(BuildContext context) {
    final template = shift.template;
    final deficit = shift.isCoverageDeficit;
    final audited = shift.status == ShiftStatus.auditado;
    final now = DateTime.now();
    final canAdjust = audited || shift.startsAt.isAfter(now);
    final canAudit = !audited && shift.hasEnded(DateTime.now());

    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 3,
            decoration: BoxDecoration(
              color: deficit
                  ? AppColors.error
                  : (audited ? AppColors.success : AppColors.primary),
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
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 620;
                    final time = _TimeBlock(
                      template: template,
                      deficit: deficit,
                    );
                    final title = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          template?.name ?? 'Turno',
                          style: context.textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppSizes.xs),
                        Wrap(
                          spacing: AppSizes.sm,
                          runSpacing: AppSizes.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _CoverageLabel(shift: shift),
                            AppBadge(
                              label: shift.displayStatus(DateTime.now()),
                              type: _statusType(shift.status),
                            ),
                            if (deficit)
                              const AppBadge(
                                label: 'Déficit',
                                type: AppBadgeType.error,
                              ),
                          ],
                        ),
                      ],
                    );

                    if (compact) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              time,
                              const SizedBox(width: AppSizes.md),
                              Expanded(child: title),
                            ],
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        time,
                        const SizedBox(width: AppSizes.lg),
                        Expanded(child: title),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSizes.lg),
                Wrap(
                  spacing: AppSizes.sm,
                  runSpacing: AppSizes.sm,
                  children: shift.assignments
                      .map(
                        (assignment) => _MemberChip(
                          assignment: assignment,
                          enabled: !audited,
                          onTap: () => _openReplacement(context, assignment),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: AppSizes.md),
                const Divider(),
                const SizedBox(height: AppSizes.sm),
                Wrap(
                  spacing: AppSizes.sm,
                  runSpacing: AppSizes.sm,
                  children: [
                    AppButton.secondary(
                      label: 'WhatsApp',
                      icon: Icons.chat_bubble_outline,
                      onPressed: () => _showWhatsAppSheet(context, shift),
                    ),
                    if (canAdjust)
                      AppButton.secondary(
                        label: 'Ajustar',
                        icon: Icons.tune,
                        onPressed: () => _openEditor(context),
                      ),
                    if (canAudit)
                      AppButton.primary(
                        label: 'Auditar',
                        icon: Icons.fact_check_outlined,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AuditShiftPage(shift: shift),
                          ),
                        ),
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

  AppBadgeType _statusType(ShiftStatus status) {
    switch (status) {
      case ShiftStatus.auditado:
        return AppBadgeType.success;
      case ShiftStatus.deficitOperativo:
        return AppBadgeType.error;
      case ShiftStatus.replanificado:
        return AppBadgeType.warning;
      case ShiftStatus.planificado:
      case ShiftStatus.enCurso:
        return AppBadgeType.info;
    }
  }

  void _openReplacement(
    BuildContext context,
    ShiftAssignmentEntity assignment,
  ) {
    if (shift.status == ShiftStatus.auditado) return;
    if (assignment.attendanceStatus == AttendanceStatus.falta) return;
    if (assignment.isSubstitute) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se puede sustituir a un refuerzo. Regulariza primero la sustitución.',
          ),
        ),
      );
      return;
    }
    final neighbor = assignment.neighbor;
    if (neighbor == null) return;
    context.showThemedBottomSheet(
      child: ReplacementBottomSheet(
        shiftId: shift.id,
        originalNeighbor: neighbor,
      ),
    );
  }

  void _openEditor(BuildContext context) {
    context.showThemedBottomSheet(child: ShiftEditorSheet(shift: shift));
  }

  void _showWhatsAppSheet(BuildContext context, ScheduledShiftEntity shift) {
    final builder = sl<BuildReminderMessage>();
    final service = sl<WhatsAppService>();

    context.showThemedBottomSheet(
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSizes.lg,
            AppSizes.md,
            AppSizes.lg,
            AppSizes.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Avisar por WhatsApp', style: context.textTheme.titleLarge),
              const SizedBox(height: AppSizes.xs),
              Text(
                'El mensaje se abre en WhatsApp listo para enviar.',
                style: context.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSizes.md),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const _WhatsAppIcon(),
                title: const Text('Resumen para el grupo'),
                subtitle: const Text('Turno, horario e integrantes'),
                onTap: () async {
                  Navigator.pop(context);
                  await _send(
                    context,
                    () => service.sendBroadcastMessage(
                      builder.buildBroadcast(shift),
                    ),
                  );
                },
              ),
              const Divider(),
              for (final assignment in shift.effectiveAssignments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.person_outline,
                    color: AppColors.onSurfaceMuted,
                  ),
                  title: Text(assignment.neighbor?.fullName ?? 'Vecino'),
                  subtitle: Text(
                    assignment.neighbor?.phone ?? 'Sin teléfono registrado',
                  ),
                  enabled: assignment.neighbor?.phone != null,
                  trailing: const Icon(Icons.open_in_new, size: 16),
                  onTap: assignment.neighbor?.phone == null
                      ? null
                      : () async {
                          Navigator.pop(context);
                          await _send(
                            context,
                            () => service.sendIndividualMessage(
                              assignment.neighbor!.phone!,
                              builder(shift, assignment),
                            ),
                          );
                        },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _send(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }
}

class _TimeBlock extends StatelessWidget {
  final ShiftTemplateEntity? template;
  final bool deficit;

  const _TimeBlock({required this.template, required this.deficit});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      padding: const EdgeInsets.symmetric(
        vertical: AppSizes.sm,
        horizontal: AppSizes.xs,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        border: Border.all(
          color: deficit
              ? AppColors.error.withValues(alpha: 0.35)
              : AppColors.outlineSoft,
        ),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              template?.startTime ?? '--:--',
              maxLines: 1,
              softWrap: false,
              style: context.textTheme.titleLarge?.copyWith(
                color: deficit ? AppColors.error : AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            width: 1,
            height: 12,
            margin: const EdgeInsets.symmetric(vertical: 2),
            color: AppColors.outline,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              template?.endTime ?? '--:--',
              maxLines: 1,
              softWrap: false,
              style: context.textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverageLabel extends StatelessWidget {
  final ScheduledShiftEntity shift;

  const _CoverageLabel({required this.shift});

  @override
  Widget build(BuildContext context) {
    final quota = shift.template?.targetQuota ?? 0;
    final active = shift.activeProfilesCount;
    final color = shift.isCoverageDeficit
        ? AppColors.error
        : AppColors.onSurfaceMuted;
    return Text(
      '${shift.currentCount}/$quota puestos · $active activos',
      style: context.textTheme.bodySmall?.copyWith(color: color),
    );
  }
}

class _MemberChip extends StatelessWidget {
  final ShiftAssignmentEntity assignment;
  final bool enabled;
  final VoidCallback onTap;

  const _MemberChip({
    required this.assignment,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final neighbor = assignment.neighbor;
    final absent = assignment.attendanceStatus == AttendanceStatus.falta;
    final name = neighbor?.fullName ?? 'Sin asignar';
    final color = absent
        ? AppColors.onSurfaceMuted
        : assignment.effectiveOperationalProfile == OperationalProfile.active
        ? AppColors.success
        : AppColors.sky;

    final content = Container(
      padding: const EdgeInsets.fromLTRB(4, 4, AppSizes.sm, 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        border: Border.all(
          color: absent ? AppColors.outlineSoft : AppColors.outlineSoft,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: absent
                  ? AppColors.surfaceContainerHighest
                  : AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              _initials(name),
              style: context.textTheme.bodySmall?.copyWith(
                color: absent ? AppColors.onSurfaceMuted : AppColors.primary,
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: AppSizes.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: context.textTheme.bodySmall?.copyWith(
                  color: absent
                      ? AppColors.onSurfaceMuted
                      : AppColors.onSurface,
                  fontWeight: FontWeight.w600,
                  decoration: absent ? TextDecoration.lineThrough : null,
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    absent
                        ? 'Falta'
                        : assignment.isSubstitute
                        ? 'Refuerzo'
                        : assignment.effectiveOperationalProfile.displayName,
                    style: context.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      color: AppColors.onSurfaceMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (enabled && !absent) ...[
            const SizedBox(width: AppSizes.xs),
            const Icon(
              Icons.swap_horiz,
              size: 14,
              color: AppColors.onSurfaceMuted,
            ),
          ],
        ],
      ),
    );

    if (!enabled || absent) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        child: Tooltip(message: 'Reemplazar a $name', child: content),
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

class _PendingRow extends StatelessWidget {
  final ScheduledShiftEntity shift;
  final VoidCallback onTap;

  const _PendingRow({required this.shift, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: AppSizes.sm,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.errorContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(AppSizes.radiusMd),
                ),
                child: Text(
                  DateFormat('d').format(shift.date),
                  style: context.textTheme.titleMedium?.copyWith(
                    color: AppColors.error,
                  ),
                ),
              ),
              const SizedBox(width: AppSizes.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shift.template?.name ?? 'Turno',
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      DateFormat("EEE d 'de' MMM", 'es_ES').format(shift.date),
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: AppColors.onSurfaceMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _Fact({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: context.textTheme.titleLarge?.copyWith(
            color: color ?? AppColors.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(label, style: context.textTheme.bodySmall),
      ],
    );
  }
}

class _FactDivider extends StatelessWidget {
  const _FactDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 34,
      margin: const EdgeInsets.symmetric(horizontal: AppSizes.md),
      color: AppColors.outlineSoft,
    );
  }
}

class _CountPill extends StatelessWidget {
  final int count;
  final String label;
  final Color? color;

  const _CountPill({required this.count, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSizes.sm, vertical: 4),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSizes.radiusFull),
        border: Border.all(color: tint.withValues(alpha: 0.25)),
      ),
      child: Text(
        '$count $label',
        style: context.textTheme.labelSmall?.copyWith(color: tint),
      ),
    );
  }
}

class _WhatsAppIcon extends StatelessWidget {
  const _WhatsAppIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.successContainer,
        borderRadius: BorderRadius.circular(AppSizes.radiusMd),
      ),
      child: const Icon(
        Icons.chat_bubble_outline,
        color: AppColors.success,
        size: 20,
      ),
    );
  }
}
