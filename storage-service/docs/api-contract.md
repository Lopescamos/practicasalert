# storage-service · Contrato de API

Base URL: `http://storage-service:8003` (red Docker) · `http://localhost:8003` (dev).

Swagger UI: `/docs`.

---

## `GET /health`

Health check que incluye chequeo activo de la conexión a PostgreSQL.

| Campo | Valor |
| --- | --- |
| **Método** | `GET` |
| **Path** | `/health` |

### Response 200

```json
{ "service": "storage-service", "status": "ok", "db": true }
```

Si PostgreSQL no responde, `status` queda en `"degraded"` y `db` en `false`. **El endpoint sigue devolviendo HTTP 200** — la lógica de salud la decide el consumidor (Docker Compose, k8s).

---

## `POST /check`

Dado un lote de `ids`, devuelve cuáles ya existen en la base y cuáles son nuevos. Primer paso de la idempotencia.

| Campo | Valor |
| --- | --- |
| **Método** | `POST` |
| **Path** | `/check` |
| **Content-Type** | `application/json` |

### Request body

```json
{ "ids": ["a3f91b7c2e8d1f04b9c5", "b5a1c8d2e4f6091b3c7a"] }
```

### Response 200

```json
{
  "nuevos": ["b5a1c8d2e4f6091b3c7a"],
  "existentes": ["a3f91b7c2e8d1f04b9c5"]
}
```

`existentes` viene ordenado alfabéticamente para facilitar comparaciones deterministas en tests.

---

## `POST /save`

Persiste solo las ofertas cuyo `id` no existe aún. **Idempotente a nivel de BD** (ON CONFLICT DO NOTHING).

| Campo | Valor |
| --- | --- |
| **Método** | `POST` |
| **Path** | `/save` |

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

### Response 200

```json
{
  "guardadas": 1,
  "ofertas": [ /* Oferta[] persistida, con fecha_deteccion asignada */ ]
}
```

Enviar el mismo payload dos veces devuelve `"guardadas": 0` en la segunda llamada.

### Response 422 — validación

Shape estándar de FastAPI. Se dispara si falta un campo, hay un tipo incorrecto o el payload trae campos no declarados (`extra="forbid"`).

---

## `GET /ofertas`

Lista ofertas persistidas con filtros opcionales. Ordenadas por `fecha_deteccion desc`.

| Campo | Valor |
| --- | --- |
| **Método** | `GET` |
| **Path** | `/ofertas` |

### Query params

| Nombre | Tipo | Default | Descripción |
| --- | --- | --- | --- |
| `fuente` | string | — | Filtra por fuente (`practicas_pe` \| `bumeran`) |
| `min_score` | float [0-1] | — | Solo ofertas con `score >= min_score` |
| `solo_notificadas` | boolean | — | `true` solo notificadas, `false` solo pendientes |
| `search` | string(≤200) | — | Busca en `titulo` o `empresa` (case-insensitive, LIKE) |
| `limit` | int [1-1000] | `200` | Máximo de resultados |

### Response 200 — `Oferta[]`

Mismo shape que `OfertaIn` + campos de ciclo de vida (`fecha_deteccion`, `notificada`, `fecha_notificacion`).

---

## `POST /ofertas/{oferta_id}/notificada`

Marca una oferta como notificada. Lo invoca notification-service después de enviar el mensaje a Telegram.

| Campo | Valor |
| --- | --- |
| **Método** | `POST` |
| **Path** | `/ofertas/{oferta_id}/notificada` |

### Response 200

```json
{ "status": "ok", "oferta_id": "a3f91b7c2e8d1f04b9c5" }
```

### Response 404

```json
{ "detail": { "error": "oferta no encontrada" } }
```

---

## `POST /runs`

Registra una ejecución completa del pipeline con sus métricas. Lo invoca n8n al cierre.

| Campo | Valor |
| --- | --- |
| **Método** | `POST` |
| **Path** | `/runs` |

### Request body — `PipelineRunIn`

```json
{
  "id": "run_2026-11-13T08:00",
  "fecha_ejecucion": "2026-11-13T08:00:00-05:00",
  "ofertas_scrapeadas": 48,
  "ofertas_filtradas": 17,
  "ofertas_nuevas": 3,
  "duracion_segundos": 42.5,
  "estado": "ok"
}
```

| Campo | Tipo | Notas |
| --- | --- | --- |
| `id` | string(≤64) | Suele ser `run_<timestamp>` |
| `ofertas_scrapeadas`, `ofertas_filtradas`, `ofertas_nuevas` | int ≥ 0 | — |
| `duracion_segundos` | float ≥ 0 | — |
| `estado` | enum | `"ok"` \| `"error"` |

Si el `id` ya existe, se actualiza (`merge`). Útil si n8n reintenta.

### Response 200 — `PipelineRun`

Devuelve el mismo shape que recibió.

---

## `GET /runs`

Lista las últimas ejecuciones ordenadas por `fecha_ejecucion desc`.

| Query param | Tipo | Default |
| --- | --- | --- |
| `limit` | int [1-200] | `30` |

### Response 200 — `PipelineRun[]`

---

## `GET /kpis`

Devuelve las métricas agregadas que alimentan el dashboard.

| Campo | Valor |
| --- | --- |
| **Método** | `GET` |
| **Path** | `/kpis` |

### Response 200 — `DashboardKpis`

```json
{
  "total_ofertas": 412,
  "nuevas_hoy": 7,
  "tasa_filtrado": 0.342,
  "latencia_media_horas": 4.6,
  "score_promedio": 0.78,
  "ultima_ejecucion": "2026-11-13T08:00:00-05:00",
  "estado_pipeline": "ok"
}
```

| Campo | Cómo se calcula |
| --- | --- |
| `total_ofertas` | `COUNT(*)` sobre ofertas |
| `nuevas_hoy` | ofertas con `fecha_deteccion >= today_00:00_UTC` |
| `tasa_filtrado` | `ultimo_run.ofertas_filtradas / ultimo_run.ofertas_scrapeadas` |
| `latencia_media_horas` | promedio de `(fecha_deteccion - fecha_publicacion)` sobre las 100 últimas |
| `score_promedio` | `AVG(score)` sobre toda la tabla |
| `ultima_ejecucion` | `max(fecha_ejecucion)` de pipeline_runs |
| `estado_pipeline` | `ok` \| `warning` \| `error` (ver one-pager para el semáforo) |

---

## Errores comunes

| HTTP | Causa típica |
| --- | --- |
| `404` | `POST /ofertas/{id}/notificada` con un id inexistente |
| `422` | Shape inválido en POST (Pydantic con `extra="forbid"`) |
| `500` | Fallo de conexión a PostgreSQL o error no esperado |
