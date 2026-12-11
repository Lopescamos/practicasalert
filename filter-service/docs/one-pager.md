# filter-service · One-Pager

## Responsabilidad

Recibe una lista de ofertas scrapeadas, asigna un **score de relevancia** en el rango `[0, 1]` a cada una según keywords técnicas del perfil, descarta las que no alcanzan el umbral mínimo (`min_score`) y devuelve las restantes **ordenadas de mayor a menor score**.

## Qué NO hace

- No scrapea nada (eso es scraper-service).
- No persiste ofertas ni configuración (la config vive en variables de entorno, no en BD).
- No decide qué ofertas son nuevas (eso es storage-service).
- No notifica (eso es notification-service).

## Stack

- Python 3.12 + FastAPI + Uvicorn
- Pydantic v2 + pydantic-settings
- Zero dependencias externas de runtime (ni HTTP ni BD) — es CPU puro.

## Puerto

`8002` — expuesto en `docker-compose.yml` y configurable via `SERVICE_PORT`.

## Dependencias

- **Externas**: ninguna.
- **Internas**: ninguna (lo invoca n8n, no otros micros).
- **Infraestructura**: ninguna. Sin base de datos, sin cache.

## Variables de entorno

| Variable | Default | Descripción |
| --- | --- | --- |
| `FILTER_KEYWORDS` | `python,sql,fastapi,etl,power bi,data,automatizacion,airflow,docker,n8n` | Keywords técnicas separadas por coma. Cada coincidencia en `titulo+descripcion` suma al score. |
| `FILTER_MIN_SCORE` | `0.55` | Umbral mínimo para pasar el filtro. Ofertas con `score < min_score` se descartan. |
| `SERVICE_PORT` | `8002` | Puerto de escucha |
| `LOG_LEVEL` | `INFO` | Nivel de logging |

## Algoritmo de scoring

```
hits  = cantidad de keywords que aparecen en (titulo + descripcion), case-insensitive
score = hits / total_keywords        → valor en [0, 1] redondeado a 3 decimales
```

Simple e interpretable. Si se quiere evolucionar hacia TF-IDF o un clasificador, el `MatchCalculationStrategyPort` lo permite sin cambiar el router.

## Arquitectura interna (DDD por capas simple)

```
filter-service/
├── app/
│   ├── main.py              instancia FastAPI, handler global de errores
│   ├── config.py            pydantic-settings con parseo CSV de keywords
│   ├── schemas/
│   │   └── oferta.py        OfertaIn + Fuente (duplicado del contrato)
│   ├── routers/
│   │   └── filter.py        POST /filter + GET /config + GET /health
│   └── services/
│       └── filter_service.py  score_oferta() + filter_ofertas()
└── tests/
    └── test_filter.py       tests de scoring, ordenamiento y umbral
```

## Contrato de entrada/salida

- **Entrada**: `FilterRequest { ofertas: OfertaIn[], keywords?: string[], min_score?: float }`
- **Salida**: `OfertaIn[]` — las ofertas que pasaron el filtro, con su `score` asignado, ordenadas desc.
- Los `keywords` y `min_score` de la request son **overrides opcionales** sobre los del `.env`. Útil para experimentos sin redesplegar.

## Modo de fallo

Al ser CPU puro y stateless, no tiene modos de fallo externos. Pydantic rechaza requests mal formados con 422; cualquier otra excepción se captura en el handler global y devuelve 500 con `{"error": "..."}`.
