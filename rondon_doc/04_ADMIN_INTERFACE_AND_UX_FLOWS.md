---
tags:
  - ui-ux
  - interface
  - navigation
created: 2026-08-29
updated: 2026-12-03
---

# 04. Interfaz de Usuario y Flujos de Experiencia (UX/UI)

## 1. Dirección visual

La aplicación usa una identidad propia, **Night Watch / cuaderno de ronda**:

- **Base:** pizarra profunda (`#0B131A`) con superficies apiladas por luminancia.
- **Acento único:** ámbar de farola (`#F0B35E`). Solo se usa para atención, acciones principales y cifras clave.
- **Texto:** hueso cálido (`#F2EEE4`) y gris azulado para secundarios.
- **Semántica:** verde salvia para éxito, coral para error/déficit, azul cielo para información.
- **Tipografía:** Inter. Títulos con peso alto y tracking cerrado; datos numéricos con cifras tabulares.
- **Forma:** radios suaves (12–18 px), bordes de 1 px de bajo contraste y sin sombras decorativas.

La regla de oro: **un solo acento**. El ámbar no compite con colores de estado; el resto de la interfaz es quieta.

---

## 2. Arquitectura de navegación

La app se adapta al ancho:

- **Escritorio (≥ 900 px):** rail lateral fijo con marca, cuatro destinos y estado de datos locales.
- **Móvil / tableta:** barra inferior de cuatro destinos.

```mermaid
graph LR
    H[Hoy] --- C[Calendario]
    C --- V[Comunidad]
    V --- A[Ajustes]
```

Los cuatro pilares:

1. **Hoy:** lo urgente. Cobertura de la noche, turnos, integrantes y auditorías pendientes.
2. **Calendario:** planificación. Vista mensual, detalle del día y auditoría de noches pasadas.
3. **Comunidad:** base social. Vecinos, cuadrillas y plantillas.
4. **Ajustes:** reglas, recordatorios y datos.

---

## 3. Pantallas

### 3.1. Hoy (`HomePage`)

- Cabecera editorial con fecha y saludo contextual.
- Resumen de cobertura: porcentaje, puestos cubiertos, turnos, vecinos y déficit.
- **Turnos de hoy:** tarjeta por turno con bloque de horario, estado, cobertura y chips de integrantes.
- Cada chip de integrante abre la hoja de reemplazo (salvo que el turno esté auditado o la persona ya conste como falta).
- Acciones por turno: **WhatsApp** y **Auditar**.
- **Auditorías pendientes:** panel lateral en escritorio y bloque al final de la lista en móvil. Muestra las más recientes y permite abrir la lista completa en una hoja.
- Botón **Planificar** abre un selector de rango y lanza el motor.

### 3.2. Calendario (`CalendarPage`)

- Calendario mensual con puntos de estado por turno: planificado, replanificado, déficit y auditado.
- En escritorio: calendario a la izquierda y detalle del día a la derecha.
- En móvil: calendario arriba y detalle debajo, dentro de un scroll único.
- El detalle del día permite auditar turnos pasados o de hoy; los turnos futuros solo se consultan.
- Acción **Planificar** en la cabecera.

### 3.3. Comunidad (`NeighborsPage`)

Tres pestañas:

- **Vecinos:** búsqueda por nombre o teléfono, filtros por activos y deuda, y tarjetas con balance, perfil y estado.
- **Cuadrillas:** tarjetas expandibles con integrantes, plantilla asociada y acciones de edición/eliminación.
- **Plantillas:** horarios, cupo, mínimo de activos y política de género.

Los vecinos inactivos **siguen apareciendo** en el directorio para poder reactivarlos; el planificador los ignora.

### 3.4. Auditoría (`AuditShiftPage`)

- Resumen del turno con presentes, faltas y cupo.
- Selector Presente / Falta por persona, con impacto estimado (`+1`, `-1` o sin cambio).
- Notas de la noche.
- Confirmación explícita; la auditoría es definitiva e idempotente.

### 3.5. Hoja de reemplazo (`ReplacementBottomSheet`)

- Se abre al tocar a una persona en un turno no auditado.
- Carga candidatos en `initState` (nunca durante `build`).
- Muestra balance, perfil efectivo y última guardia.
- Permite asignar un refuerzo o dejar la vacante sin cubrir (sujeto a `allow_under_quota`).

### 3.6. Ajustes (`SettingsPage`)

- Reglas: días de descanso y permiso de déficit.
- Recordatorios: hora matutina y vespertina.
- Datos locales: cargar barrio de ejemplo o vaciar la base, siempre con confirmación.
- Nota de versión y privacidad.

---

## 4. Estados visuales de turnos

| Estado | Color | Acción disponible |
| :--- | :--- | :--- |
| **Planificado** | Ámbar | Notificar, reemplazar, auditar |
| **Replanificado** | Ámbar suave / warning | Notificar, reemplazar, auditar |
| **Déficit operativo** | Coral | Reemplazar, dejar constancia |
| **Auditado** | Verde salvia | Consultar histórico |

El déficit se calcula también después de auditar: un turno `AUDITADO` puede seguir mostrando la etiqueta de déficit si no se cubrió el cupo o el mínimo de activos.

---

## 5. Reglas de interacción

1. **Efectos secundarios fuera de `build`.** Las cargas se disparan en `initState` o en callbacks; los snackbars viven en un `BlocListener` central en `MainNavigationPage`.
2. **Estados separados.** El dashboard, el rango del calendario y los candidatos de reemplazo son campos independientes del mismo estado; abrir el calendario no borra "Hoy".
3. **Acciones destructivas** siempre pasan por diálogo de confirmación.
4. **Textos en sentence case.** No se usan etiquetas en mayúsculas como decoración.
5. **Errores útiles.** Un fallo explica qué pasó y cómo reintentar; no usa mensajes vacíos.
