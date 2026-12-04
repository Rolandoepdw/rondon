# Changelog

Todas las versiones relevantes de Rondón.

## [1.1.0] — 2026-12-04

Iteración centrada en hacer que el motor cumpla lo que promete y en darle a la app una identidad visual propia.

### Añadido

- `SchedulePlanner` puro con cupo, descanso bidireccional, filtros de género y mínimo de activos.
- Generación idempotente: repetir un rango no duplica turnos.
- Índice único `(date, shift_template_id)` y migración de SQLite a la versión 3.
- Validación de sustituciones por descanso, género, estado activo y cupo.
- Hoja de reemplazo accesible desde los integrantes de cada turno.
- Lista completa de auditorías pendientes en una hoja.
- Búsqueda y filtros en el directorio de vecinos.
- Reactivación de vecinos inactivos y plantillas desactivadas.
- Navegación adaptativa: rail lateral en escritorio y barra inferior en móvil.

### Corregido

- Turnos sobreasignados por encima de `target_quota`.
- Descanso calculado solo con turnos auditados `PRESENTE`.
- Personas inactivas o incompatibles con el género del turno en la planificación.
- Duplicación de turnos al regenerar el mismo rango.
- Cruce de estado entre dashboard y calendario.
- Auditoría y sustitución con posibles dobles impactos en el ledger.
- Edición de cuadrillas que no actualizaba sus integrantes.
- Plantillas inactivas que desaparecían del directorio.
- Errores asíncronos de WhatsApp sin capturar.

### Cambiado

- Sistema visual completo **Night Watch / cuaderno de ronda**.
- Dashboard, calendario, comunidad, ajustes, auditoría y reemplazo rediseñados.
- `ShiftsCubit` separa dashboard, rango del calendario y candidatos de reemplazo.
- README y documentación de dominio actualizados.

### Pruebas

- 24 pruebas unitarias y de integración.
- Cobertura de invariantes del planificador, idempotencia, sustituciones, ledger, catálogos y plantillas inactivas.
- `flutter analyze` limpio y build de Windows verificado.
