---
tags:
  - business-logic
  - algorithms
  - substitution-engine
created: 2026-08-29
updated: 2026-12-03
---

# 03. Lógica de Negocio y Algoritmos del Dominio

## 1. Validación de Periodos de Descanso (Rest-Period Invariant)

Para evitar la sobrecarga y el agotamiento, ninguna asignación (planificada, sustitución o recuperación) puede violar la ventana de descanso configurada.

### 1.1. Definición

Sea $T$ la fecha objetivo (`targetDate`) y $D_{min}$ el parámetro global `min_days_between_shifts` (por defecto $3$).

Un vecino $v$ es **temporalmente elegible** si y solo si, para cada fecha $F$ en la que ya está comprometido:

$$\bigl|F - T\bigr| > D_{min}$$

Consecuencias:

1. No hay guardias en días consecutivos ($|T_1-T_2|=1$).
2. No hay guardias en días alternos ($|T_1-T_2|=2$).
3. Con $D_{min}=3$ quedan **3 días completos libres**; la siguiente guardia puede ser el cuarto día.
4. La comprobación es **bidireccional** y cuenta tanto el pasado como las guardias futuras ya planificadas.
5. Se cuentan las asignaciones `PENDIENTE` y `PRESENTE`; solo una `FALTA` registrada libera la fecha.
6. Una misma persona no puede ocupar dos turnos de la misma fecha.

El motor implementa esta regla en `SchedulePlanner._passesRest`, que recibe todas las fechas de trabajo existentes y generadas.

---

## 2. Motor de Clasificación y Búsqueda de Candidatos (Substitution Engine)

Cuando un titular causa baja o se necesita un refuerzo, `GetReplacementCandidates` evalúa a todos los vecinos activos.

```mermaid
graph TD
    A[Vecinos activos] --> B[Excluir al titular y a quienes ya están en el turno]
    B --> C[Compatibilidad de género]
    C --> D[Descanso: |fecha - T| > Dmin]
    D --> E[Ordenar por equidad]
    E --> F[1. Deuda de guardias]
    F --> G[2. Mayor descanso]
    G --> H[3. Alfabético]
```

### 2.1. Compatibilidad de género

| Política del turno | Quién puede entrar | Perfil efectivo |
| :--- | :--- | :--- |
| `FEMALE_ONLY` | Solo mujeres | El perfil real de la vecina |
| `MALE_ONLY` | Hombres y mujeres | Las mujeres entran como `SUPPORT` |
| `MIXED` | Todos | El perfil real |

La regla de excepción solo existe para una mujer en un turno `MALE_ONLY`; nunca se permite un hombre en un turno `FEMALE_ONLY`.

### 2.2. Ordenamiento

1. **Deuda:** menor `balance` primero (los deudores pagan).
2. **Descanso:** quien lleva más tiempo sin guardia va antes.
3. **Alfabético:** desempate estable.

Si el turno está por debajo de `min_active_profiles`, el orden pone primero a los `ACTIVE` para no sacrificar seguridad por equidad.

---

## 3. Algoritmo de Generación de Calendario Cíclico

El administrador elige un rango y el motor crea los turnos que faltan. El algoritmo es idempotente: pedir el mismo rango dos veces no duplica nada.

### 3.1. Preparación

1. Cargar plantillas activas, cuadrillas, vecinos activos y `min_days_between_shifts`.
2. Consultar los turnos existentes en una ventana ampliada: `[inicio - (Dmin + 1), fin + (Dmin + 1)]`.
3. Construir:
   - `existingShiftKeys`: pares `fecha|plantilla` que ya existen dentro del rango solicitado.
   - `existingWorkDates`: todas las fechas de trabajo por vecino, incluyendo turnos vecinos fuera del rango que afectan el descanso.
4. Ignorar asignaciones `FALTA` en `existingWorkDates`.

### 3.2. Por cada día y plantilla

1. Si `fecha|plantilla` ya existe, no se crea otro turno.
2. **Cuadrilla base:** recorrer las cuadrillas elegibles en orden rotativo. Una cuadrilla es elegible si:
   - está asociada a la plantilla (o es de rotación general);
   - tiene al menos un miembro activo, compatible con el género y con descanso suficiente.
3. Seleccionar hasta `target_quota` miembros de la cuadrilla, priorizando `ACTIVE`.
4. **Vacantes:** completar con el resto de vecinos activos elegibles, ordenados por deuda, descanso y nombre.
5. **Seguridad:** si el turno no alcanza `min_active_profiles`, intentar sustituir a una persona `SUPPORT` por un `ACTIVE` elegible. Nunca se supera el cupo.
6. Registrar las fechas de las personas asignadas para que no vuelvan a entrar ese día ni en los días de descanso.
7. Estado resultante:
   - `PLANIFICADO` si se cubren cupo y mínimo de activos;
   - `DEFICIT_OPERATIVO` en caso contrario.

> [!NOTE] Cupo y cuadrilla
> Una cuadrilla de cuatro personas en un turno de tres cubre tres plazas, no cuatro. La afinidad es una preferencia; el cupo y la seguridad son invariantes.

### 3.3. Persistencia

- Todos los turnos y asignaciones se guardan dentro de una transacción.
- La tabla `scheduled_shifts` tiene un índice único `(date, shift_template_id)`.
- Un fallo a mitad de la generación no deja turnos a medio guardar.

---

## 4. Máquina de Estados del Ledger y Mutaciones de Balance

```mermaid
graph TD
    A[Asignación] --> B{Admin marca}
    B -->|PRESENTE titular| C[Sin cambio]
    B -->|PRESENTE sustituto| D[+1]
    D --> E[Ledger: RECUPERACION_DEUDA o COBERTURA_VOLUNTARIA]
    B -->|FALTA| F[-1]
    F --> G[Ledger: INASISTENCIA]
```

### 4.1. Reglas atómicas

#### Sustitución antes de la guardia

1. El titular consta como `FALTA` y recibe `-1` inmediatamente.
2. Si hay sustituto, se inserta una asignación `is_substitute = 1` con estado `PENDIENTE`.
3. Si no hay sustituto, el turno pasa a `DEFICIT_OPERATIVO` y se respeta `allow_under_quota`.
4. Repetir la sustitución del mismo titular no vuelve a penalizarlo.

#### Auditoría post-guardia

1. Titular ausente: `-1` si no estaba ya impactado.
2. Sustituto presente: `+1` si no estaba ya impactado.
3. Titular presente: sin cambio de balance.
4. La auditoría es terminal: repetirla devuelve éxito sin volver a mover el ledger.
5. El estado final es `AUDITADO`; el déficit se sigue mostrando en la interfaz calculándolo desde las asignaciones efectivas (`currentCount`, `activeProfilesCount`, `isCoverageDeficit`).

---

## 5. Casos de Borde y Políticas de Excepción

| Escenario | Comportamiento |
| :--- | :--- |
| **No hay candidatos** | Se puede dejar la vacante si `allow_under_quota = 1`; el turno queda con déficit y el ausente penalizado. |
| **Cuadrilla incompleta** | Las vacantes se cubren con deudores y vecinos más descansados. |
| **Conflicto de seguridad** | Se intenta reemplazar `SUPPORT` por `ACTIVE`; si no es posible, el turno se marca con déficit. |
| **Mujer en turno de hombres** | Permitido, con perfil efectivo `SUPPORT`. |
| **Hombre en turno de mujeres** | Excluido. |
| **Rango ya generado** | No se duplica: la clave `fecha|plantilla` ya existe. |
| **Guardia no auditada** | Cuenta para el descanso igual que una auditada. |
