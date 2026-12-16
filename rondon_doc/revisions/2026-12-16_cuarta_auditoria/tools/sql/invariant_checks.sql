-- ============================================================================
-- Rondón v9 · Comprobaciones de invariantes para la cuarta auditoría
-- ============================================================================
-- Ejecutar sobre una COPIA de rondon.db en modo lectura.
-- Las consultas 1-16 deben devolver 0 filas.
-- Las consultas 17-20 son informativas.
-- ============================================================================

PRAGMA foreign_key_check;

-- 1. Balance materializado == suma del ledger (detecta T4-01).
SELECT n.id, n.full_name, n.balance, COALESCE(SUM(l.delta), 0) AS ledger_sum
FROM neighbors n
LEFT JOIN balance_ledger_records l ON l.neighbor_id = n.id
GROUP BY n.id, n.full_name, n.balance
HAVING n.balance != COALESCE(SUM(l.delta), 0);

-- 2. Triggers del ledger ausentes (T4-01 en bases migradas).
SELECT expected.name AS missing_trigger
FROM (
  SELECT 'trg_ledger_ai' AS name
  UNION ALL SELECT 'trg_ledger_ad'
  UNION ALL SELECT 'trg_ledger_au'
) expected
LEFT JOIN sqlite_master m
  ON m.type = 'trigger' AND m.name = expected.name
WHERE m.name IS NULL;

-- 3. Índices esperados ausentes (T4-01).
SELECT expected.name AS missing_index
FROM (
  SELECT 'idx_shifts_date' AS name
  UNION ALL SELECT 'idx_shifts_date_template'
  UNION ALL SELECT 'idx_assignments_neighbor'
  UNION ALL SELECT 'idx_assignments_shift'
  UNION ALL SELECT 'idx_assignments_neighbor_shift'
  UNION ALL SELECT 'idx_neighbors_balance'
  UNION ALL SELECT 'idx_neighbors_active'
  UNION ALL SELECT 'idx_ledger_neighbor'
  UNION ALL SELECT 'idx_ledger_shift'
  UNION ALL SELECT 'idx_exceptions_unique'
) expected
LEFT JOIN sqlite_master m
  ON m.type = 'index' AND m.name = expected.name
WHERE m.name IS NULL;

-- 4. Auditoría cerrada con asignaciones pendientes (T-01).
SELECT s.id, s.date, a.neighbor_id, a.attendance_status
FROM scheduled_shifts s
JOIN shift_assignments a ON a.scheduled_shift_id = s.id
WHERE s.status = 'AUDITADO' AND a.attendance_status = 'PENDIENTE';

-- 5. Doble reserva efectiva por vecino y fecha.
SELECT a.neighbor_id, s.date, COUNT(*) AS effective, GROUP_CONCAT(s.id) AS shifts
FROM shift_assignments a
JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
WHERE a.attendance_status != 'FALTA'
GROUP BY a.neighbor_id, s.date
HAVING COUNT(*) > 1;

-- 6. Sobre cupo efectivo.
SELECT s.id, s.date, COALESCE(s.target_quota, t.target_quota) AS quota,
       COUNT(a.id) AS effective
FROM scheduled_shifts s
JOIN shift_templates t ON t.id = s.shift_template_id
JOIN shift_assignments a
  ON a.scheduled_shift_id = s.id AND a.attendance_status != 'FALTA'
GROUP BY s.id, s.date, quota
HAVING COUNT(a.id) > quota;

-- 7. Status almacenado vs cobertura derivada de la foto de plantilla.
WITH cover AS (
  SELECT s.id, s.date, s.status,
         COALESCE(s.target_quota, t.target_quota) AS quota,
         COALESCE(s.min_active_profiles, t.min_active_profiles) AS min_active,
         SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                  THEN 1 ELSE 0 END) AS effective,
         SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                        AND a.effective_operational_profile = 'ACTIVE'
                  THEN 1 ELSE 0 END) AS active
  FROM scheduled_shifts s
  JOIN shift_templates t ON t.id = s.shift_template_id
  LEFT JOIN shift_assignments a ON a.scheduled_shift_id = s.id
  GROUP BY s.id, s.date, s.status, quota, min_active
)
SELECT *
FROM cover
WHERE (status = 'DEFICIT_OPERATIVO'
       AND effective >= quota AND active >= min_active)
   OR (status IN ('PLANIFICADO', 'REPLANIFICADO')
       AND (effective < quota OR active < min_active));

-- 8. Turnos sin foto completa de plantilla.
SELECT id, date, template_name, start_time, end_time, target_quota,
       min_active_profiles, allowed_gender
FROM scheduled_shifts
WHERE template_name IS NULL OR start_time IS NULL OR end_time IS NULL
   OR target_quota IS NULL OR min_active_profiles IS NULL
   OR allowed_gender IS NULL;

-- 9. Ajustes de notificación ausentes.
SELECT expected.key
FROM (
  SELECT 'notifications_enabled' AS key
  UNION ALL SELECT 'reminder_morning_enabled'
  UNION ALL SELECT 'reminder_evening_enabled'
) expected
LEFT JOIN app_settings actual ON actual.key = expected.key
WHERE actual.key IS NULL;

-- 10. Descanso mínimo inválido (debe ser >= 1).
SELECT key, value FROM app_settings
WHERE key = 'min_days_between_shifts' AND CAST(value AS INTEGER) < 1;

-- 11. Excepciones duplicadas exactas para la misma fecha y alcance (T4-02).
SELECT date, shift_template_id, COUNT(*) AS total
FROM schedule_exceptions
GROUP BY date, COALESCE(shift_template_id, '*')
HAVING COUNT(*) > 1;

-- 12. Excepción global + específica en la misma fecha (T-06/T4-02).
SELECT date, COUNT(*) AS total
FROM schedule_exceptions
GROUP BY date
HAVING SUM(CASE WHEN shift_template_id IS NULL THEN 1 ELSE 0 END) > 0
   AND SUM(CASE WHEN shift_template_id IS NOT NULL THEN 1 ELSE 0 END) > 0;

-- 13. Excepción que deja un turno existente (T-05).
SELECT e.id AS exception_id, s.id AS shift_id, s.date
FROM schedule_exceptions e
JOIN scheduled_shifts s ON s.date = e.date
  AND (e.shift_template_id IS NULL OR e.shift_template_id = s.shift_template_id);

-- 14. Snapshot de orden v9 ausente.
SELECT id, date, shift_template_id
FROM scheduled_shifts
WHERE display_order IS NULL;

-- 15. Change log v9 sin snapshot de turno cuando sí tiene shift_id.
SELECT id, action, shift_id
FROM schedule_change_log
WHERE shift_id IS NOT NULL
  AND shift_snapshot_id IS NULL;

-- 16. Ledger con turno inexistente (restore/migración inconsistente).
SELECT l.id, l.neighbor_id, l.scheduled_shift_id
FROM balance_ledger_records l
LEFT JOIN scheduled_shifts s ON s.id = l.scheduled_shift_id
WHERE l.scheduled_shift_id IS NOT NULL AND s.id IS NULL;

-- 17. Informativo: asignaciones pendientes con ledger no nulo.
WITH ledger AS (
  SELECT scheduled_shift_id, neighbor_id, SUM(delta) AS net
  FROM balance_ledger_records
  GROUP BY scheduled_shift_id, neighbor_id
)
SELECT a.id, a.scheduled_shift_id, a.neighbor_id, a.attendance_status,
       a.balance_impacted, l.net
FROM shift_assignments a
JOIN ledger l
  ON l.scheduled_shift_id = a.scheduled_shift_id
 AND l.neighbor_id = a.neighbor_id
WHERE a.attendance_status = 'PENDIENTE' AND l.net != 0;

-- 18. Informativo: posibles impactos duplicados del mismo turno/vecino (T4-04).
SELECT neighbor_id, scheduled_shift_id, reason, delta, COUNT(*) AS rows
FROM balance_ledger_records
WHERE scheduled_shift_id IS NOT NULL
GROUP BY neighbor_id, scheduled_shift_id, reason, delta
HAVING COUNT(*) > 1;

-- 19. Informativo: asignación decidida sin haber impactado balance.
SELECT a.id, a.scheduled_shift_id, a.neighbor_id, a.attendance_status,
       a.balance_impacted
FROM shift_assignments a
WHERE a.attendance_status != 'PENDIENTE' AND a.balance_impacted = 0;

-- 20. Informativo: total de pendientes y rango de fechas.
SELECT COUNT(*) AS pending_total,
       MIN(s.date) AS oldest,
       MAX(s.date) AS newest
FROM scheduled_shifts s
WHERE s.status != 'AUDITADO'
  AND s.date <= date('now', 'localtime');
