import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:rondon/core/theme/app_colors.dart';
import 'package:rondon/core/theme/app_sizes.dart';
import 'package:rondon/core/theme/theme_context_ext.dart';
import 'package:rondon/core/widgets/app_badge.dart';
import 'package:rondon/core/widgets/app_button.dart';
import 'package:rondon/core/widgets/app_card.dart';
import 'package:rondon/core/widgets/app_empty_state.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/neighbors/domain/repositories/neighbor_repository.dart';
import 'package:rondon/features/shifts/domain/entities/schedule_change_log_entry.dart';
import 'package:rondon/features/shifts/domain/repositories/shift_repository.dart';
import 'package:rondon/injection_container.dart';

class ChangeLogPage extends StatefulWidget {
  /// When set, the screen starts filtered to this shift. The user can clear it.
  final String? initialShiftId;

  const ChangeLogPage({super.key, this.initialShiftId});

  @override
  State<ChangeLogPage> createState() => _ChangeLogPageState();
}

class _ChangeLogPageState extends State<ChangeLogPage> {
  static const _allActions = 'Todas las acciones';
  static const _anyNeighbor = 'Todos los vecinos';

  final _searchController = TextEditingController();
  late String? _shiftId;

  List<ScheduleChangeLogEntry> _entries = const [];
  List<NeighborEntity> _neighbors = const [];
  String _action = _allActions;
  String _neighborId = _anyNeighbor;
  DateTime? _from;
  DateTime? _to;
  int _total = 0;
  int _offset = 0;
  static const _pageSize = 100;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _shiftId = widget.initialShiftId;
    _loadNeighbors();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadNeighbors() async {
    final result = await sl<INeighborRepository>().getAllNeighbors(
      onlyActive: false,
    );
    if (!mounted) return;
    setState(() {
      _neighbors = result.getOrElse(() => const []);
    });
  }

  Future<void> _load({bool resetOffset = true}) async {
    final offset = resetOffset ? 0 : _offset;
    setState(() {
      _loading = true;
      _error = null;
      _offset = offset;
    });
    final result = await sl<IShiftRepository>().getChangeLogPage(
      shiftId: _shiftId,
      neighborId: _neighborId == _anyNeighbor ? null : _neighborId,
      action: _action == _allActions
          ? null
          : ChangeLogAction.values
                .firstWhere((action) => action.displayName == _action)
                .value,
      from: _from,
      to: _to,
      search: _searchController.text,
      limit: _pageSize,
      offset: offset,
    );
    if (!mounted) return;
    result.fold(
      (failure) => setState(() {
        _loading = false;
        _error = failure.message;
      }),
      (page) => setState(() {
        _loading = false;
        _entries = page.entries;
        _total = page.total;
      }),
    );
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _shiftId = null;
      _action = _allActions;
      _neighborId = _anyNeighbor;
      _from = null;
      _to = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Historial de cambios'),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSizes.contentMaxWidth,
            ),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSizes.lg,
                AppSizes.lg,
                AppSizes.lg,
                AppSizes.xxl,
              ),
              children: [
                _buildFilters(context),
                if (_shiftId != null) ...[
                  const SizedBox(height: AppSizes.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InputChip(
                      avatar: const Icon(Icons.filter_alt_outlined, size: 16),
                      label: const Text('Solo el turno seleccionado'),
                      onDeleted: () {
                        setState(() => _shiftId = null);
                        _load();
                      },
                    ),
                  ),
                ],
                const SizedBox(height: AppSizes.md),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.all(AppSizes.xxl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  AppCard(
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.error),
                        const SizedBox(width: AppSizes.sm),
                        Expanded(child: Text(_error!)),
                      ],
                    ),
                  )
                else if (_entries.isEmpty)
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: AppEmptyState(
                      icon: Icons.history_toggle_off,
                      title: 'Sin cambios registrados',
                      description:
                          'Cuando asignes, muevas o reabras una auditoría, '
                          'verás aquí el movimiento con su motivo.',
                      action: AppButton.secondary(
                        label: 'Limpiar filtros',
                        icon: Icons.filter_alt_off_outlined,
                        onPressed: _clearFilters,
                      ),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _total == 0
                              ? '0 movimientos'
                              : 'Mostrando ${_offset + 1}–'
                                    '${_offset + _entries.length} de $_total '
                                    'movimiento${_total == 1 ? '' : 's'}',
                          style: context.textTheme.labelMedium,
                        ),
                      ),
                      if (_offset > 0)
                        TextButton(
                          onPressed: () {
                            _offset = _offset - _pageSize < 0
                                ? 0
                                : _offset - _pageSize;
                            _load(resetOffset: false);
                          },
                          child: const Text('Anterior'),
                        ),
                      if (_offset + _entries.length < _total)
                        TextButton(
                          onPressed: () {
                            _offset += _pageSize;
                            _load(resetOffset: false);
                          },
                          child: const Text('Siguiente'),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSizes.sm),
                  for (final entry in _entries) ...[
                    _ChangeLogCard(entry: entry),
                    const SizedBox(height: AppSizes.sm),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilters(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.filter_alt_outlined, size: 18),
              const SizedBox(width: AppSizes.sm),
              Text('Filtros', style: context.textTheme.titleMedium),
              const Spacer(),
              TextButton(
                onPressed: _clearFilters,
                child: const Text('Limpiar'),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.xs),
          TextField(
            controller: _searchController,
            decoration: const InputDecoration(
              labelText: 'Buscar',
              hintText: 'Motivo, vecino o plantilla',
              prefixIcon: Icon(Icons.search, size: 19),
            ),
            onSubmitted: (_) => _load(),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSizes.sm),
          Wrap(
            spacing: AppSizes.sm,
            runSpacing: AppSizes.sm,
            children: [
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('action-$_action'),
                  isExpanded: true,
                  initialValue: _action,
                  decoration: const InputDecoration(labelText: 'Acción'),
                  items: [
                    const DropdownMenuItem(
                      value: _allActions,
                      child: Text(_allActions),
                    ),
                    for (final action in ChangeLogAction.values)
                      DropdownMenuItem(
                        value: action.displayName,
                        child: Text(action.displayName),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _action = value);
                    _load();
                  },
                ),
              ),
              SizedBox(
                width: 230,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('neighbor-$_neighborId'),
                  isExpanded: true,
                  initialValue: _neighborId,
                  decoration: const InputDecoration(labelText: 'Vecino'),
                  items: [
                    const DropdownMenuItem(
                      value: _anyNeighbor,
                      child: Text(_anyNeighbor),
                    ),
                    for (final neighbor in _neighbors)
                      DropdownMenuItem(
                        value: neighbor.id,
                        child: Text(
                          neighbor.isActive
                              ? neighbor.fullName
                              : '${neighbor.fullName} (baja)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() => _neighborId = value);
                    _load();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSizes.sm),
          Wrap(
            spacing: AppSizes.sm,
            runSpacing: AppSizes.sm,
            children: [
              AppButton.secondary(
                label: _from == null
                    ? 'Desde'
                    : 'Desde ${DateFormat('d MMM', 'es_ES').format(_from!)}',
                icon: Icons.event_outlined,
                onPressed: () => _pickDate(isFrom: true),
              ),
              AppButton.secondary(
                label: _to == null
                    ? 'Hasta'
                    : 'Hasta ${DateFormat('d MMM', 'es_ES').format(_to!)}',
                icon: Icons.event_available_outlined,
                onPressed: () => _pickDate(isFrom: false),
              ),
              AppButton.primary(
                label: 'Aplicar',
                icon: Icons.search,
                onPressed: _load,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = (isFrom ? _from : _to) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
    });
    _load();
  }
}

class _ChangeLogCard extends StatelessWidget {
  final ScheduleChangeLogEntry entry;

  const _ChangeLogCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppBadge(
                label: entry.action.displayName,
                type: _badgeType(entry.action),
              ),
              const Spacer(),
              Text(
                DateFormat(
                  'd MMM yyyy · HH:mm',
                  'es_ES',
                ).format(entry.createdAt),
                style: context.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: AppSizes.sm),
          Text(_headline, style: context.textTheme.bodyLarge),
          const SizedBox(height: 2),
          Text(_shiftLabel, style: context.textTheme.bodySmall),
          if (entry.reason != null && entry.reason!.isNotEmpty) ...[
            const SizedBox(height: AppSizes.sm),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSizes.sm),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppSizes.radiusMd),
              ),
              child: Text(
                'Motivo: ${entry.reason}',
                style: context.textTheme.bodySmall,
              ),
            ),
          ],
          if (entry.violationMessages.isNotEmpty) ...[
            const SizedBox(height: AppSizes.xs),
            Text(
              'Excepción aplicada: ${entry.violationMessages.join(' · ')}',
              style: context.textTheme.bodySmall?.copyWith(
                color: AppColors.warning,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String get _headline {
    final neighbor = entry.neighborName ?? 'Una persona';
    switch (entry.action) {
      case ChangeLogAction.add:
        return '$neighbor entró en el turno';
      case ChangeLogAction.remove:
        return '$neighbor salió del turno';
      case ChangeLogAction.move:
        return '$neighbor se movió de turno';
      case ChangeLogAction.swap:
        return '$neighbor y ${entry.targetNeighborName ?? 'otra persona'} '
            'intercambiaron turno';
      case ChangeLogAction.replace:
        return '$neighbor fue sustituido'
            '${entry.targetNeighborName == null ? '' : ' por ${entry.targetNeighborName}'}';
      case ChangeLogAction.reopenAudit:
        return 'Se reabrió una auditoría';
      case ChangeLogAction.deleteShift:
        return 'Se eliminó un turno';
    }
  }

  String get _shiftLabel {
    final date = entry.shiftDate == null
        ? 'Turno sin fecha'
        : DateFormat("EEE d 'de' MMM yyyy", 'es_ES').format(entry.shiftDate!);
    final name = entry.shiftTemplateName ?? 'Turno';
    if (entry.action == ChangeLogAction.swap ||
        entry.action == ChangeLogAction.move) {
      final targetDate = entry.targetShiftDate == null
          ? ''
          : ' → ${DateFormat('d MMM', 'es_ES').format(entry.targetShiftDate!)}';
      final targetName = entry.targetShiftTemplateName ?? '';
      return '$name · $date$targetDate'
          '${targetName.isEmpty ? '' : ' · $targetName'}';
    }
    return '$name · $date';
  }

  AppBadgeType _badgeType(ChangeLogAction action) {
    switch (action) {
      case ChangeLogAction.add:
        return AppBadgeType.success;
      case ChangeLogAction.remove:
        return AppBadgeType.error;
      case ChangeLogAction.move:
      case ChangeLogAction.swap:
        return AppBadgeType.warning;
      case ChangeLogAction.replace:
        return AppBadgeType.info;
      case ChangeLogAction.reopenAudit:
        return AppBadgeType.info;
      case ChangeLogAction.deleteShift:
        return AppBadgeType.error;
    }
  }
}
