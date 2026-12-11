# PracticasAlert · Mapa de APIs

Vista panorámica de todos los endpoints del sistema, agrupados por microservicio. El contrato detallado (request/response bodies, errores, ejemplos) de cada endpoint vive en el `api-contract.md` del microservicio que lo expone.

## Convenciones globales

- Formato: JSON (`application/json`), excepto donde se indique.
- Errores: todos los servicios devuelven `{"error": "mensaje"}` con el código HTTP correspondiente.
- Autenticación: no aplica (sistema interno; n8n se conecta por red Docker privada).
- Fechas: ISO-8601 con zona horaria (`2026-11-13T14:30:00-05:00`).
- Encoding: UTF-8.

## Mapa de endpoints

| Microservicio | Método | Path | Propósito | Invocado por |
| --- | --- | --- | --- | --- |
| **scraper-service** (8001) | GET | `/scrape` | Extrae ofertas de practicas.pe y Bumeran | n8n |
|  | GET | `/health` | Health check | Docker Compose, n8n |
| **filter-service** (8002) | POST | `/filter` | Puntúa y filtra una lista de ofertas | n8n |
|  | GET | `/config` | Devuelve keywords y min_score actuales | Dashboards, n8n |
|  | GET | `/health` | Health check | Docker Compose, n8n |
| **storage-service** (8003) | POST | `/check` | Dado un lote de IDs, devuelve cuáles ya existen | n8n |
|  | POST | `/save` | Persiste solo ofertas nuevas (idempotente) | n8n |
|  | GET | `/ofertas` | Lista ofertas con filtros | Frontend, n8n |
|  | POST | `/ofertas/{id}/notificada` | Marca una oferta como notificada | notification-service |
|  | POST | `/runs` | Registra una ejecución del pipeline | n8n |
|  | GET | `/runs` | Lista últimas ejecuciones | Frontend |
|  | GET | `/kpis` | Métricas agregadas del dashboard | Frontend |
|  | GET | `/health` | Health check (incluye estado de PostgreSQL) | Docker Compose |
| **notification-service** (8004) | POST | `/notify` | Envía resumen de ofertas por Telegram | n8n |
|  | GET | `/health` | Health check | Docker Compose |

## Contrato de datos compartido

Los 4 microservicios comparten el schema `Oferta`, duplicado en cada uno de ellos (criterio consciente de desacoplamiento de despliegue — ver el Doc de propuesta). La fuente de verdad está en `storage-service/app/schemas/oferta.py`.

```
Oferta {
  id: string (hash sha1 del URL, 24 chars)
  titulo: string
  empresa: string
  fecha_publicacion: datetime (ISO-8601)
  url: string (https://...)
  descripcion: string
  fuente: "practicas_pe" | "bumeran"
  score: float | null                 ← asignado por filter-service
  fecha_deteccion: datetime | null    ← asignado por storage-service
  notificada: boolean                 ← asignado por storage-service
  fecha_notificacion: datetime | null ← asignado por notification-service
}
```

## Documentación interactiva

Cada microservicio expone Swagger UI en `/docs` (p. ej. `http://localhost:8003/docs`) generado automáticamente por FastAPI. Es la referencia oficial del shape exacto de cada endpoint en runtime.
