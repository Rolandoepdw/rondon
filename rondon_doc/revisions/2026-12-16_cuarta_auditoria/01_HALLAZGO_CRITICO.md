# Hallazgo crítico

## T4-01 · La migración v2/v3/v4→v9 deja la base sin triggers de INSERT/DELETE del ledger

**Severidad:** P0 · Crítico<br>
**Área:** migración de esquema (`AppDatabase._onUpgrade`)<br>
**Estado:** confirmado con sonda sobre base v2 temporal y comparado contra base v9 nueva.

### Ubicación

- `lib/database/app_database.dart:154-173` · bloque `oldVersion < 5`: solo hace `DROP TRIGGER IF EXISTS trg_ledger_au` y crea `trg_ledger_au` (UPDATE).
- `lib/database/app_database.dart:652-670` · `_createDB` (base nueva) crea `trg_ledger_ai` (INSERT), `trg_ledger_ad` (DELETE) y `trg_ledger_au` (UPDATE).
- `lib/database/app_database.dart:680-705` · `_createDB` crea los índices `idx_shifts_date`, `idx_assignments_*`, `idx_neighbors_*`; el bloque `oldVersion < 5` solo crea dos índices del ledger.
- `lib/features/shifts/data/repositories/shift_repository_impl.dart` · auditorías, sustituciones y reaperturas insertan en `balance_ledger_records` y confían en el trigger `AFTER INSERT` para mover `neighbors.balance`.
- `lib/core/services/backup_service.dart:220-227` · el único lugar que recalcula `neighbors.balance` manualmente es el restore; el flujo normal no.

### Síntoma

Una base creada en versión 2/3/4 y abierta con la app actual ejecuta `_onUpgrade`, pero al llegar a `oldVersion < 5` solo crea el trigger de UPDATE. Si la base no traía ya `trg_ledger_ai`/`ad`, queda así para siempre.

La sonda `probe_legacy_triggers_test.dart` crea una base v2 con un turno pasado y una asignación, la migra a v9 y audita como `FALTA`:

```text
LEGACY-BEFORE triggers=[trg_ledger_au]
LEGACY-BEFORE ledgerRows=0 net=0 balance=0
LEGACY auditRight=true
LEGACY-AFTER  triggers=[trg_ledger_au]
LEGACY-AFTER  ledgerRows=1 net=-1 balance=0
```

El mismo escenario sobre una base v9 creada desde cero:

```text
FRESH-BEFORE triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]
FRESH-BEFORE ledgerRows=0 net=0 balance=0
FRESH auditRight=true
FRESH-AFTER  triggers=[trg_ledger_ad, trg_ledger_ai, trg_ledger_au]
FRESH-AFTER  ledgerRows=1 net=-1 balance=-1
```

El ledger tiene el movimiento, pero el balance materializado no cambia. La invariante `balance == SUM(ledger)` se rompe.

### Por qué aplica a bases reales

El esquema v2 histórico de `4b3dafd` no tenía triggers. El commit `90d5871` añadió los triggers pero mantuvo `version: 2`; una base creada entre ambos no tiene triggers y nunca ejecutará un `CREATE` de AI/AD. Además, los fixtures v2 del proyecto (`test/database/v2_migration_test.dart`, sondas de la tercera auditoría) modelan v2 sin triggers, así que la ruta oficial de migración v2 ya produce el estado roto.

Aunque una base v2 más reciente sí tuviera AI/AD, la migración no debería depender de ello: `_onUpgrade` debe garantizar el esquema completo de forma idempotente.

### Impacto

- Auditar una ausencia inserta `-1` en ledger pero el vecino conserva su balance anterior.
- Sustituciones (`-1` al ausente, `+1` al refuerzo), recompensas y reaperturas de auditoría dejan de mover el balance.
- Las pantallas de comunidad y los cálculos de deuda muestran valores incorrectos.
- `reopenShiftAudit` revierte el ledger con un asiento compensatorio, pero el balance tampoco se revierte; queda doblemente desincronizado.
- Los índices faltantes (`idx_shifts_date`, `idx_assignments_neighbor`, `idx_assignments_shift`, `idx_assignments_neighbor_shift`, `idx_neighbors_balance`, `idx_neighbors_active`) degradan consultas en bases migradas.
- Los tests actuales no lo detectan porque migran v2 pero no ejecutan una operación de ledger después; el test de v2 solo consulta filas.

### Causa raíz

El bloque de migración v5 se escribió como un parche puntual (crear el trigger de UPDATE y dos índices) en vez de reproducir los objetos de `_createDB`. No hay una función única que garantice triggers e índices para cualquier versión, así que la base nueva y la migrada divergen.

### Recomendación

1. Extraer `_ensureLedgerTriggers(db)` y `_ensureIndexes(db)` idempotentes (`CREATE TRIGGER IF NOT EXISTS`, `CREATE INDEX IF NOT EXISTS`) usados por `_createDB` y por `_onUpgrade`.
2. Llamarlos al final de `_onUpgrade` para cualquier `oldVersion < 9` (o siempre).
3. Recalcular `neighbors.balance` desde el ledger al final de la migración o advertir si hay divergencia; los datos antiguos podrían venir ya desincronizados.
4. Añadir test de regresión v2→v9 que:
   - audite un turno como `FALTA` tras migrar,
   - espere ledger `-1` y balance `-1`,
   - haga reopen y espere balance `0`,
   - compruebe que los tres triggers y todos los índices de `_createDB` existen.

### Criterio de aceptación

```sql
SELECT name FROM sqlite_master
WHERE type = 'trigger' AND tbl_name = 'balance_ledger_records'
ORDER BY name;
-- trg_ledger_ad, trg_ledger_ai, trg_ledger_au
```

y, tras auditar como falta en una base migrada, `balance == SUM(delta)` para el vecino.
