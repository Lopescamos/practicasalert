# scraper-service · One-Pager

## Responsabilidad

Extrae ofertas de prácticas pre-profesionales de los portales peruanos **practicas.pe** y **Bumeran**, las normaliza a un shape JSON común (`OfertaIn`) y las devuelve en una sola respuesta. Es el **primer paso** del pipeline ETL.

## Qué NO hace

- No filtra ofertas por relevancia (eso lo hace filter-service).
- No persiste nada (no tiene base de datos).
- No notifica a nadie.
- No sabe qué ofertas son nuevas o repetidas (eso lo decide storage-service con el hash del URL).

## Stack

- Python 3.12 + FastAPI + Uvicorn
- httpx (async HTTP client) con User-Agent identificable
- BeautifulSoup + lxml (parsing HTML)
- Pydantic v2 para los contratos de salida

## Puerto

`8001` — expuesto en `docker-compose.yml` y configurable via `SERVICE_PORT`.

## Dependencias

- **Externas**: practicas.pe (HTML público), Bumeran (HTML público). Sin autenticación.
- **Internas**: ninguna. No llama a otros microservicios.
- **Infraestructura**: ninguna. No usa base de datos ni cola.

## Variables de entorno

| Variable | Default | Descripción |
| --- | --- | --- |
| `SCRAPER_PRACTICAS_PE_URL` | `https://www.practicas.pe/trabajos-practicas` | Página de listado a scrapear |
| `SCRAPER_BUMERAN_URL` | `https://www.bumeran.com.pe/empleos-practicantes.html` | Página de listado a scrapear |
| `SCRAPER_USER_AGENT` | `PracticasAlertBot/0.1` | UA que se identifica en las peticiones |
| `SCRAPER_TIMEOUT_SECONDS` | `15.0` | Timeout por request HTTP |
| `SERVICE_PORT` | `8001` | Puerto de escucha |
| `LOG_LEVEL` | `INFO` | Nivel de logging |

## Arquitectura interna (DDD por capas simple)

```
scraper-service/
├── app/
│   ├── main.py              instancia FastAPI, handler global de errores
│   ├── config.py            variables de entorno tipadas (pydantic-settings)
│   ├── schemas/
│   │   └── oferta.py        OfertaIn + Fuente (duplicado del contrato)
│   ├── routers/
│   │   └── scrape.py        GET /scrape + GET /health
│   ├── services/
│   │   └── scrape_service.py  orquesta clientes en paralelo y deduplica por id
│   └── clients/
│       ├── base.py          Protocol ScraperClient
│       ├── practicas_pe.py  PracticasPeClient (httpx + BeautifulSoup)
│       └── bumeran.py       BumeranClient (httpx + BeautifulSoup)
└── tests/
    └── test_scrape.py       tests con clientes fake (sin salir a internet)
```

## Contrato de salida

Devuelve un array de `OfertaIn`. El `id` es el **hash SHA1 del URL** (24 chars), lo que garantiza idempotencia aguas abajo sin coordinación.

## Modo de fallo

Si uno de los dos clientes falla (timeout, 5xx, HTML inesperado), el servicio **no se cae**: loguea el error en formato JSON y continúa con los resultados del otro cliente. Solo devuelve 500 si fallan ambos.

## Convenciones de robustez

- **Selectores CSS tolerantes**: cada card que no parsea se ignora silenciosamente (`except Exception: continue`) para no tumbar todo el scrape por una card mal formada.
- **Sin estado entre requests**: cada llamada a `/scrape` es independiente.
- **Deduplicación por hash del URL**: si la misma oferta aparece en ambos portales, se devuelve una sola vez.
