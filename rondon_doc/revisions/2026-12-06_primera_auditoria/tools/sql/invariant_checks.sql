-- ============================================================================
-- Rondón · Comprobaciones de invariantes sobre una base de datos existente
-- ============================================================================
-- Uso:
--   1. Copia rondon.db (o ábrela en modo solo lectura).
--   2. Ejecuta este script con sqlite3, DB Browser for SQLite o similar.
--   3. Cada consulta debe devolver 0 filas. Cualquier fila es una anomalía.
--
-- No modifica datos: todas las consultas son SELECT/PRAGMA.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. Integridad referencial declarada
-- ----------------------------------------------------------------------------
PRAGMA foreign_key_check;  -- 0 filas = OK

-- ----------------------------------------------------------------------------
-- 1. El balance materializado debe ser exactamente la suma del ledger.
--    Si falla: edición de vecino con balance obsoleto, trigger roto, importación
--    manual o borrado/actualización de ledger fuera de la app.
-- ----------------------------------------------------------------------------
SELECT
  n.id            AS neighbor_id,
  n.full_name,
  n.balance       AS stored_balance,
  COALESCE(SUM(l.delta), 0) AS ledger_sum,
  n.balance - COALESCE(SUM(l.delta), 0) AS drift
FROM neighbors n
LEFT JOIN balance_ledger_records l ON l.neighbor_id = n.id
GROUP BY n.id, n.full_name, n.balance
HAVING n.balance != COALESCE(SUM(l.delta), 0);

-- ----------------------------------------------------------------------------
-- 2. Una auditoría cerrada no puede dejar asignaciones PENDIENTE.
--    Si falla: auditoría parcial; la asignación queda bloqueada para siempre.
-- ----------------------------------------------------------------------------
SELECT
  s.id AS shift_id,
  s.date,
  s.shift_template_id,
  a.neighbor_id,
  a.attendance_status
FROM scheduled_shifts s
JOIN shift_assignments a ON a.scheduled_shift_id = s.id
WHERE s.status = 'AUDITADO'
  AND a.attendance_status = 'PENDIENTE';

-- ----------------------------------------------------------------------------
-- 3. Una persona no puede tener dos asignaciones efectivas el mismo día.
--    Se excluyen las FALTAS porque una ausencia libera la fecha.
--    Si falla: doble reserva (bug de disponibilidad, edición manual con override
--    o datos importados).
-- ----------------------------------------------------------------------------
SELECT
  a.neighbor_id,
  s.date,
  COUNT(*) AS effective_assignments,
  GROUP_CONCAT(s.id) AS shift_ids
FROM shift_assignments a
JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
WHERE a.attendance_status != 'FALTA'
GROUP BY a.neighbor_id, s.date
HAVING COUNT(*) > 1;

-- ----------------------------------------------------------------------------
-- 4. Ningún turno puede superar su cupo efectivo.
-- ----------------------------------------------------------------------------
SELECT
  s.id AS shift_id,
  s.date,
  t.target_quota,
  COUNT(a.id) AS effective_assignments
FROM scheduled_shifts s
JOIN shift_templates t ON t.id = s.shift_template_id
JOIN shift_assignments a
  ON a.scheduled_shift_id = s.id
 AND a.attendance_status != 'FALTA'
GROUP BY s.id, s.date, t.target_quota
HAVING COUNT(a.id) > t.target_quota;

-- ----------------------------------------------------------------------------
-- 5. El status almacenado debe coincidir con la cobertura derivada.
--    Si falla: status obsoleto tras editar plantilla, sembrar datos o cambiar
--    asignaciones por una vía que no recalcula.
-- ----------------------------------------------------------------------------
WITH coverage AS (
  SELECT
    s.id AS shift_id,
    s.date,
    s.status,
    t.target_quota,
    t.min_active_profiles,
    SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
             THEN 1 ELSE 0 END) AS effective,
    SUM(CASE WHEN a.id IS NOT NULL AND a.attendance_status != 'FALTA'
                  AND a.effective_operational_profile = 'ACTIVE'
             THEN 1 ELSE 0 END) AS active
  FROM scheduled_shifts s
  JOIN shift_templates t ON t.id = s.shift_template_id
  LEFT JOIN shift_assignments a ON a.scheduled_shift_id = s.id
  GROUP BY s.id, s.date, s.status, t.target_quota, t.min_active_profiles
)
SELECT *
FROM coverage
WHERE (status = 'DEFICIT_OPERATIVO'
       AND effective >= target_quota
       AND active >= min_active_profiles)
   OR (status IN ('PLANIFICADO', 'REPLANIFICADO')
       AND (effective < target_quota OR active < min_active_profiles));

-- ----------------------------------------------------------------------------
-- 6. Turnos auditados con fecha futura (no debería ocurrir si se audita al
--    terminar la guardia).
-- ----------------------------------------------------------------------------
SELECT id, date, status
FROM scheduled_shifts
WHERE status = 'AUDITADO'
  AND date > date('now');

-- ----------------------------------------------------------------------------
-- 7. Vecinos inactivos con asignaciones efectivas futuras sin auditar.
--    No es corrupción, pero requiere decisión: reemplazar o reactivar.
-- ----------------------------------------------------------------------------
SELECT
  s.id AS shift_id,
  s.date,
  a.neighbor_id,
  n.full_name
FROM shift_assignments a
JOIN neighbors n ON n.id = a.neighbor_id
JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
WHERE n.is_active = 0
  AND a.attendance_status != 'FALTA'
  AND s.date >= date('now')
  AND s.status != 'AUDITADO';

-- ----------------------------------------------------------------------------
-- 8. Forma de los refuerzos (el CHECK de la tabla debería impedirlo).
-- ----------------------------------------------------------------------------
SELECT *
FROM shift_assignments
WHERE (is_substitute = 0 AND substitute_for_neighbor_id IS NOT NULL)
   OR (is_substitute = 1 AND substitute_for_neighbor_id IS NULL);

-- ----------------------------------------------------------------------------
-- 9. Ledger huérfano o log de cambios huérfano.
-- ----------------------------------------------------------------------------
SELECT l.*
FROM balance_ledger_records l
LEFT JOIN neighbors n ON n.id = l.neighbor_id
WHERE n.id IS NULL;

SELECT c.*
FROM schedule_change_log c
LEFT JOIN scheduled_shifts s ON s.id = c.shift_id
WHERE s.id IS NULL;

-- ----------------------------------------------------------------------------
-- 10. Plantillas con configuración imposible o sospechosa.
-- ----------------------------------------------------------------------------
SELECT id, name, target_quota, min_active_profiles
FROM shift_templates
WHERE target_quota <= 0
   OR min_active_profiles < 0
   OR min_active_profiles > target_quota
   OR start_time NOT GLOB '[0-2][0-9]:[0-5][0-9]'
   OR end_time   NOT GLOB '[0-2][0-9]:[0-5][0-9]'
   OR start_time = end_time;

-- ----------------------------------------------------------------------------
-- 11. Turnos sin plantilla (FK) y asignaciones sin turno (FK).
-- ----------------------------------------------------------------------------
SELECT s.*
FROM scheduled_shifts s
LEFT JOIN shift_templates t ON t.id = s.shift_template_id
WHERE t.id IS NULL;

SELECT a.*
FROM shift_assignments a
LEFT JOIN scheduled_shifts s ON s.id = a.scheduled_shift_id
WHERE s.id IS NULL;

-- ----------------------------------------------------------------------------
-- 12. Configuración numérica inválida.
-- ----------------------------------------------------------------------------
SELECT *
FROM app_settings
WHERE (key = 'min_days_between_shifts'
       AND (value NOT GLOB '[0-9]*'
            OR value GLOB '*[^0-9]*'
            OR CAST(value AS INTEGER) < 0))
   OR (key = 'allow_under_quota'
       AND value NOT IN ('0', '1'));
