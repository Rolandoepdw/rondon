import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_empty_state.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_exception.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';
import 'package:rondon/features/shifts/domain/repositories/schedule_exception_repository.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_template_repository.dart';
import 'package:rondon/features/shifts/presentation/cubit/shifts_cubit.dart';
import 'package:rondon/injection_container.dart';

class ScheduleExceptionsPage extends StatefulWidget {
  const ScheduleExceptionsPage({super.key});

  @override
  State<ScheduleExceptionsPage> createState() => _ScheduleExceptionsPageState();
}

class _ScheduleExceptionsPageState extends State<ScheduleExceptionsPage> {
  static const _allTemplates = 'Todas las plantillas';

  final _repo = sl<IScheduleExceptionRepository>();
  final _templateRepo = sl<IShiftTemplateRepository>();

  List<ScheduleExceptionEntity> _exceptions = const [];
  List<ShiftTemplateEntity> _templates = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final exceptions = await _repo.getExceptions(
      DateTime(2000),
      DateTime(2100),
    );
    final templates = await _templateRepo.getAllTemplates();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _exceptions = exceptions.getOrElse(() => const []);
      _templates = templates.getOrElse(() => const []);
      _error = exceptions.fold((failure) => failure.message, (_) => null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Noches sin ronda'),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddDialog,
        icon: const Icon(Icons.add),
        label: const Text('Añadir excepción'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.contentMaxWidth,
            ),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSizes.lg,
                      AppSizes.lg,
                      AppSizes.lg,
                      AppSizes.xxl * 2,
                    ),
                    children: [
                      AppCard(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.event_busy_outlined,
                              color: AppColors.primary,
                              size: 20,
                            ),
                            const SizedBox(width: AppSizes.sm),
                            Expanded(
                              child: Text(
                                'Una excepción impide que el planificador cree '
                                'turnos en esa fecha. Puedes excluir la noche '
                                'completa o solo una plantilla.',
                                style: context.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: AppSizes.md),
                        Text(
                          _error!,
                          style: context.textTheme.bodySmall?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSizes.md),
                      if (_exceptions.isEmpty)
                        AppCard(
                          padding: EdgeInsets.zero,
                          child: AppEmptyState(
                            icon: Icons.nights_stay_outlined,
                            title: 'Sin noches excluidas',
                            description:
                                'Añade festivos, días de lluvia o cualquier '
                                'noche en la que no deba planificarse guardia.',
                            action: AppButton.primary(
                              label: 'Añadir excepción',
                              icon: Icons.add,
                              onPressed: _showAddDialog,
                            ),
                          ),
                        )
                      else
                        for (final exception in _exceptions) ...[
                          _ExceptionCard(
                            exception: exception,
                            onDelete: () => _confirmDelete(exception),
                          ),
                          const SizedBox(height: AppSizes.sm),
                        ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAddDialog() async {
    var selectedDate = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day + 1,
    );
    var templateId = _allTemplates;
    final reasonController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nueva excepción'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'El planificador no creará turnos en esta fecha.',
                  style: context.textTheme.bodySmall,
                ),
                const SizedBox(height: AppSizes.md),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: dialogContext,
                      initialDate: selectedDate,
                      firstDate: DateTime(
                        DateTime.now().year,
                        DateTime.now().month,
                        DateTime.now().day + 1,
                      ),
                      lastDate: DateTime(2100),
                    );
                    if (picked == null) return;
                    setDialogState(() => selectedDate = picked);
                  },
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(
                    DateFormat(
                      "EEEE d 'de' MMMM yyyy",
                      'es_ES',
                    ).format(selectedDate),
                  ),
                ),
                const SizedBox(height: AppSizes.md),
                DropdownButtonFormField<String>(
                  initialValue: templateId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Alcance'),
                  items: [
                    const DropdownMenuItem(
                      value: _allTemplates,
                      child: Text(_allTemplates),
                    ),
                    for (final template in _templates)
                      DropdownMenuItem(
                        value: template.id,
                        child: Text(template.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setDialogState(() => templateId = value);
                  },
                ),
                const SizedBox(height: AppSizes.md),
                TextField(
                  controller: reasonController,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Motivo',
                    hintText: 'Ej: fiesta del barrio, lluvia intensa...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted) {
      reasonController.dispose();
      return;
    }
    final reason = reasonController.text.trim();
    reasonController.dispose();

    final exception = ScheduleExceptionEntity(
      id: const Uuid().v4(),
      date: selectedDate,
      shiftTemplateId: templateId == _allTemplates ? null : templateId,
      reason: reason.isEmpty ? null : reason,
      createdAt: DateTime.now(),
    );

    final previewResult = await _repo.previewCleanup(
      date: exception.date,
      shiftTemplateId: exception.shiftTemplateId,
    );
    if (!mounted) return;
    final preview = previewResult.fold<ScheduleExceptionPreview?>((failure) {
      _showMessage(failure.message, isError: true);
      return null;
    }, (preview) => preview);
    if (preview == null) return;
    if (!preview.canApply) {
      _showMessage(preview.blockedReason!, isError: true);
      return;
    }
    if (preview.safeCount > 0) {
      final confirmed = await _confirmCleanup(preview.safeCount);
      if (confirmed != true || !mounted) return;
    }

    final result = await _repo.createExceptionWithCleanup(exception);
    if (!mounted) return;
    if (result.isLeft()) {
      _showMessage(
        result.fold((failure) => failure.message, (_) => ''),
        isError: true,
      );
      return;
    }
    final removed = result.getOrElse(() => 0);
    await context.read<ShiftsCubit>().refreshAfterChange();
    if (!mounted) return;
    _showMessage(
      removed == 0
          ? 'Excepción guardada.'
          : 'Excepción guardada. Se eliminaron $removed turno(s).',
    );
    _load();
  }

  Future<bool?> _confirmCleanup(int count) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar turnos de esa fecha'),
        content: Text(
          'Se eliminarán $count turno(s) planificado(s) para que la fecha '
          'quede realmente sin ronda. No se tocarán auditorías ni movimientos '
          'de puntos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Eliminar y guardar'),
          ),
        ],
      ),
    );
  }

  void _confirmDelete(ScheduleExceptionEntity exception) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar excepción'),
        content: Text(
          'La fecha podrá volver a planificarse la próxima vez que generes el calendario.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final result = await _repo.deleteException(exception.id);
              if (!mounted) return;
              if (result.isLeft()) {
                _showMessage(
                  result.fold((failure) => failure.message, (_) => ''),
                  isError: true,
                );
                return;
              }
              await context.read<ShiftsCubit>().refreshAfterChange();
              if (!mounted) return;
              _showMessage('Excepción eliminada.');
              _load();
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.errorContainer : null,
      ),
    );
  }
}

class _ExceptionCard extends StatelessWidget {
  final ScheduleExceptionEntity exception;
  final VoidCallback onDelete;

  const _ExceptionCard({required this.exception, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(AppSizes.radiusMd),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  DateFormat('d', 'es_ES').format(exception.date),
                  style: context.textTheme.titleMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  DateFormat('MMM', 'es_ES').format(exception.date),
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
                  DateFormat(
                    "EEEE d 'de' MMMM yyyy",
                    'es_ES',
                  ).format(exception.date),
                  style: context.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  exception.appliesToAllTemplates
                      ? 'Todas las plantillas'
                      : 'Solo ${exception.shiftTemplateName ?? 'una plantilla'}',
                  style: context.textTheme.bodySmall,
                ),
                if (exception.reason != null &&
                    exception.reason!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    exception.reason!,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: AppColors.onSurfaceMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
            tooltip: 'Eliminar excepción',
          ),
        ],
      ),
    );
  }
}
