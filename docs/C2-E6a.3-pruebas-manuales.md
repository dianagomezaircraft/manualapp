# C2-E6a.3 — Abrir la conversación al tocar un aviso

**Estado:** la llegada del aviso está **simulada** (`lib/services/push_notifications_service.dart`).
La app todavía no tiene Firebase y el formato del aviso (`claimId`) no está
confirmado. La tarea no está terminada.

## Simular (hoy, iPhone y Android)

```
flutter run --dart-define=FAKE_PUSH_CLAIM=<id del claim>
```

Equivale a tocar el aviso con la app cerrada. El `<id>` es el campo `id` de
`GET /api/claims` (no el número `IN-2026-001`).

**La app apunta al servidor de producción:** apagar el módulo lo apaga para
todos. Hacerlo en una ventana acordada y volver a encenderlo.

| # | Caso | Pasos | Esperado | iPhone | Android |
|---|------|-------|----------|--------|---------|
| 1 | Con sesión, claim propio | Iniciar sesión, cerrar y correr con el comando. | Abre la conversación; atrás vuelve a Home. | ☐ | ☐ |
| 2 | Sin sesión | Cerrar sesión, correr con el comando, iniciar sesión. | Tras el login abre la conversación. | ☐ | ☐ |
| 3 | Biometría activada | Activar Biometric Unlock, correr con el comando. | Pide biometría y luego abre la conversación. | ☐ | ☐ |
| 4 | Cancelar | Caso 2, cerrar la app en el login, abrirla sin el comando e iniciar sesión. | Entra a Home, sin conversación. | ☐ | ☐ |
| 5 | Claim de otra aerolínea | Comando con el id de otro usuario. | Lista de claims y "We could not open that claim", sin datos de ese claim. | ☐ | ☐ |
| 6 | Claim inexistente | Comando con `FAKE_PUSH_CLAIM=abc`. | Igual que el caso 5. | ☐ | ☐ |
| 7 | Módulo apagado | Apagar el módulo y correr con el comando. | Home y "We could not open that claim". | ☐ | ☐ |

## Resultados del 2026-12-28

Con el aviso **simulado** y el servidor real, en navegador (Chrome en PC y
navegador del celular Android por Wi-Fi). No es la app instalada, por eso las
casillas de arriba siguen sin marcar.

- Sin sesión → login → conversación: bien.
- Con sesión (recargar) y volver atrás sin que se repita: bien.
- Claim de otra aerolínea: inicio y aviso genérico; el servidor niega el acceso.
- Módulo apagado y encendido de nuevo: bien.

## Solo con aviso real del servidor (pendiente)

Necesita Firebase en la app, el registro del teléfono (C2-E6a.1) y el envío
(C2-E6b.1).

| # | Caso | Esperado | iPhone | Android |
|---|------|----------|--------|---------|
| 8 | App cerrada, tocar el aviso | Abre la conversación de ese claim. | ☐ | ☐ |
| 9 | App en segundo plano, tocar el aviso | Igual, una sola vez. | ☐ | ☐ |
| 10 | App abierta | Aviso dentro de la app con "Claim <número>" y "You have a reply"; al tocarlo abre el claim. | ☐ | ☐ |
| 11 | Repetir 2, 5 y 7 tocando el aviso, también en segundo plano | Igual que arriba. | ☐ | ☐ |
