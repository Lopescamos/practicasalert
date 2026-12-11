# storage-service · One-Pager

## Responsabilidad

**Único microservicio con base de datos** — es el guardián del estado del sistema. Garantiza idempotencia en el pipeline, persiste ofertas y ejecuciones, y expone los KPIs que alimentan el dashboard.

## Qué NO hace

- No scrapea (eso es scraper-service).
- No puntúa (eso es filter-service).
- No envía notificaciones (eso es notification-service) — solo registra que una oferta fue notificada.

## Stack

- Python 3.12 + FastAPI + Uvicorn
- SQLAlchemy 2 (ORM, con Mapped[] types)
- Alembic (migraciones)
- psycopg 3 (driver PostgreSQL)
- Pydantic v2 + pydantic-settings

## Puerto

`8003` — expuesto en `docker-compose.yml` y configurable via `SERVICE_PORT`.

## Dependencias

- **Externas**: PostgreSQL 16 (gestionada por el propio docker-compose).
- **Internas**: ninguna (lo invocan n8n, notification-service, y el frontend).
- **Infraestructura**: PostgreSQL + volumen persistente para `pgdata`.

## Variables de entorno

| Variable | Default | Descripción |
| --- | --- | --- |
| `DATABASE_URL` | `postgresql+psycopg://practicas:practicas@postgres:5432/practicas_alert` | DSN SQLAlchemy |
| `SERVICE_PORT` | `8003` | Puerto de escucha |
| `LOG_LEVEL` | `INFO` | Nivel de logging |

## Arquitectura interna (DDD por capas simple)

```
storage-service/
├── app/
│   ├── main.py              instancia FastAPI + handler global
│   ├── config.py            Settings (DATABASE_URL)
│   ├── database.py          engine, SessionLocal, Base declarativa, get_db
│   ├── repository.py        OfertaRepository + PipelineRunRepository
│   ├── schemas/
│   │   ├── oferta.py        OfertaIn + Oferta + Fuente
│   │   └── pipeline_run.py  PipelineRunIn + PipelineRun
│   ├── models/
│   │   ├── oferta.py        OfertaORM (SQLAlchemy Mapped)
│   │   └── pipeline_run.py  PipelineRunORM
│   ├── routers/
│   │   ├── health.py        GET /health (incluye chequeo de DB)
│   │   ├── ofertas.py       /check, /save, /ofertas, /ofertas/{id}/notificada
│   │   ├── runs.py          /runs
│   │   └── kpis.py          /kpis
│   └── services/            (reservado para orquestaciones futuras entre repos)
├── alembic/
│   ├── env.py               configuración + import de modelos
│   └── versions/
│       └── 20261113_0001_initial_schema.py
├── alembic.ini
└── tests/
    ├── conftest.py          TestClient + SQLite in-memory
    ├── test_ofertas.py      /check, /save idempotente, /ofertas, /notificada
    └── test_runs_kpis.py    /runs, /kpis con y sin datos
```

## Reglas de negocio clave

- **Idempotencia de `/save`**: usa `INSERT ... ON CONFLICT DO NOTHING` con `index_elements=["id"]`. Enviar la misma oferta dos veces no duplica filas ni rompe.
- **`/check` separa nuevos de existentes**: el pipeline llama primero `/check` con los ids del scrape; `/save` después solo con los nuevos. Evita enviar payloads grandes que ya existen.
- **`fecha_deteccion` la asigna storage-service en `/save`**, no scraper-service. Marca el momento en que el sistema **supo** de la oferta, que es distinto de cuándo se publicó.
- **`notificada=false` por default**: notification-service es quien la marca como `true` con `POST /ofertas/{id}/notificada`.

## Semáforo del pipeline (`estado_pipeline` en `/kpis`)

| Valor | Condición |
| --- | --- |
| `ok` | Último run existe y `estado == "ok"` y fue hace ≤ 2 días |
| `warning` | No hay runs registrados, o el último fue hace > 2 días |
| `error` | Último run tiene `estado == "error"` |

## Convenciones

- Formato de error consistente: `{"error": "mensaje"}` en todos los endpoints.
- Health check incluye verificación activa de la conexión a PostgreSQL con `SELECT 1`.
- Migraciones corren automáticamente al levantar el contenedor (`alembic upgrade head && uvicorn`).
