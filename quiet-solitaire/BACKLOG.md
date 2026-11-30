# Backlog · Quiet Solitaire

## En curso

### Alinear el reto diario con la regla de la familia
- **Estado (2026-11-02):** reglas nuevas en código, sin commit: intentos sin límite hoy y en días pasados, el mejor resultado del día (hoy a la clasificación), "Repetición" desde el segundo intento, y siempre se retoma el último intento (bug corregido; antes volvía el primero). Antes (2026-10-30): guardado por día con "Continuar / Empezar de nuevo", ganar un día pasado rellena la racha, pistas a 10 en todo reto, desempate por tiempo. Falta probarlo en el iPhone. Detalle en `CLAUDE.md` › Reto diario. Pasa a "Hecho" cuando salga en una versión.

### Notificaciones del reto y perfil de amigos
- **Estado (2026-10-30):** hecho en código con QuietKit (`DailyReminders`, `FriendsTodayCard`, `FriendProfileView`), sin commit; falta probar en el iPhone (permiso real, tarea de segundo plano y perfil con amigos de verdad). Detalle en `CLAUDE.md` › Notificaciones del reto y Game Center › Amigos.

## Siguiente

### "Jugar" en la tarjeta de Inicio entra directo al reto de hoy (como Quiet Words 1.1)
- **Qué:** hoy "Jugar" en la tarjeta del reto de Inicio abre la pantalla del Reto diario. En Quiet Words 1.1 (2026-11-29) entra directo a la partida de hoy (con la misma pregunta "Continuar / Empezar de nuevo" si hay un intento a medias); si el reto de hoy ya está completado, el botón dice "See calendar" / "Ver calendario" y abre el Reto diario (desde ahí siguen las repeticiones). Terminar un reto sigue volviendo al calendario.
- **Cuándo:** en la próxima versión de esta app; repetir los UI tests de Words (`testPlayFromHomeOpensTodaysGame`, `testSeeCalendarWhenTodayIsDone`).
- **Por qué:** un toque menos para lo que se hace todos los días; aprobado por el usuario para la familia (2026-11-29), probado primero en Quiet Words.

### Ficha y tienda: lo aprendido el 2026-11-18
- **Cuándo:** en la próxima versión que se envíe.
- **Qué:**
  - Cambiar en el header y la imagen de búsqueda (en/es) las frases "Nothing to sell. Just play." / "Calm, no catch." por algo sobre el juego: la guía 2.3.14 no acepta precios ni frases que no se puedan comprobar.
  - Capturas de iPhone Duo (opcionales hoy, dan la insignia; obligatorias desde abril de 2027 con el SDK de iOS 27.1).
- **Por qué:** checklist de `quiet-release` (revisión de app-store-compliance).

### Challenges y activities de Game Center (iOS 26+)
- **Cuándo:** cuando Quiet Numbers los tenga (se construyen en QuietKit y se adoptan aquí).
- **Qué:** ver `quiet-numbers/BACKLOG.md` (mismo diseño; en Solitaire la clasificación de tiempo sería `qs_daily_time`). El botón "Retar" del perfil de amigo llega con esto.

## Ideas

- **Revisar colores y contraste de las imágenes de la tienda** (header, búsqueda y capturas sobre el teal vivo; el usuario notó un contraste raro, 2026-11-05). Para la siguiente iteración de la ficha, igual en los tres juegos.

## Hecho
