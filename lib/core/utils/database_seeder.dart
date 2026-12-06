import 'package:sqflite/sqflite.dart';

import 'package:rondon/core/utils/app_logger.dart';
import 'package:rondon/core/utils/seed_scenario.dart';
import 'package:rondon/database/app_database.dart';
import 'package:rondon/features/neighbors/domain/entities/neighbor.dart';
import 'package:rondon/features/shifts/domain/entities/shift_template.dart';

class DatabaseSeeder {
  static Future<void> load(
    SeedScenario scenario, {
    DateTime? anchor,
    bool clear = true,
  }) async {
    final db = await AppDatabase.instance.database;
    final day = _dateOnly(anchor ?? DateTime.now());

    await db.transaction((txn) async {
      if (clear) await _clearTables(txn);
      await _resetSettings(txn);
      switch (scenario) {
        case SeedScenario.demoFull:
          await _insertDemoFull(txn, day);
        case SeedScenario.edgeRest:
          await _insertEdgeRest(txn, day);
        case SeedScenario.edgeGender:
          await _insertEdgeGender(txn, day);
        case SeedScenario.edgeDeficit:
          await _insertEdgeDeficit(txn, day);
        case SeedScenario.edgeAudit:
          await _insertEdgeAudit(txn, day);
        case SeedScenario.empty:
          break;
      }
    });
    AppLogger.info('SEEDER', 'Scenario ${scenario.name} loaded');
  }

  static Future<void> seedDatabase() => load(SeedScenario.demoFull);

  static Future<void> clearDatabase() async {
    final db = await AppDatabase.instance.database;
    AppLogger.delete('SEEDER', 'Clearing all database tables...');
    await db.transaction(_clearTables);
  }

  static Future<void> _clearTables(Transaction txn) async {
    await txn.delete('schedule_change_log');
    await txn.delete('schedule_exceptions');
    await txn.delete('balance_ledger_records');
    await txn.delete('shift_assignments');
    await txn.delete('scheduled_shifts');
    await txn.delete('neighbors');
    await txn.delete('base_squads');
    await txn.delete('shift_templates');
  }

  static Future<void> _resetSettings(Transaction txn) async {
    await txn.update(
      'app_settings',
      {'value': '3'},
      where: 'key = ?',
      whereArgs: ['min_days_between_shifts'],
    );
    await txn.update(
      'app_settings',
      {'value': '1'},
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );
    await txn.update(
      'app_settings',
      {'value': '08:00'},
      where: 'key = ?',
      whereArgs: ['notification_time_morning'],
    );
    await txn.update(
      'app_settings',
      {'value': '20:00'},
      where: 'key = ?',
      whereArgs: ['notification_time_evening'],
    );
    for (final key in [
      'notifications_enabled',
      'reminder_morning_enabled',
      'reminder_evening_enabled',
    ]) {
      await txn.update(
        'app_settings',
        {'value': '1'},
        where: 'key = ?',
        whereArgs: [key],
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Demo completo
  // ---------------------------------------------------------------------------

  static Future<void> _insertDemoFull(Transaction txn, DateTime anchor) async {
    final templates = [
      const _TemplateSpec(
        'tpl-early',
        'Turno Temprano',
        '20:00',
        '00:00',
        AllowedGenderPolicy.mixed,
        3,
        1,
        1,
      ),
      const _TemplateSpec(
        'tpl-dawn',
        'Turno Madrugada',
        '00:00',
        '04:00',
        AllowedGenderPolicy.maleOnly,
        3,
        1,
        2,
      ),
      const _TemplateSpec(
        'tpl-women',
        'Turno Especial',
        '18:00',
        '22:00',
        AllowedGenderPolicy.femaleOnly,
        2,
        1,
        3,
      ),
    ];
    final templateById = {
      for (final template in templates) template.id: template,
    };

    final squads = [
      const _SquadSpec('squad-rosas', 'Cuadrilla Las Rosas', 'tpl-early'),
      const _SquadSpec('squad-plaza', 'Cuadrilla La Plaza', 'tpl-dawn'),
      const _SquadSpec('squad-olmos', 'Cuadrilla Los Olmos', 'tpl-women'),
      const _SquadSpec('squad-general', 'Rotación General', null),
      const _SquadSpec('squad-grande', 'Cuadrilla Grande', 'tpl-early'),
      const _SquadSpec('squad-empty', 'Cuadrilla Vacía', null),
    ];

    final neighbors = [
      const _NeighborSpec(
        'n-001',
        'Juan Pérez',
        'MALE',
        'ACTIVE',
        '555-1001',
        squadId: 'squad-rosas',
      ),
      const _NeighborSpec(
        'n-002',
        'Carlos Ruiz',
        'MALE',
        'ACTIVE',
        '555-1002',
        squadId: 'squad-rosas',
        balance: -2,
      ),
      const _NeighborSpec(
        'n-003',
        'Ana López',
        'FEMALE',
        'ACTIVE',
        '555-1003',
        squadId: 'squad-rosas',
        balance: 1,
      ),
      const _NeighborSpec(
        'n-004',
        'Miguel Torres',
        'MALE',
        'ACTIVE',
        '555-1004',
        squadId: 'squad-plaza',
      ),
      const _NeighborSpec(
        'n-005',
        'Pedro Gómez',
        'MALE',
        'ACTIVE',
        '555-1005',
        squadId: 'squad-plaza',
      ),
      const _NeighborSpec(
        'n-006',
        'Elena Díaz',
        'FEMALE',
        'SUPPORT',
        '555-1006',
        squadId: 'squad-plaza',
      ),
      const _NeighborSpec(
        'n-007',
        'María Sánchez',
        'FEMALE',
        'ACTIVE',
        '555-1007',
        squadId: 'squad-olmos',
      ),
      const _NeighborSpec(
        'n-008',
        'Lucía Fernández',
        'FEMALE',
        'ACTIVE',
        '555-1008',
        squadId: 'squad-olmos',
        balance: -1,
      ),
      const _NeighborSpec(
        'n-009',
        'Roberto Castro',
        'MALE',
        'ACTIVE',
        '555-1009',
        squadId: 'squad-general',
      ),
      const _NeighborSpec(
        'n-010',
        'Isabel Moreno',
        'FEMALE',
        'ACTIVE',
        '555-1010',
        squadId: 'squad-general',
      ),
      const _NeighborSpec(
        'n-011',
        'Hugo Vega',
        'MALE',
        'SUPPORT',
        '555-1011',
        squadId: 'squad-general',
      ),
      const _NeighborSpec('n-012', 'Teresa Ramos', 'FEMALE', 'ACTIVE', null),
      const _NeighborSpec(
        'n-013',
        'Francisco Molina',
        'MALE',
        'ACTIVE',
        '555-1013',
        balance: 2,
      ),
      const _NeighborSpec(
        'n-014',
        'Silvia Ortega',
        'FEMALE',
        'SUPPORT',
        '555-1014',
      ),
      const _NeighborSpec(
        'n-015',
        'Antonio Delgado',
        'MALE',
        'ACTIVE',
        '555-1015',
        squadId: 'squad-grande',
      ),
      const _NeighborSpec(
        'n-016',
        'Rosa Luna',
        'FEMALE',
        'ACTIVE',
        '555-1016',
        squadId: 'squad-grande',
        balance: -1,
      ),
      const _NeighborSpec(
        'n-017',
        'Daniel Medina',
        'MALE',
        'ACTIVE',
        '555-1017',
        squadId: 'squad-grande',
      ),
      const _NeighborSpec(
        'n-018',
        'Carmen Navarro',
        'FEMALE',
        'ACTIVE',
        '555-1018',
        squadId: 'squad-grande',
      ),
      const _NeighborSpec('n-019', 'Pablo Reyes', 'MALE', 'ACTIVE', '555-1019'),
      const _NeighborSpec('n-020', 'Marta Gil', 'FEMALE', 'ACTIVE', '555-1020'),
      const _NeighborSpec(
        'n-021',
        'Andrés Romero',
        'MALE',
        'SUPPORT',
        '555-1021',
      ),
      const _NeighborSpec(
        'n-022',
        'Clara Vidal',
        'FEMALE',
        'ACTIVE',
        '555-1022',
        active: false,
        notes: 'Baja temporal',
      ),
      const _NeighborSpec(
        'n-023',
        'Sergio Blanco',
        'MALE',
        'ACTIVE',
        '555-1023',
        notes: 'Vecino de interés',
      ),
      const _NeighborSpec(
        'n-024',
        'Laura Serrano',
        'FEMALE',
        'ACTIVE',
        '555-1024',
      ),
      const _NeighborSpec(
        'n-025',
        'Eva Romero',
        'FEMALE',
        'ACTIVE',
        '555-1025',
      ),
      const _NeighborSpec('n-026', 'Iván Santos', 'MALE', 'ACTIVE', '555-1026'),
      const _NeighborSpec(
        'n-027',
        'Noelia Cruz',
        'FEMALE',
        'ACTIVE',
        '555-1027',
      ),
      const _NeighborSpec(
        'n-028',
        'Óscar Méndez',
        'MALE',
        'ACTIVE',
        '555-1028',
      ),
      const _NeighborSpec(
        'n-029',
        'Paula Iglesias',
        'FEMALE',
        'ACTIVE',
        '555-1029',
      ),
      const _NeighborSpec('n-030', 'Raúl Cano', 'MALE', 'ACTIVE', '555-1030'),
    ];
    final neighborById = {
      for (final neighbor in neighbors) neighbor.id: neighbor,
    };

    await _insertCatalog(
      txn,
      templates: templates,
      squads: squads,
      neighbors: neighbors,
    );

    final shifts = [
      _ShiftSpec(
        offset: -2,
        templateId: 'tpl-early',
        status: 'AUDITADO',
        assignments: [
          const _AssignmentSpec('n-001', 'PRESENTE'),
          const _AssignmentSpec('n-002', 'FALTA'),
          const _AssignmentSpec('n-003', 'PRESENTE'),
          const _AssignmentSpec(
            'n-009',
            'PRESENTE',
            isSubstitute: true,
            substituteFor: 'n-002',
          ),
        ],
        ledger: [
          const _LedgerSpec('n-002', -1, 'INASISTENCIA'),
          const _LedgerSpec('n-009', 1, 'COBERTURA_VOLUNTARIA'),
        ],
      ),
      _ShiftSpec(
        offset: -1,
        templateId: 'tpl-early',
        status: 'AUDITADO',
        assignments: [
          const _AssignmentSpec('n-025', 'PRESENTE'),
          const _AssignmentSpec('n-026', 'PRESENTE'),
          const _AssignmentSpec('n-027', 'PRESENTE'),
        ],
      ),
      _ShiftSpec(
        offset: -1,
        templateId: 'tpl-dawn',
        status: 'AUDITADO',
        assignments: [
          const _AssignmentSpec('n-004', 'PRESENTE'),
          const _AssignmentSpec('n-005', 'PRESENTE'),
          const _AssignmentSpec('n-006', 'PRESENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-early',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-010', 'PENDIENTE'),
          const _AssignmentSpec('n-012', 'PENDIENTE'),
          const _AssignmentSpec('n-013', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-dawn',
        status: 'DEFICIT_OPERATIVO',
        assignments: [
          const _AssignmentSpec('n-014', 'PENDIENTE'),
          const _AssignmentSpec('n-015', 'PENDIENTE'),
          const _AssignmentSpec('n-021', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-women',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-007', 'PENDIENTE'),
          const _AssignmentSpec('n-008', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 1,
        templateId: 'tpl-early',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-016', 'PENDIENTE'),
          const _AssignmentSpec('n-017', 'PENDIENTE'),
          const _AssignmentSpec('n-018', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 1,
        templateId: 'tpl-dawn',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-019', 'PENDIENTE'),
          const _AssignmentSpec('n-020', 'PENDIENTE'),
          const _AssignmentSpec('n-023', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 2,
        templateId: 'tpl-early',
        status: 'DEFICIT_OPERATIVO',
        assignments: [
          const _AssignmentSpec('n-009', 'PENDIENTE'),
          const _AssignmentSpec('n-011', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 3,
        templateId: 'tpl-women',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-003', 'PENDIENTE'),
          const _AssignmentSpec('n-006', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 5,
        templateId: 'tpl-early',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-004', 'PENDIENTE'),
          const _AssignmentSpec('n-005', 'PENDIENTE'),
          const _AssignmentSpec('n-010', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 10,
        templateId: 'tpl-early',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-001', 'PENDIENTE'),
          const _AssignmentSpec('n-002', 'PENDIENTE'),
          const _AssignmentSpec('n-003', 'PENDIENTE'),
        ],
      ),
    ];

    for (final shift in shifts) {
      await _insertShiftSpec(txn, anchor, shift, templateById, neighborById);
    }
  }

  // ---------------------------------------------------------------------------
  // Escenarios de borde
  // ---------------------------------------------------------------------------

  static Future<void> _insertEdgeRest(Transaction txn, DateTime anchor) async {
    const templates = [
      _TemplateSpec(
        'tpl-edge',
        'Turno Borde',
        '20:00',
        '00:00',
        AllowedGenderPolicy.mixed,
        2,
        1,
        1,
      ),
      _TemplateSpec(
        'tpl-edge-alt',
        'Turno Borde Alt',
        '00:00',
        '04:00',
        AllowedGenderPolicy.mixed,
        1,
        1,
        2,
      ),
    ];
    const neighbors = [
      _NeighborSpec('n-r1', 'Borde Uno', 'MALE', 'ACTIVE', '555-2001'),
      _NeighborSpec('n-r2', 'Borde Dos', 'MALE', 'ACTIVE', '555-2002'),
      _NeighborSpec('n-r3', 'Borde Tres', 'FEMALE', 'ACTIVE', '555-2003'),
      _NeighborSpec('n-r4', 'Borde Cuatro', 'MALE', 'ACTIVE', '555-2004'),
      _NeighborSpec('n-r5', 'Borde Cinco', 'FEMALE', 'ACTIVE', '555-2005'),
      _NeighborSpec('n-r6', 'Borde Seis', 'MALE', 'ACTIVE', '555-2006'),
    ];
    await _insertCatalog(
      txn,
      templates: templates,
      squads: const [],
      neighbors: neighbors,
    );

    final templateById = {
      for (final template in templates) template.id: template,
    };
    final neighborById = {
      for (final neighbor in neighbors) neighbor.id: neighbor,
    };
    final shifts = [
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-edge',
        status: 'PLANIFICADO',
        assignments: [const _AssignmentSpec('n-r1', 'PENDIENTE')],
      ),
      _ShiftSpec(
        offset: 1,
        templateId: 'tpl-edge',
        status: 'PLANIFICADO',
        assignments: [const _AssignmentSpec('n-r2', 'PENDIENTE')],
      ),
      _ShiftSpec(
        offset: 2,
        templateId: 'tpl-edge',
        status: 'PLANIFICADO',
        assignments: [const _AssignmentSpec('n-r3', 'PENDIENTE')],
      ),
      _ShiftSpec(
        offset: 3,
        templateId: 'tpl-edge',
        status: 'PLANIFICADO',
        assignments: [const _AssignmentSpec('n-r4', 'PENDIENTE')],
      ),
      _ShiftSpec(
        offset: 4,
        templateId: 'tpl-edge',
        status: 'PLANIFICADO',
        assignments: [const _AssignmentSpec('n-r5', 'PENDIENTE')],
      ),
      _ShiftSpec(
        offset: 2,
        templateId: 'tpl-edge-alt',
        status: 'PLANIFICADO',
        assignments: [const _AssignmentSpec('n-r6', 'FALTA')],
        ledger: [const _LedgerSpec('n-r6', -1, 'INASISTENCIA')],
      ),
    ];
    for (final shift in shifts) {
      await _insertShiftSpec(txn, anchor, shift, templateById, neighborById);
    }
  }

  static Future<void> _insertEdgeGender(
    Transaction txn,
    DateTime anchor,
  ) async {
    const templates = [
      _TemplateSpec(
        'tpl-women',
        'Solo Mujeres',
        '18:00',
        '22:00',
        AllowedGenderPolicy.femaleOnly,
        2,
        1,
        1,
      ),
      _TemplateSpec(
        'tpl-men',
        'Solo Hombres',
        '00:00',
        '04:00',
        AllowedGenderPolicy.maleOnly,
        2,
        1,
        2,
      ),
      _TemplateSpec(
        'tpl-mixed',
        'Mixto',
        '20:00',
        '00:00',
        AllowedGenderPolicy.mixed,
        2,
        1,
        3,
      ),
    ];
    const neighbors = [
      _NeighborSpec('n-g1', 'Hombre Activo', 'MALE', 'ACTIVE', '555-3001'),
      _NeighborSpec('n-g2', 'Mujer Activa', 'FEMALE', 'ACTIVE', '555-3002'),
      _NeighborSpec('n-g3', 'Mujer Apoyo', 'FEMALE', 'SUPPORT', '555-3003'),
      _NeighborSpec('n-g4', 'Hombre Apoyo', 'MALE', 'SUPPORT', '555-3004'),
    ];
    await _insertCatalog(
      txn,
      templates: templates,
      squads: const [],
      neighbors: neighbors,
    );

    final templateById = {
      for (final template in templates) template.id: template,
    };
    final neighborById = {
      for (final neighbor in neighbors) neighbor.id: neighbor,
    };
    final shifts = [
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-women',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-g2', 'PENDIENTE'),
          const _AssignmentSpec('n-g3', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 1,
        templateId: 'tpl-men',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-g1', 'PENDIENTE'),
          const _AssignmentSpec('n-g2', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 2,
        templateId: 'tpl-mixed',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-g1', 'PENDIENTE'),
          const _AssignmentSpec('n-g2', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 4,
        templateId: 'tpl-women',
        status: 'PLANIFICADO',
        assignments: const [],
      ),
      _ShiftSpec(
        offset: 5,
        templateId: 'tpl-men',
        status: 'PLANIFICADO',
        assignments: const [],
      ),
    ];
    for (final shift in shifts) {
      await _insertShiftSpec(txn, anchor, shift, templateById, neighborById);
    }
  }

  static Future<void> _insertEdgeDeficit(
    Transaction txn,
    DateTime anchor,
  ) async {
    const templates = [
      _TemplateSpec(
        'tpl-def',
        'Turno Déficit',
        '20:00',
        '00:00',
        AllowedGenderPolicy.mixed,
        3,
        2,
        1,
      ),
    ];
    const neighbors = [
      _NeighborSpec('n-d1', 'Activo Único', 'MALE', 'ACTIVE', '555-4001'),
      _NeighborSpec('n-d2', 'Apoyo Uno', 'FEMALE', 'SUPPORT', '555-4002'),
      _NeighborSpec('n-d3', 'Apoyo Dos', 'MALE', 'SUPPORT', '555-4003'),
      _NeighborSpec(
        'n-d4',
        'Inactivo',
        'MALE',
        'ACTIVE',
        '555-4004',
        active: false,
      ),
    ];
    await _insertCatalog(
      txn,
      templates: templates,
      squads: const [],
      neighbors: neighbors,
    );
    await txn.update(
      'app_settings',
      {'value': '0'},
      where: 'key = ?',
      whereArgs: ['allow_under_quota'],
    );

    final templateById = {
      for (final template in templates) template.id: template,
    };
    final neighborById = {
      for (final neighbor in neighbors) neighbor.id: neighbor,
    };
    final shifts = [
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-def',
        status: 'DEFICIT_OPERATIVO',
        assignments: [
          const _AssignmentSpec('n-d2', 'PENDIENTE'),
          const _AssignmentSpec('n-d3', 'PENDIENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 1,
        templateId: 'tpl-def',
        status: 'DEFICIT_OPERATIVO',
        assignments: const [],
      ),
      _ShiftSpec(
        offset: 2,
        templateId: 'tpl-def',
        status: 'DEFICIT_OPERATIVO',
        assignments: [const _AssignmentSpec('n-d1', 'PENDIENTE')],
      ),
    ];
    for (final shift in shifts) {
      await _insertShiftSpec(txn, anchor, shift, templateById, neighborById);
    }
  }

  static Future<void> _insertEdgeAudit(Transaction txn, DateTime anchor) async {
    const templates = [
      _TemplateSpec(
        'tpl-audit',
        'Turno Auditoría',
        '20:00',
        '00:00',
        AllowedGenderPolicy.mixed,
        2,
        1,
        1,
      ),
    ];
    const neighbors = [
      _NeighborSpec('n-a1', 'Auditado Uno', 'MALE', 'ACTIVE', '555-5001'),
      _NeighborSpec('n-a2', 'Auditado Dos', 'FEMALE', 'ACTIVE', '555-5002'),
      _NeighborSpec('n-a3', 'Sustituto Tres', 'MALE', 'ACTIVE', '555-5003'),
    ];
    await _insertCatalog(
      txn,
      templates: templates,
      squads: const [],
      neighbors: neighbors,
    );

    final templateById = {
      for (final template in templates) template.id: template,
    };
    final neighborById = {
      for (final neighbor in neighbors) neighbor.id: neighbor,
    };
    final shifts = [
      _ShiftSpec(
        offset: -2,
        templateId: 'tpl-audit',
        status: 'AUDITADO',
        assignments: [
          const _AssignmentSpec('n-a1', 'PRESENTE'),
          const _AssignmentSpec('n-a2', 'FALTA'),
          const _AssignmentSpec(
            'n-a3',
            'PRESENTE',
            isSubstitute: true,
            substituteFor: 'n-a2',
          ),
        ],
        ledger: [
          const _LedgerSpec('n-a2', -1, 'INASISTENCIA'),
          const _LedgerSpec('n-a3', 1, 'COBERTURA_VOLUNTARIA'),
        ],
      ),
      _ShiftSpec(
        offset: -1,
        templateId: 'tpl-audit',
        status: 'AUDITADO',
        assignments: [
          const _AssignmentSpec('n-a1', 'PRESENTE'),
          const _AssignmentSpec('n-a3', 'PRESENTE'),
        ],
      ),
      _ShiftSpec(
        offset: 0,
        templateId: 'tpl-audit',
        status: 'PLANIFICADO',
        assignments: [
          const _AssignmentSpec('n-a1', 'PENDIENTE'),
          const _AssignmentSpec('n-a2', 'PENDIENTE'),
        ],
      ),
    ];
    for (final shift in shifts) {
      await _insertShiftSpec(txn, anchor, shift, templateById, neighborById);
    }
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static Future<void> _insertCatalog(
    Transaction txn, {
    required List<_TemplateSpec> templates,
    required List<_SquadSpec> squads,
    required List<_NeighborSpec> neighbors,
  }) async {
    for (final template in templates) {
      await txn.insert('shift_templates', {
        'id': template.id,
        'name': template.name,
        'start_time': template.start,
        'end_time': template.end,
        'allowed_gender': template.policy.value,
        'target_quota': template.quota,
        'min_active_profiles': template.minActive,
        'display_order': template.order,
        'is_active': 1,
      });
    }

    for (final squad in squads) {
      await txn.insert('base_squads', {
        'id': squad.id,
        'name': squad.name,
        'shift_template_id': squad.templateId,
      });
    }

    for (final neighbor in neighbors) {
      await txn.insert('neighbors', {
        'id': neighbor.id,
        'full_name': neighbor.name,
        'phone': neighbor.phone,
        'gender': neighbor.gender,
        'operational_profile': neighbor.profile,
        'base_squad_id': neighbor.squadId,
        'balance': 0,
        'is_active': neighbor.active ? 1 : 0,
        'notes': neighbor.notes,
      });
      if (neighbor.balance != 0) {
        await txn.insert('balance_ledger_records', {
          'id': 'ledger-initial-${neighbor.id}',
          'neighbor_id': neighbor.id,
          'scheduled_shift_id': null,
          'delta': neighbor.balance,
          'reason': 'AJUSTE_MANUAL_ADMIN',
          'notes': 'Saldo inicial del escenario',
        });
      }
    }
  }

  static Future<void> _insertShiftSpec(
    Transaction txn,
    DateTime anchor,
    _ShiftSpec spec,
    Map<String, _TemplateSpec> templateById,
    Map<String, _NeighborSpec> neighborById,
  ) async {
    final template = templateById[spec.templateId];
    if (template == null) {
      throw StateError('Unknown template ${spec.templateId}');
    }
    final baseDate = _dateOnly(anchor);
    final date = _dateString(
      DateTime(baseDate.year, baseDate.month, baseDate.day + spec.offset),
    );
    final shiftId = _shiftId(spec.offset, spec.templateId);

    var effectiveCount = 0;
    var activeCount = 0;
    for (final assignment in spec.assignments) {
      final neighbor = neighborById[assignment.neighborId];
      if (neighbor == null) {
        throw StateError('Unknown neighbor ${assignment.neighborId}');
      }
      if (assignment.status == 'FALTA') continue;
      effectiveCount++;
      if (_effectiveProfile(template, neighbor) == OperationalProfile.active) {
        activeCount++;
      }
    }
    final status = spec.status == 'AUDITADO'
        ? 'AUDITADO'
        : effectiveCount >= template.quota && activeCount >= template.minActive
        ? 'PLANIFICADO'
        : 'DEFICIT_OPERATIVO';

    await txn.insert('scheduled_shifts', {
      'id': shiftId,
      'date': date,
      'shift_template_id': spec.templateId,
      'template_name': template.name,
      'start_time': template.start,
      'end_time': template.end,
      'target_quota': template.quota,
      'min_active_profiles': template.minActive,
      'allowed_gender': template.policy.value,
      'display_order': template.order,
      'status': status,
    });

    for (final assignment in spec.assignments) {
      final neighbor = neighborById[assignment.neighborId];
      if (neighbor == null) {
        throw StateError('Unknown neighbor ${assignment.neighborId}');
      }
      final profile = _effectiveProfile(template, neighbor);
      await txn.insert('shift_assignments', {
        'id': 'assignment-$shiftId-${assignment.neighborId}',
        'scheduled_shift_id': shiftId,
        'neighbor_id': assignment.neighborId,
        'is_substitute': assignment.isSubstitute ? 1 : 0,
        'substitute_for_neighbor_id': assignment.substituteFor,
        'attendance_status': assignment.status,
        'effective_operational_profile': profile.value,
        'balance_impacted': assignment.status == 'PENDIENTE' ? 0 : 1,
      });
    }

    for (final ledger in spec.ledger) {
      await txn.insert('balance_ledger_records', {
        'id': 'ledger-$shiftId-${ledger.neighborId}-${ledger.delta}',
        'neighbor_id': ledger.neighborId,
        'scheduled_shift_id': shiftId,
        'delta': ledger.delta,
        'reason': ledger.reason,
      });
    }
  }

  static OperationalProfile _effectiveProfile(
    _TemplateSpec template,
    _NeighborSpec neighbor,
  ) {
    if (template.policy == AllowedGenderPolicy.maleOnly &&
        neighbor.gender == 'FEMALE') {
      return OperationalProfile.support;
    }
    return neighbor.profile == 'SUPPORT'
        ? OperationalProfile.support
        : OperationalProfile.active;
  }

  static String _shiftId(int offset, String templateId) {
    final sign = offset < 0 ? 'm' : 'p';
    return 'shift-$sign${offset.abs()}-$templateId';
  }

  static DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String _dateString(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

class _TemplateSpec {
  final String id;
  final String name;
  final String start;
  final String end;
  final AllowedGenderPolicy policy;
  final int quota;
  final int minActive;
  final int order;

  const _TemplateSpec(
    this.id,
    this.name,
    this.start,
    this.end,
    this.policy,
    this.quota,
    this.minActive,
    this.order,
  );
}

class _SquadSpec {
  final String id;
  final String name;
  final String? templateId;

  const _SquadSpec(this.id, this.name, this.templateId);
}

class _NeighborSpec {
  final String id;
  final String name;
  final String gender;
  final String profile;
  final String? phone;
  final String? squadId;
  final String? notes;
  final int balance;
  final bool active;

  const _NeighborSpec(
    this.id,
    this.name,
    this.gender,
    this.profile,
    this.phone, {
    this.squadId,
    this.notes,
    this.balance = 0,
    this.active = true,
  });
}

class _ShiftSpec {
  final int offset;
  final String templateId;
  final String status;
  final List<_AssignmentSpec> assignments;
  final List<_LedgerSpec> ledger;

  const _ShiftSpec({
    required this.offset,
    required this.templateId,
    required this.status,
    required this.assignments,
    this.ledger = const [],
  });
}

class _AssignmentSpec {
  final String neighborId;
  final String status;
  final bool isSubstitute;
  final String? substituteFor;

  const _AssignmentSpec(
    this.neighborId,
    this.status, {
    this.isSubstitute = false,
    this.substituteFor,
  });
}

class _LedgerSpec {
  final String neighborId;
  final int delta;
  final String reason;

  const _LedgerSpec(this.neighborId, this.delta, this.reason);
}
