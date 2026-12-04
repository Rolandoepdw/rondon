---
tags:
  - communications
  - whatsapp
  - notifications
created: 2026-08-29
---

# 05. Motor de Comunicación y Notificaciones

## 1. Estrategia de Comunicación

La comunicación se basa en **despacho asistido hacia WhatsApp**:
1. El sistema genera el texto reemplazando variables.
2. La app abre WhatsApp (`wa.me`) con el mensaje pre-cargado.
3. El Administrador confirma el envío.

---

## 2. Motor de Plantillas de Mensajes

### 2.1. Variables de Sustitución

- `{VECINO_NOMBRE}`: Nombre del destinatario.
- `{FECHA}`: Fecha legible.
- `{TURNO_NOMBRE}`: Nombre de la plantilla (ej. "Turno Madrugada").
- `{HORARIO}`: Franja horaria.
- `{COMPANEROS}`: Lista de compañeros.
- `{ROL_PARTICIPANTE}`: "Titular" o "Refuerzo".

### 2.2. Plantillas Predeterminadas

> [!INFO] Plantilla A: Recordatorio Individual
> ```text
> 🚨 *RECORDATORIO DE GUARDIA VECINAL* 🚨
> 
> Hola *{VECINO_NOMBRE}*, te recordamos tu compromiso:
> 📅 *Fecha:* {FECHA}
> ⏰ *Horario:* {HORARIO} ({TURNO_NOMBRE})
> 👥 *Compañeros:* {COMPANEROS}
> 📌 *Condición:* {ROL_PARTICIPANTE}
> 
> ¡Gracias por cuidar nuestro barrio! 🛡️
> ```

---

## 3. Notificaciones Locales (Admin)

La app guarda dos horarios de referencia:

> [!IMPORTANT] Horarios configurables
> 1. **Mañana (08:00 por defecto):** referencia para cerrar la auditoría de la noche anterior.
> 2. **Tarde (20:00 por defecto):** referencia para enviar los recordatorios de la noche actual.
>
> En esta versión el envío es **asistido**: la app prepara el mensaje y abre WhatsApp. Los horarios se guardan en `app_settings` y se muestran en Ajustes, pero no programan alarmas automáticas del sistema. La inicialización de notificaciones locales es tolerante a fallos y nunca bloquea el arranque.

---

## 4. Implementación Técnica

- **Lanzador de URLs:** `url_launcher` para `https://wa.me/` y `whatsapp://send`.
- **Sanitización:** se eliminan caracteres no numéricos del teléfono antes de construir `wa.me`.
- **Fallback:** si `whatsapp://` falla, se intenta `https://wa.me/`.
- **Errores:** la interfaz captura el fallo del lanzador y muestra un snackbar; no deja una excepción asíncrona sin manejar.
- **Mensaje individual:** incluye fecha, horario, compañeros de turno y rol (titular o refuerzo).
- **Mensaje de grupo:** lista solo a las personas que ocupan plaza; excluye faltas ya registradas.

Ver también:
- [[04_ADMIN_INTERFACE_AND_UX_FLOWS#2.1. Pantalla 1: Dashboard / Vista de Hoy (HomeScreen)|Acciones desde Dashboard]]
