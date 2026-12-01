---
name: quiet-release
description: Publicar y mantener una app de Quietwake Studios en la App Store - subir builds a TestFlight, versiones, ficha (textos, capturas, header y búsqueda), Game Center por la API y la web de soporte. Usar cuando se pida subir un build, preparar una versión, cambiar la ficha o revisar el estado en App Store Connect.
---

# Publicar y mantener

Cada app documenta sus comandos exactos en su CLAUDE.md ("Comandos" y "Publicación"); esta skill es el procedimiento común.

## Credenciales (nunca en el repo)

- Team ID solo en `quiet-<app>/iOS/Config/Local.xcconfig` (ignorado por git).
- Clave de la API de App Store Connect en `~/.appstoreconnect/` (JSON con Key ID e Issuer, y `private_keys/AuthKey_<id>.p8`). Nunca copiar la `.p8` ni pegar su contenido.
- La clave no tiene permiso de firma en la nube: exportar y subir usa la cuenta de Xcode del usuario. Si falla con "Failed to Use Accounts", pedirle que renueve la sesión en Xcode › Settings › Accounts.
- No tocar el equipo "Heal Room, inc".

## Build a TestFlight

1. Versión: si la versión actual está en revisión o publicada, subir la siguiente (`MARKETING_VERSION` 1.0 → 1.1); el build (`CURRENT_PROJECT_VERSION`) siempre sube y nunca se repite. Cambiarlos en `project.yml`, `xcodegen generate`, commit "Quiet <App>: <versión> build <n>" y push (el usuario lo pide al pedir el build).
2. Antes de archivar: `quiet-numbers/iOS/scripts/check-release-binary.sh quiet-<app>/iOS` (0 ganchos de prueba en el Release). Archivar desde una copia limpia de `main`: `git worktree add --detach <scratch>/<app>-release origin/main`, copiar `Config/Local.xcconfig`, `xcodegen generate`, `xcodebuild archive -configuration Release -destination 'generic/platform=iOS' -allowProvisioningUpdates`.
3. `xcodebuild -exportArchive` con el `scripts/ExportOptions.plist` de la app (`method app-store-connect`, `destination upload`, firma automática; `quiet-words/iOS/scripts/ExportOptions.plist` sirve para cualquiera). Si el iPhone del usuario está bloqueado, solo afecta la instalación local, no la subida.
4. Borrar la copia (`git worktree remove --force`). No quedarse esperando el procesamiento salvo que el usuario lo pida: tarda.
5. Una versión nueva en la beta externa pasa por revisión de Apple; agregar el build al grupo externo solo si el usuario lo pide.

## Instalar en el iPhone del usuario

`xcodebuild build … -destination 'id=<udid>' -allowProvisioningUpdates` y `xcrun devicectl device install app --device <id> <ruta .app>`. Si dice que el dispositivo está bloqueado, pedir que lo desbloquee y reintentar.

## Ficha de la App Store

- **ID de la app (Apple ID numérico):** en cuanto exista la app en App Store Connect, va en `StoreReview(appStoreID:)` del `AppModel` (fila "Rate Quiet <App>" de Ajustes y pedido de reseña tras la 3.ª partida; ver "Reseñas en la tienda" en el `CLAUDE.md` de la raíz). Revisar en TestFlight que la fila abre la página de reseña de esa app.

- Textos en `fastlane/metadata/<locale>/` (en-US y es-MX; es-ES si la app lo usa); validar con `scripts/validate-metadata.py` y subir con el script de la app (`upload-metadata.py` en Solitaire) mostrando primero qué cambia y aplicando solo con permiso explícito.
- Una versión en "Waiting for Review" sí acepta por la API cambios de descripción, palabras clave, links y copyright (verificado el 2026-11-13); una publicada no. Header y búsqueda no se colocan en una versión en revisión.
- **Palabras clave (2026-11-13, Quiet Words):** máximo 100 bytes por idioma (las tildes cuentan doble), separadas por comas sin espacios. No repetir palabras del nombre ni del subtítulo (Apple ya las combina) ni términos que no describan la app ("crossword" en una sopa de letras). Sí: la palabra pegada que la gente escribe ("wordsearch", "sopadeletras"), sinónimos y lo propio (bilingüe, sin conexión). La posición en búsquedas genéricas depende sobre todo de descargas, conversión y calificaciones: por eso cada app pide reseña (ver "Reseñas en la tienda" en el `CLAUDE.md` de la raíz).
- **Precio y disponibilidad antes de enviar:** precio gratis **y** disponibilidad por países. Sin la disponibilidad, una app aprobada queda "Ready for Distribution" pero retirada de la venta y no se publica (le pasó a Quiet Words el 2026-11-12). Se puede copiar por la API de una app que ya la tenga: `POST /v2/appAvailabilities` con `territoryAvailabilities` en `included`. Son 175 países; Afganistán y Marruecos no salen porque no tienen Game Center.
- **Clasificación por edad:** todo "Ninguno"/"No" salvo **Contests: Infrequent**. Apple define Contests como competir con otros por rankings, y eso cubre las clasificaciones y el reto con amigos. "Frequent" sube la app a 13+. Las cuatro apps lo tienen así desde el 2026-11-11; se pudo editar con las versiones en revisión.
- Capturas con `scripts/screenshots.sh` (no correrlo a la vez que el de otra app: comparten simuladores) e imágenes con `scripts/store-images.py` desde el canvas.
- Header, búsqueda y universal (iOS 27+): medidas y reglas en `app-store.md` del sistema de diseño; propuestas en un artefacto aparte (lo elegido entra a la página App Store del canvas). Lo elegido se guarda como HTML estático en `AppStore/creative/` y se exporta con `scripts/creative-assets.py`. Se suben por la API con `scripts/creative-upload.py` (biblioteca de assets: reservar `appAssetLibraryImages` con categoría `CREATIVE_ASSETS`, subir las partes, `uploaded: true`; luego `appAssetLibraryPlacements` `PRODUCT_PAGE_HEADER_ASSET` / `APP_STORE_SEARCH_RESULTS_ASSET` por localización de una versión editable). Una versión en revisión no admite colocarlas.
- Al cambiar cualquier imagen de la tienda, subirla al canvas de la app (página App Store), anotar su id en `design/canvas-assets.tsv` y correr el QA (`quiet-design-canvas`).
- Reglas: apto 4+, sin precios ni descuentos, sin URLs ni ©, nada que la app no tenga, localizado en/es. Ni "gratis" ni "sin anuncios" a secas en las imágenes (decisión 2026-11-05: suena a oferta y hace pensar "algo deben ganar"; reemplaza la excepción "Gratis siempre" del 2026-10-29).
- **Textos de la tienda de la capa gratis** (Numbers, Solitaire, Sudoku; decisión 2026-11-05). No vendemos el precio, contamos por qué: los hacemos porque queremos que existan y que la gente juegue.
  - Título igual en header, búsqueda y captura 1: "Classic sudoku." / "Sudoku clásico.", "Classic solitaire." / "Solitario clásico.", "Number pairs." / "Parejas de números.".
  - Header: + "Nothing to sell. Just play." / "Nada que venderte. Solo juega."
  - Búsqueda: + "Daily challenge with friends. Calm, no catch." / "Reto diario con tus amigos. Tranquilo, sin trampas."
  - Capturas, en este orden: 1 qué es, 2 reto ("A new challenge every day." / "Un reto nuevo cada día."), 3 amigos ("Play with your friends." / "Juega con tus amigos."), 4 recompensas ("Earned by playing." / "Todo se gana jugando." + "<lo propio>, themes and more" / "…, temas y más"), 5 lo propio del juego.
  - Descripción (último párrafo) y web de soporte: "Why is it free? <App> is part of the free collection from Quietwake Studios. We make these games because we enjoy making them and want them to exist: no ads, no purchases, and none of your data collected. There's nothing to sell you. We just want you to play." / "¿Por qué es gratis? <App> es parte de la colección gratuita de Quietwake Studios. Hacemos estos juegos porque nos gusta hacerlos y queremos que existan: sin anuncios, sin compras y sin recolectar tus datos. No hay nada que venderte. Solo queremos que juegues."
  - Un juego de pago futuro no usa esta fórmula.
- **Composición de header, búsqueda y capturas** (decisión 2026-11-05, igual en los tres juegos):
  - Fondo: el degradado teal vivo de la búsqueda (#19BFCD → #0A8AA5, paleta A2), también en el header y en las capturas. Nunca el teal apagado (#0E6B78 o similar).
  - Título siempre en **dos líneas**, para aprovechar el alto: la primera en blanco y la segunda en durazno (#FFD3C6), p. ej. "Classic / sudoku.", "Sudoku / clásico.", "Number / pairs.", "A new challenge / every day.".
  - El subtítulo se corta en el punto, nunca deja una palabra sola en la línea ("Daily challenge with friends." / "Calm, no catch.").
- **Editor de estilo de la tienda** (2026-11-06): [Numbers](https://claude.ai/artifact/P821DkbSwwdiqceYoUCTvi) · [Solitaire](https://claude.ai/artifact/KkQnRmQ6gA8EZq2SNxmh7U) · [Sudoku](https://claude.ai/artifact/EEEyy6wcHDYm4jDgcTD2DA). Regla de los tres juegos: título del mismo tamaño en las cinco capturas (60 pt; se achica solo la línea que no cabe) y el teléfono a la misma altura en todas. el usuario cambia fondo (degradado o sólido), fuente, peso, tamaño y colores del título y del subtítulo, para todas las piezas o solo para una, y ve el contraste. Fuente de verdad: `AppStore/store-style.json` del juego, que leen `store-images.py` y `creative-assets.py` como variables CSS (`studio/store-editor/store_style.py`). Cuando el usuario diga "aplica el estilo…": leer con ArtifactData el documento `styles/<juego>` del artefacto, escribirlo en `AppStore/store-style.json`, correr `creative-assets.py` y `store-images.py` y mostrar las imágenes. Si cambian las pantallas o los textos, rearmar el editor con `python3 studio/store-editor/build.py <juego> <carpeta del scratchpad>` y republicarlo en el mismo link (`root` = esa carpeta, `files` = su `files.json`).

## Envío a revisión (notas y video)

Toda versión que se envía a revisión lleva en App Review Information › Notes las respuestas a lo que Apple pide en "Guideline 2.1 - Information Needed" (Quiet Numbers fue rechazada por eso el 2026-10-31), y un video como adjunto de esa misma sección:

- **Notas** en `AppStore/app-review-notes.md` de la app, en inglés y numeradas como las pide Apple: 1) video (y que no hay cuentas, contenido de usuarios ni compras); 2) propósito y público; 3) cómo entrar a lo principal (sin login ni cuenta de prueba; dónde están el tutorial y el reto diario); 4) servicios externos (solo Game Center e iCloud del usuario); 5) sin diferencias por región; 6) sin industria regulada ni material de terceros. Plantilla: `quiet-numbers/iOS/AppStore/app-review-notes.md`.
- **Video** grabado por el usuario en su iPhone, con el iOS más reciente y el build que se envía (instalación limpia desde TestFlight para que salga el tutorial; No molestar activado; Game Center con sesión). Empieza abriendo la app desde la pantalla de inicio y muestra en 2–3 min: tutorial, partida libre (jugadas, pista, deshacer), reto diario (salir y "Continuar / Empezar de nuevo", calendario), clasificaciones, Colección y Ajustes. Sin audio ni edición.
- Revisar las notas cuando cambie algo que mencionan (servicios, notificaciones, funciones nuevas).
- **Párrafo "Part of a family"** (antes de "Services", desde 2026-11-18): dice que es uno de los juegos de Quietwake Studios ("a small family of calm games", sin lista), cada uno con sus reglas, generador, puntaje, tutorial, logros y recompensas, que solo comparten el sistema de diseño y el reto diario. Se adelanta a la guía 4.3 (apps repetidas o de plantilla; Apple la endureció en junio de 2026), porque llegan varias apps nuevas de la misma cuenta, con el mismo estilo y en categorías llenas. No nombra los juegos, así sirve aunque la familia crezca. Las notas se pueden cambiar por la API con la versión en espera (`PATCH /v1/appStoreReviewDetails/{id}`).

### Checklist antes de enviar (además de lo anterior)

Revisado contra https://github.com/mjmirza/app-store-compliance el 2026-11-18; volver a mirarlo de vez en cuando por cambios de reglas.

- **Binario sin ganchos de prueba (guía 5.6):** `quiet-numbers/iOS/scripts/check-release-binary.sh quiet-<app>/iOS` antes de cada archivo; 0 resultados. Apple rechazó Quiet Words 1.1 (2026-12-01) por "funciones ocultas" al ver en el Release cadenas como `-demo` o `-uiTesting`. Todo gancho va en `#if DEBUG` con su camino completo (skill `quiet-project-structure`).
- **Imágenes de la ficha (guía 2.3.14):** headers e imágenes de búsqueda hablan del juego o de la marca; nada de precios, "gratis", "nada que vender", "sin trampa", rankings ni frases que no se puedan comprobar.
- **Cuestionario de edad:** respondido con la pregunta de redes sociales ("no"; solo "competencia" en sí, por Game Center). Sin eso, la versión nueva se traba.
- **Estado de comerciante de la UE (DSA):** declarado en App Store Connect › Business (hecho: no comerciante). Igual en Google Play.
- **iPhone Duo:** sus capturas son opcionales hoy (dan la insignia "optimizado"); obligatorias desde abril de 2027 para apps con el SDK de iOS 27.1 o posterior. La interfaz sale de size classes, nunca de tamaños fijos. Medidas (página "Screenshot specifications", 2026-11-30): pantalla interior 2007 × 2853 (vertical) o 2853 × 2007 (horizontal); exterior 1398 × 2034 o 2034 × 1398. La especificación OpenAPI de App Store Connect (4.6.1) todavía no tiene un `screenshotDisplayType` para el Duo: subirlas por la web. Capturar del simulador con `simctl io <udid> screenshot --display=<pantalla>` (en "QW Duo", `primary-1` = interior, `primary` = exterior) sin mandar comandos de postura ni de energía de pantalla (el SpringBoard del simulador se cayó así); Quiet Words las enmarca en horizontal (`store-images.py`, dispositivo `iphone-duo`).
- **Accesibilidad en la UE (EAA):** la web del estudio publica la declaración de accesibilidad de cada juego.
- **Google Play (fase 6 de cada app Android):** paquete registrado en la verificación de desarrollador; cuestionario IARC; Data Safety "no se recopilan datos" (Play Games incluido); `targetSdk` al mínimo vigente (36); prueba cerrada de 12 testers × 14 días con cuenta personal.

## Game Center

Logros y clasificaciones se definen en `AppStore/game-center.json` y se crean con `scripts/setup-game-center.py` (muestra qué haría; `--apply` solo con permiso). Los IDs del código se verifican con `check-game-center.py` / `game-center.py`. Una clasificación publicada no cambia de formato: si hace falta otro criterio, es otra clasificación.

- **Los ítems de Game Center se envían a revisión con la versión.** Crearlos no basta: quedan en "Prepare for Submission" y en producción las clasificaciones salen vacías (le pasó a Quiet Words 1.0, 2026-11-12). Los primeros de cada tipo deben ir en el mismo envío que una versión de la app (`FIRST_OF_TYPE_MUST_ATTACH_VERSION_FOR_REVIEW`). Enviar siempre con `python3 quiet-numbers/iOS/scripts/submit-with-game-center.py <sufijo del bundle> <build> [--apply]`: adjunta el build, agrega la versión y cada ítem pendiente al envío y lo manda.
- `setup-game-center.py` no edita ítems existentes: si cambia la descripción de un logro, actualizar su localización por la API (`PATCH /v2/gameCenterAchievementLocalizations/{id}`, ids en `/v2/gameCenterAchievementVersions/{id}/localizations`) mientras la versión del logro no esté publicada.
- Retirar un envío (`PATCH /v1/reviewSubmissions/{id}` con `canceled: true`) deja la versión en `DEVELOPER_REJECTED`, editable, y se puede reenviar.

## Escrituras en App Store Connect

Todo cambio por la API (nombres, precios, textos, grupos de beta) es visible para Apple o el público: hacerlo solo cuando el usuario lo pidió explícitamente, mostrando antes qué va a cambiar.

## Web

`docs/quiet-<app>/` (GitHub Pages, se publica con el push a main): página, privacidad y soporte en/es. Si cambia una regla del juego que la página de soporte explica, actualizarla cuando esa versión salga a la tienda, no antes.

## Respaldo de diseño (cada versión aprobada)

Cuando Apple aprueba una versión, exportar el canvas de esa app a `quiet-<app>/design/backups/<versión>/`: leer con la herramienta Artifact cada archivo de `project/` (`canvas.json` y cada `.dc.html`, que ya son HTML) y guardarlos tal cual; agregar un `index.html` simple que liste los artboards por página con su título. Las imágenes se respaldan desde el repo (ya están ahí; `design/canvas-assets.tsv` dice cuál es cuál).
- Commit "Quiet <App>: respaldo de diseño <versión>" cuando el usuario lo pida.

## Después de publicar

Actualizar el estado en el CLAUDE.md de la app (versión, build, fecha) y avisar al usuario qué queda pendiente (revisión, beta externa).
