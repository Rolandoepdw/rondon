enum SeedScenario {
  demoFull,
  edgeRest,
  edgeGender,
  edgeDeficit,
  edgeAudit,
  empty,
}

extension SeedScenarioX on SeedScenario {
  String get label {
    switch (this) {
      case SeedScenario.demoFull:
        return 'Demo completo';
      case SeedScenario.edgeRest:
        return 'Descanso (bordes)';
      case SeedScenario.edgeGender:
        return 'Género y perfiles';
      case SeedScenario.edgeDeficit:
        return 'Déficit y seguridad';
      case SeedScenario.edgeAudit:
        return 'Auditoría y ledger';
      case SeedScenario.empty:
        return 'Vacío';
    }
  }

  String get description {
    switch (this) {
      case SeedScenario.demoFull:
        return '24 vecinos, cuadrillas, turnos pasados y futuros, audiencias, déficit y casos de intercambio.';
      case SeedScenario.edgeRest:
        return 'Fechas en el borde del descanso mínimo y una falta que libera la fecha.';
      case SeedScenario.edgeGender:
        return 'Turnos de solo mujeres, solo hombres y mixtos, con refuerzo femenino.';
      case SeedScenario.edgeDeficit:
        return 'Turnos sin activos, sin asignaciones y con under-quota desactivado.';
      case SeedScenario.edgeAudit:
        return 'Turnos auditados con ausencia, sustituto y ledger ya impactado.';
      case SeedScenario.empty:
        return 'Base operativa vacía para probar estados vacíos y onboarding.';
    }
  }
}
