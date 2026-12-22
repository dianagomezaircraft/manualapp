# Comparativa P2: ANTES vs DESPUÉS

- Base (ANTES): `ajustes/KAN-21-propuesta-2` @ `14c37ac`. Esta rama ya traía casi todo el rediseño P2.
- DESPUÉS: `feature/p2-ui-alignment` (4 commits sobre la base + 1 de documentación/evidencia).
- Capturas: Chrome (Flutter web, release) en 390x844, 320x568 y 430x932. Carpetas `antes/` y `despues/`.
- Backend simulado (`tool/p2_preview/main.dart`): no se tocó producción ni se creó ningún claim real.
- Referencia P2: catálogo y carpeta `comparativas/` del repo admin-webapp-frontend. El número de claim viene de la API.
- Coincide = igual a P2. Difiere = hay diferencia visible. Pendiente = depende de ARTS/diseño/backend (ver `docs/p2-pendientes.md`).

## Excel "Diferencias"

| # | Pantalla | Estado | Razón |
|---|----------|--------|-------|
| 1 | Start: tarjetas e iconos | **Coincide** | Iconos dorados de P2; tarjetas escaladas por alto. |
| 1 | Start: fila de 4 accesos | **Pendiente** | Por validar con Jaime/Diana. No implementada. |
| 2 | Choose type: orden, sin selección, iconos a la derecha, escudo | **Coincide** | Major Loss primero aunque la API devuelva otro orden (el simulador lo envía alterado). Botón Continue desactivado hasta elegir. |
| 3 | Pestaña activa en píldora clara, título pequeño | **Coincide** | Ya estaba en la base. |
| 4 | Campos con línea inferior | **Coincide** | Ya estaba en la base. |
| 5 | Barra de 6 segmentos | **Coincide** | Ya estaba en la base. |
| 6 | Paso 1: texto de error | **Coincide** | Ahora dice "N required fields are missing. Complete them to continue." (cambio de esta rama). |
| 7 | Paso 1: Phone vacío en rojo | **Coincide** | Línea y nota roja "This field is required" (cambio de esta rama). |
| 8 | Paso 2: selectores de fecha/hora | **Pendiente** | Por decidir con diseño. Usan colores de marca, no el selector de la P2. |
| 9 | Paso 2: fecha en una línea | **Coincide** | "22 Dec 2026" en una línea en los 3 tamaños. |
| 10 | Paso 3: asterisco de Flight phase | **Pendiente** | Por validar con ARTS. |
| 11 | Paso 4/5: aviso viejo | **Coincide** | El aviso y la nota se limpian al ser válido el campo, y el contador se actualiza en vivo (cambio de esta rama). |
| 12 | Avisos pasos 5 y 6: triángulo y barra lateral | **Coincide** | Triángulo en ambos; barra lateral en el aviso de Files y en el de People (cambio de esta rama). |
| 13 | Paso 6: adjuntos | **Coincide** | Borde punteado con clip, fila de archivo con X y miniatura. Sin barra de progreso de subida. |
| 14 | Confirmación: botones, nombre | **Coincide** | "Thank you, Noah", Back to home con borde. |
| 14 | Confirmación: número XX-YYYY-ZZZZ | **Pendiente** | Lo genera el backend (el simulador devuelve ARTS-000006). |
| 15 | Pantalla de revisión | **Pendiente** | Pendiente de ARTS. |
| 16 | 320x568: Home y Choose type | **Coincide** | Home muestra las 3 tarjetas sobre la barra. Choose type muestra 2 tarjetas; antes 1. |
| 17 | 430x932: espaciado | **Difiere** | Tarjetas mejor escaladas, pero sigue habiendo espacio libre bajo el contenido. |
| 17 | 430x932: tarjeta Claims tardía | **Coincide** | Usa el último valor del flag. No se pudo medir contra la red real (el simulador responde al instante). |
| 18 | My claims con 0 claims | **Pendiente** | Informativo, backend. |

## Por pantalla (390x844 salvo indicación)

| Pantalla | Estado | Detalle |
|----------|--------|---------|
| Start | Coincide / Pendiente | Ver filas 1 y 16-17. Falta la fila de accesos (pendiente). |
| Choose claim type | Coincide | Ver fila 2. |
| My claims | Coincide | Flecha L08, escudo y filtros. Los dos filtros no ocupan todo el ancho (Hallazgo 7). |
| Claim detail | Difiere | Stepper, tamaños y tarjeta del número no igualan la P2 (Hallazgo 22). Solo se cambió el color de las acciones. |
| Paso 1 (4 tipos) | Coincide | Airline es texto libre, no desplegable (pendiente). Phone sin prefijo de país. |
| Paso 2 | Coincide | Ver filas 8 y 9. |
| Pasos 3-4 | Coincide | Sin cambios de layout. Flight phase sin asterisco (pendiente). |
| Paso 5 | Coincide | Aviso con triángulo y barra lateral cuando aplica. |
| Paso 6 | Coincide | Ver fila 13. Aviso ámbar de Major Loss con triángulo. |
| Confirmación | Coincide / Pendiente | Ver fila 14. |
| Barra inferior | **Difiere (menor)** | Usa los SVG L02-L06 con la línea bajo el logo. El logo L02 llega recortado ("Transfer Solutio…"): viene así en el archivo. Hay que pedir el logo completo. |

## Funciones verificadas (en Chrome, backend simulado)

Se hizo el flujo completo con los 4 tipos y los 3 tamaños en DESPUÉS, igual que en ANTES: navegación entre pestañas, botón Back, validaciones por paso, subida de un adjunto, envío y pantalla de confirmación.

- Resultado: los 12 flujos terminan en Confirmación.
- No verificado: adjuntos mayores de 10 MB y más de 10 fotos (no probado), envío contra el backend real y recepción del correo, dispositivos reales.
- Incidencia de mi herramienta de captura (no del app): el aviso rojo ahora desaparece al corregir el campo. Eso movió el layout y mi robot falló con Major Loss hasta que lo ajusté. El app se comportó como se pidió.

## Validación técnica

- `flutter analyze lib`: 70 avisos en la base y 71 ahora (+1 info `deprecated_member_use` en el archivo nuevo `p2_svg.dart`). Mismo tipo de aviso que el resto del proyecto. No hay errores.
- `flutter test`: **falla, ya fallaba antes**. `test/widget_test.dart` es la plantilla del contador y usa `MyApp`, que no existe. No hay tests reales. No lo toqué.
- Reversión: la rama `ajustes/KAN-21-propuesta-2` sigue en `14c37ac` y no se modificó. Volver a ella devuelve el código tal cual estaba. Las capturas ANTES se tomaron con ese código exacto. No se hizo `git checkout` para verificarlo, como pediste.
