# Propuesta 2 — Pendientes y notas

Rama: `feature/p2-ui-alignment`. Fuente: `ARTS_Claims_Revision_Propuesta2.xlsx`
(hojas "Diferencias", "Jira - dónde cambiar", "Hallazgos usuaria", "Iconos SVG").

## 1. No implementado a propósito (el Excel lo marca por validar)

| # | Pantalla | Qué falta | Estado en el Excel | Quién decide |
|---|----------|-----------|--------------------|--------------|
| 1 | Start (Home) | Fila de 4 accesos rápidos (Incident, Major Loss, Injuries, Liability) con estrella. El SVG `L09_estrella_acceso_rapido.svg` ya está en la carpeta de logos, no se usó. | Por validar con ARTS / Hallazgo 1 | Jaime / Diana |
| 2 | Claims / Report claim | Pestaña resaltada al entrar (My claims / Report claim). En la P2 no se resalta ninguna. | Por validar con ARTS / Hallazgo 4 | Jaime / ARTS |
| 3 | Paso 3 | Asterisco (*) de Flight phase. En la P2 es obligatorio; en el app es opcional. Cambiarlo altera la validación. | Por validar con ARTS | ARTS |
| 4 | Incident paso 1 | Desplegable de Airline (hoy es texto libre). | Por validar con ARTS / Hallazgo 20 | Desarrolladora / ARTS |
| 5 | Paso 2 | Selectores de fecha/hora con estilo propio. Hoy usan el tema Material con colores de marca (navy/dorado), no el selector de la P2. | Por decidir con diseño | Diseño |
| 6 | Revisión | Pantalla de revisión previa al envío. No existe en el app ni en la P2. | Pendiente de ARTS | ARTS |

## 2. Fuera del alcance del front (requiere backend)

- **Formato del número de claim `XX-YYYY-ZZZZ`** (Excel #14). El app muestra el número que devuelve la API
  (`ARTS-000006`). Se genera en el backend; no se cambió.
- **My claims queda en "All claims (0)" con spinner tras enviar** (Excel #18, informativo).
- **My claims tarda ~2 min en cargar tras Back to home** (Hallazgo 19): depende de la API (Render en frío).
- **Desde Procedures, la casita no regresa a Start** (Hallazgo 2): es la sección Claims Manual, no el módulo de claims.

## 3. Assets "Aproximados" usados (calidad según el Excel)

Se usan los PNG ya existentes en `assets/p2/` (iconos de la propuesta). El Excel marca estos SVG como
**"Aproximada: vectorizada de imagen pequeña; mejor exportar de Figma"**:

- `04_ChooseType_header_shield`, `05_ChooseType_MajorLoss`, `06_ChooseType_Incident`,
  `07_ChooseType_Injuries`, `08_ChooseType_Liability`, `09_MyClaims_header_shield`, `10_MyClaims_row_Liability`.

Los iconos de Start (01–03) son "Buena". Recomendación: pedir a diseño el export desde Figma de los 7 aproximados
y reemplazar `assets/p2/p2_header_shield.png`, `p2_claims.png`, `p2_incident.png`, `p2_injuries.png`, `p2_liability.png`.

## 4. Otras diferencias vistas en la validación (no estaban en "Por corregir")

- Claim detail (Hallazgo 22): el stepper, los tamaños de texto y la tarjeta del número no siguen del todo la P2.
  Solo se cambió el color de las acciones "Add photo / Attach a file".
- Phone en la P2 lleva prefijo de país (`+1`); el app no.
- Los SVG de `logos/` (L01–L08) no se sustituyeron: el app usa PNG/SVG ya existentes para el logo y la barra inferior.

Ver `evidencia/p2/comparativa.md` para el detalle por pantalla.
