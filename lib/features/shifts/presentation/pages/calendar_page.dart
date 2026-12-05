import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_empty_state.dart';
import 'package:rondon/core/widgets/app_page_header.dart';
import 'package:rondon/features/shifts/domain/entities/scheduled_shift.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/features/shifts/presentation/pages/audit_shift_page.dart';
import 'package:rondon/features/shifts/presentation/widgets/generate_range_dialog.dart';
import 'package:rondon/features/shifts/presentation/widgets/shift_editor_sheet.dart';

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  CalendarFormat _calendarFormat = CalendarFormat.month;
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadMonth(_focusedDay);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.contentMaxWidth,
            ),
            child: BlocBuilder<ShiftsCubit, ShiftsState>(
              builder: (context, state) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSizes.lg,
                    AppSizes.lg,
                    AppSizes.lg,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppPageHeader(
                        compact: true,
                        eyebrow: 'Planificación',
                        title: 'Calendario',
                        subtitle: 'Consulta la cobertura de cada noche y cierra las guardias pasadas.',
                        actions: [
                          IconButton.outlined(
                            onPressed: () => _loadMonth(_focusedDay),
                            icon: const Icon(Icons.refresh, size: 20),
                            tooltip: 'Actualizar mes',
                          ),
                          AppButton.primary(
                            label: 'Planificar',
                            icon: Icons.auto_awesome_motion,
                            onPressed: () => showGenerateRangeDialog(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSizes.lg),
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final wide = constraints.maxWidth >= 900;
                            final calendar = _buildCalendar(context, state);
                            final dayPanel = _buildDayPanel(
                              context,
                              state,
                              constraints.maxWidth,
                            );

                            if (!wide) {
                              return ListView(
                                children: [
                                  calendar,
                                  const SizedBox(height: AppSizes.md),
                                  dayPanel,
                                  const SizedBox(height: AppSizes.xl),
                                ],
                              );
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 3, child: calendar),
                                const SizedBox(width: AppSizes.lg),
                                Expanded(
                                  flex: 2,
                                  child: SingleChildScrollView(child: dayPanel),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendar(BuildContext context, ShiftsState state) {
    final shifts = state.rangeShifts;

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.md),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.rangeLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: AppSizes.sm),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          TableCalendar<ScheduledShiftEntity>(
            locale: 'es_ES',
            firstDay: DateTime.now().subtract(const Duration(days: 365)),
            lastDay: DateTime.now().add(const Duration(days: 365)),
            focusedDay: _focusedDay,
            calendarFormat: _calendarFormat,
            selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
            eventLoader: (day) => _eventsForDay(day, shifts),
            availableCalendarFormats: const {
              CalendarFormat.month: 'Mes',
              CalendarFormat.twoWeeks: '2 semanas',
              CalendarFormat.week: 'Semana',
            },
            onDaySelected: (selectedDay, focusedDay) {
              setState(() {
                _selectedDay = selectedDay;
                _focusedDay = focusedDay;
              });
            },
            onFormatChanged: (format) {
              if (_calendarFormat != format) {
                setState(() => _calendarFormat = format);
              }
            },
            onPageChanged: (focusedDay) {
              _focusedDay = focusedDay;
              if (!_isSameMonth(_selectedDay, focusedDay)) {
                setState(() {
                  _selectedDay = DateTime(focusedDay.year, focusedDay.month, 1);
                });
              }
              _loadMonth(focusedDay);
            },
            calendarStyle: CalendarStyle(
              outsideDaysVisible: false,
              cellMargin: const EdgeInsets.all(3),
              markersMaxCount: 3,
              defaultTextStyle: context.textTheme.bodyMedium!,
              weekendTextStyle: context.textTheme.bodyMedium!.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
              todayDecoration: BoxDecoration(
                border: Border.all(color: AppColors.primary, width: 1.4),
                shape: BoxShape.circle,
              ),
              todayTextStyle: context.textTheme.bodyMedium!.copyWith(
                color: AppColors.primary,
              ),
              selectedDecoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              selectedTextStyle: context.textTheme.bodyMedium!.copyWith(
                color: AppColors.onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            headerStyle: HeaderStyle(
              formatButtonVisible: true,
              titleCentered: false,
              formatButtonShowsNext: false,
              formatButtonPadding: const EdgeInsets.symmetric(
                horizontal: AppSizes.sm,
                vertical: 4,
              ),
              formatButtonDecoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                border: Border.all(color: AppColors.outlineSoft),
              ),
              formatButtonTextStyle: context.textTheme.bodySmall!.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
              titleTextStyle: context.textTheme.titleMedium!.copyWith(
                fontWeight: FontWeight.w700,
              ),
              leftChevronIcon: const Icon(
                Icons.chevron_left,
                color: AppColors.onSurfaceMuted,
                size: 20,
              ),
              rightChevronIcon: const Icon(
                Icons.chevron_right,
                color: AppColors.onSurfaceMuted,
                size: 20,
              ),
            ),
            daysOfWeekStyle: DaysOfWeekStyle(
              weekdayStyle: context.textTheme.labelSmall!.copyWith(
                color: AppColors.onSurfaceMuted,
              ),
              weekendStyle: context.textTheme.labelSmall!.copyWith(
                color: AppColors.onSurfaceMuted,
              ),
            ),
            calendarBuilders: CalendarBuilders(
              markerBuilder: (context, day, events) {
                if (events.isEmpty) return null;
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: events.take(3).map((shift) {
                    return Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _statusColor(shift.status),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
          const SizedBox(height: AppSizes.md),
          const Divider(),
          const SizedBox(height: AppSizes.sm),
          Wrap(
            spacing: AppSizes.md,
            runSpacing: AppSizes.xs,
            children: const [
              _LegendDot(color: AppColors.primary, label: 'Planificado'),
              _LegendDot(color: AppColors.warning, label: 'Replanificado'),
              _LegendDot(color: AppColors.error, label: 'Déficit'),
              _LegendDot(color: AppColors.success, label: 'Auditado'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDayPanel(BuildContext context, ShiftsState state, double width) {
    final shifts = _eventsForDay(_selectedDay, state.rangeShifts);
    final dateLabel = _capitalize(
      DateFormat("EEEE d 'de' MMMM", 'es_ES').format(_selectedDay),
    );

    return AppCard(
      padding: const EdgeInsets.all(AppSizes.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(dateLabel, style: context.textTheme.titleLarge),
                    const SizedBox(height: 2),
                    Text(
                      shifts.isEmpty
                          ? 'Noche libre'
                          : '${shifts.length} turno${shifts.length == 1 ? '' : 's'}',
                      style: context.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSizes.sm,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppSizes.radiusFull),
                  border: Border.all(color: AppColors.outlineSoft),
                ),
                child: Text(
                  DateFormat('d MMM', 'es_ES').format(_selectedDay),
                  style: context.textTheme.labelSmall?.copyWith(
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.lg),
          if (shifts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSizes.xl),
              child: AppEmptyState(
                icon: Icons.night_shelter_outlined,
                title: 'No hay guardias',
                description: 'Esta fecha no tiene turnos programados. Puedes planificar el mes cuando quieras.',
                action: AppButton.secondary(
                  label: 'Planificar este mes',
                  icon: Icons.auto_awesome_motion,
                  onPressed: () => showGenerateRangeDialog(context),
                ),
              ),
            )
          else
            ...shifts.map(
              (shift) => Padding(
                padding: const EdgeInsets.only(bottom: AppSizes.md),
                child: _DayShift(
                  shift: shift,
                  onAudit: _canAudit(shift)
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AuditShiftPage(shift: shift),
                          ),
                        )
                      : null,
                  onAdjust:
                      shift.status == ShiftStatus.auditado ||
                          !_isPast(shift.date)
                      ? () => context.showThemedBottomSheet(
                          child: ShiftEditorSheet(shift: shift),
                        )
                      : null,
                ),
              ),
            ),
          if (width < 600) const SizedBox(height: AppSizes.xl),
        ],
      ),
    );
  }

  bool _isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  bool _isPast(DateTime date) {
    final now = DateTime.now();
    return date.isBefore(DateTime(now.year, now.month, now.day));
  }

  bool _canAudit(ScheduledShiftEntity shift) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return !shift.date.isAfter(today) &&
        shift.hasEnded(now) &&
        shift.status != ShiftStatus.auditado;
  }

  List<ScheduledShiftEntity> _eventsForDay(
    DateTime day,
    List<ScheduledShiftEntity> shifts,
  ) {
    return shifts.where((shift) => isSameDay(shift.date, day)).toList()..sort(
      (a, b) => (a.template?.displayOrder ?? 0).compareTo(
        b.template?.displayOrder ?? 0,
      ),
    );
  }

  void _loadMonth(DateTime month) {
    final firstDay = DateTime(month.year, month.month, 1);
    final lastDay = DateTime(month.year, month.month + 1, 0);
    context.read<ShiftsCubit>().loadRange(firstDay, lastDay);
  }

  Color _statusColor(ShiftStatus status) {
    switch (status) {
      case ShiftStatus.auditado:
        return AppColors.success;
      case ShiftStatus.deficitOperativo:
        return AppColors.error;
      case ShiftStatus.replanificado:
        return AppColors.warning;
      case ShiftStatus.planificado:
      case ShiftStatus.enCurso:
        return AppColors.primary;
    }
  }

  String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value[0].toUpperCase() + value.substring(1);
  }
}

class _DayShift extends StatelessWidget {
  final ScheduledShiftEntity shift;
  final VoidCallback? onAudit;
  final VoidCallback? onAdjust;

  const _DayShift({required this.shift, this.onAudit, this.onAdjust});

  @override
  Widget build(BuildContext context) {
    final template = shift.template;
    final deficit = shift.isCoverageDeficit;
    final members = shift.effectiveAssignments
        .map((assignment) => assignment.neighbor?.fullName ?? 'Vecino')
        .toList();

    return Container(
      padding: const EdgeInsets.all(AppSizes.md),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  template?.name ?? 'Turno',
                  style: context.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AppBadge(
                label: deficit ? 'Déficit' : shift.status.displayName,
                type: deficit ? AppBadgeType.error : _badgeType(shift.status),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.xs),
          Text(
            '${template?.startTime ?? '--:--'} – ${template?.endTime ?? '--:--'} · '
            '${shift.currentCount}/${template?.targetQuota ?? 0} puestos',
            style: context.textTheme.bodySmall,
          ),
          if (members.isNotEmpty) ...[
            const SizedBox(height: AppSizes.sm),
            Text(
              members.join(' · '),
              style: context.textTheme.bodySmall?.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (onAudit != null || onAdjust != null) ...[
            const SizedBox(height: AppSizes.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSizes.xs,
              runSpacing: AppSizes.xs,
              children: [
                if (onAdjust != null)
                  AppButton.tertiary(
                    label: 'Ajustar',
                    icon: Icons.tune,
                    onPressed: onAdjust,
                  ),
                if (onAudit != null)
                  AppButton.tertiary(
                    label: 'Auditar',
                    icon: Icons.fact_check_outlined,
                    onPressed: onAudit,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  AppBadgeType _badgeType(ShiftStatus status) {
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
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: AppSizes.xs),
        Text(label, style: context.textTheme.bodySmall?.copyWith(fontSize: 11)),
      ],
    );
  }
}
