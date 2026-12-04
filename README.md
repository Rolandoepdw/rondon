# Rondón

**Guardia vecinal, sin hojas de cálculo.** Una aplicación local-first para organizar, repartir y auditar las rondas de seguridad de una comunidad de vecinos.

Rondón está pensada para una persona administradora que necesita responder tres preguntas cada noche: **quién sale, quién falta y a quién hay que avisar**. Todo se guarda en SQLite en el propio dispositivo; no hay servidor ni cuentas.

---

## Qué hace

| Módulo | Comportamiento |
| :--- | :--- |
| **Hoy** | Cobertura de la noche, turnos en curso, integrantes, contacto por WhatsApp y acceso a la auditoría. |
| **Calendario** | Vista mensual con estado por turno, detalle del día y acceso a la auditoría de noches pasadas. |
| **Comunidad** | Directorio de vecinos con búsqueda, filtros por deuda/estado, cuadrillas de afinidad y plantillas de turno. |
| **Ajustes** | Días mínimos de descanso, permiso de déficit, horarios de recordatorio y herramientas de datos. |

### Reglas que respeta el motor

1. **Descanso real.** Un vecino no puede tener dos guardias con menos de `min_days_between_shifts` días completos de diferencia. Se cuentan también las guardias planificadas pero todavía no auditadas.
2. **Cupo exacto.** Un turno nunca se genera por encima de su `target_quota`.
3. **Seguridad operativa.** Cada turno intenta mantener al menos `min_active_profiles` personas con perfil activo. Si no hay suficientes, el turno se marca con déficit en lugar de fingir que está cubierto.
4. **Género.** Los turnos de solo mujeres excluyen a los hombres. En un turno de solo hombres, una mujer puede participar con perfil efectivo de apoyo.
5. **Equidad.** Las vacantes se priorizan por deuda de guardias, después por mayor descanso y finalmente por orden alfabético.
6. **Una sola rotación.** Una misma persona no puede aparecer en dos turnos del mismo día.
7. **Idempotencia.** Volver a generar el mismo rango no duplica turnos. La base tiene un índice único por `(fecha, plantilla)`.

### Auditoría y balance

- Al sustituir a alguien, la persona ausente recibe `-1` inmediatamente.
- El refuerzo recibe `+1` solo cuando se audita su presencia.
- La auditoría es terminal e idempotente: repetirla no vuelve a sumar ni restar puntos.
- El balance se mantiene por triggers de SQLite a partir de `balance_ledger_records`; nunca se edita a mano desde la interfaz.

---

## Empezar

Requisitos: Flutter estable (Dart 3.13+). En escritorio se usa `sqflite_common_ffi`.

```bash
flutter pub get
flutter run
```

En Windows, Linux o macOS también puedes ejecutar:

```bash
flutter run -d windows
flutter run -d macos
flutter run -d linux
```

Para cargar un barrio de demostración: **Ajustes → Datos locales → Cargar barrio de ejemplo**.

---

## Arquitectura

Clean Architecture pragmática, organizada por features.

```text
lib/
├── core/            # tema, widgets compartidos, servicios, errores, logger
├── database/        # apertura de SQLite, esquema, migraciones y triggers
├── features/
│   ├── neighbors/   # vecinos, cuadrillas y ledger
│   ├── shifts/      # plantillas, planificación, sustituciones y auditoría
│   ├── settings/    # reglas y herramientas de datos
│   └── messaging/   # composición de mensajes de WhatsApp
├── injection_container.dart
└── main.dart
```

- **Estado:** Cubit. `ShiftsCubit` mantiene por separado el dashboard, el rango del calendario y la hoja de reemplazos para que una vista no pise a la otra.
- **Persistencia:** SQLite con claves foráneas, checks, triggers de balance e índice único de turnos.
- **Planificación:** `SchedulePlanner` es una función pura de dominio; el caso de uso solo carga datos, llama al planificador y guarda.
- **Mensajería:** enlaces `wa.me` / `whatsapp://` mediante `url_launcher`; la app prepara el texto y el administrador confirma el envío.

### Flujo de una guardia

```mermaid
stateDiagram-v2
    [*] --> Planificado
    Planificado --> Replanificado: Sustituto asignado
    Planificado --> DeficitOperativo: Vacante sin cubrir
    Replanificado --> Auditado: Se audita asistencia
    DeficitOperativo --> Auditado: Se audita asistencia
    Auditado --> [*]
```

---

## Diseño

La interfaz sigue una dirección visual propia: **Night Watch / cuaderno de ronda**. Superficies de pizarra profunda, un único acento ámbar de farola, texto hueso cálido y jerarquía tipográfica con Inter. La navegación cambia a rail lateral en escritorio y a barra inferior en móvil. Los detalles están en [`rondon_doc/07_UI_AND_CODE_STANDARDIZATION_GUIDELINES.md`](rondon_doc/07_UI_AND_CODE_STANDARDIZATION_GUIDELINES.md).

---

## Pruebas

```bash
flutter analyze
flutter test
```

La suite cubre:

- invariantes del planificador: cupo, descanso, género, seguridad, no duplicar personas en el día e idempotencia;
- ciclo completo de sustitución, auditoría y balance sin doble cobro;
- triggers del ledger y restricción de borrado;
- semilla de datos y mensajes de WhatsApp.

Los tests de integración comparten el archivo SQLite local, por eso `dart_test.yaml` fija `concurrency: 1`.

### Windows: soporte de enlaces simbólicos

Flutter necesita enlaces simbólicos para compilar plugins de escritorio. Si `flutter run -d windows` falla con:

```text
Building with plugins requires symlink support.
```

activa el **Modo para desarrolladores** de Windows (`Configuración → Sistema → Para desarrolladores`) o ejecuta `start ms-settings:developers` y vuelve a intentarlo. Es un requisito del toolchain de Flutter, no de Rondón.

---

## Datos y privacidad

- Todo vive en `rondon.db` en el directorio de bases de datos de la app.
- No hay telemetría, red obligatoria ni backend.
- La única salida a red es el enlace de WhatsApp que abre el administrador.
- Borrar o sembrar la base se hace desde Ajustes, con confirmación.

---

## Estado del proyecto

Rondón es una aplicación de un solo administrador y un solo dispositivo. Las siguientes piezas quedan fuera del alcance actual:

- sincronización multiusuario o en la nube;
- disponibilidad/vacaciones por fechas (hoy se usa `is_active = 0`);
- notificaciones push programadas por el sistema (los horarios se guardan, pero el envío es asistido por WhatsApp).
