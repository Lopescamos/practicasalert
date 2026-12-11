# filter-service · Contrato de API

Base URL: `http://filter-service:8002` (red Docker) · `http://localhost:8002` (dev).

Swagger UI: `/docs`.

---

## `POST /filter`

Puntúa una lista de ofertas contra las keywords configuradas y devuelve solo las que superan el umbral mínimo, ordenadas por score descendente.

| Campo | Valor |
| --- | --- |
| **Método** | `POST` |
| **Path** | `/filter` |
| **Auth** | No |
| **Content-Type request** | `application/json` |
| **Content-Type respuesta** | `application/json` |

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
      "score": null
    }
  ],
  "keywords": ["python", "sql", "fastapi", "docker"],
  "min_score": 0.2
}
```

| Campo | Tipo | Requerido | Notas |
| --- | --- | --- | --- |
| `ofertas` | `OfertaIn[]` | sí | Lista a filtrar |
| `keywords` | `string[]` | no | Override de las keywords del `.env` |
| `min_score` | `float [0-1]` | no | Override del umbral del `.env` |

Pydantic `extra="forbid"`: cualquier campo adicional rechaza el request con 422.

### Response 200 — `OfertaIn[]`

Devuelve solo las ofertas que pasaron el filtro, con su campo `score` ya asignado, ordenadas de mayor a menor.

```json
[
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
```

### Response 422 — validación

```json
{ "detail": [ { "loc": [...], "msg": "...", "type": "..." } ] }
```

Formato de FastAPI por defecto para errores de validación de Pydantic.

---

## `GET /config`

Devuelve las keywords y el `min_score` **actualmente activos** en el servicio. Útil para que un dashboard muestre la configuración vigente.

| Campo | Valor |
| --- | --- |
| **Método** | `GET` |
| **Path** | `/config` |

### Response 200

```json
{
  "keywords": ["python", "sql", "fastapi", "etl", "power bi", "data", "automatizacion", "airflow", "docker", "n8n"],
  "min_score": 0.55
}
```

> La configuración es **read-only** en este MVP. Para cambiarla hay que redesplegar con nuevas variables de entorno. Una versión futura podría agregar `PUT /config` con persistencia en el filesystem o en BD propia.

---

## `GET /health`

| Campo | Valor |
| --- | --- |
| **Método** | `GET` |
| **Path** | `/health` |

### Response 200

```json
{ "service": "filter-service", "status": "ok" }
```

---

## Errores comunes

| HTTP | Causa típica |
| --- | --- |
| `422` | Request body no cumple el schema Pydantic (campo faltante, tipo incorrecto, `extra="forbid"`) |
| `500` | Error no esperado dentro del algoritmo — el handler global lo captura y devuelve `{"error": "..."}` |
