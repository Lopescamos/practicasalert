# notification-service · Contrato de API

Base URL: `http://notification-service:8004` (red Docker) · `http://localhost:8004` (dev).

Swagger UI: `/docs`.

---

## `POST /notify`

Envía el resumen de ofertas al chat de Telegram configurado y notifica a storage-service para marcar cada oferta como notificada.

| Campo | Valor |
| --- | --- |
| **Método** | `POST` |
| **Path** | `/notify` |
| **Auth** | No (sistema interno) |
| **Content-Type** | `application/json` |

### Request body

```json
{
  "ofertas": [
    {
      "id": "a3f91b7c2e8d1f04b9c5",
      "titulo": "Practicante de Data Analytics",
      "empresa": "BCP",
      "fecha_publicacion": "2026-11-13T10:30:00+00:00",
      "url": "https://www.practicas.pe/oferta/12345",
      "descripcion": "Experiencia con Python, SQL y Power BI.",
      "fuente": "practicas_pe",
      "score": 0.75
    }
  ]
}
```

| Campo | Tipo | Notas |
| --- | --- | --- |
| `ofertas` | `OfertaIn[]` | Lista de ofertas a resumir. Vacía → se envía un mensaje "No hay ofertas nuevas en este ciclo." |

Pydantic `extra="forbid"`: campos adicionales rechazan el request con 422.

### Response 200

```json
{
  "status": "ok",
  "enviadas": 7,
  "telegram_response": { "ok": true, "result": { "message_id": 12345, "date": 1700000000, "chat": {...}, "text": "..." } }
}
```

| Campo | Tipo | Notas |
| --- | --- | --- |
| `status` | string | `"ok"` si el envío a Telegram fue exitoso |
| `enviadas` | int | Cantidad de ofertas incluidas en el mensaje |
| `telegram_response` | object | Respuesta cruda de `sendMessage` de Telegram |

### Response 503 — Telegram no configurado

Devuelta si `TELEGRAM_BOT_TOKEN` o `TELEGRAM_CHAT_ID` están vacíos.

```json
{ "detail": { "error": "TELEGRAM_BOT_TOKEN y TELEGRAM_CHAT_ID no configurados" } }
```

### Response 500 — fallo del envío

Devuelta si Telegram rechaza el mensaje (token inválido, chat_id incorrecto, rate limit) o si la red falla.

```json
{ "error": "mensaje descriptivo" }
```

---

## `GET /health`

| Campo | Valor |
| --- | --- |
| **Método** | `GET` |
| **Path** | `/health` |

### Response 200

```json
{ "service": "notification-service", "status": "ok" }
```

El health check **no valida** Telegram ni storage-service — solo confirma que el proceso está arriba. Validar dependencias externas en cada health check gastaría cuota de Telegram innecesariamente.

---

## Errores comunes

| HTTP | Causa típica |
| --- | --- |
| `422` | Body no cumple el schema (`extra="forbid"`, tipo incorrecto, etc.) |
| `500` | Fallo de red hacia Telegram, token inválido, rate limit del Bot API |
| `503` | Variables `TELEGRAM_*` no configuradas |

## Modo degradado

Si la llamada a `POST /ofertas/{id}/notificada` del storage-service falla **después** de que el envío a Telegram fue exitoso, el servicio **igualmente devuelve 200** y loguea el fallo. La oferta quedará como `notificada=false` en storage, pero el mensaje ya se envió al candidato. Trade-off consciente: preferir un posible reenvío futuro a perder una notificación ya hecha.
