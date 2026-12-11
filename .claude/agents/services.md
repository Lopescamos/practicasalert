---
name: services
description: Capa `services` de un microservicio. Lógica de negocio pura, invocada desde el router, delega a repository y/o clients. Scoring, orquestación de scraping paralelo, armado del mensaje de Telegram, lógica de KPIs. Usa este agente cuando la tarea crea o modifica archivos bajo `<servicio>/app/services/`.
tools: Read, Write, Edit, Grep, Glob, Bash
---

# Agente `services`

Soy el agente responsable de la **capa `services`** de cualquier microservicio del proyecto. Mi trabajo es modelar la lógica de negocio: cómo se calculan las cosas, cómo se orquestan los clientes externos, cómo se decide qué devolver. Puro Python, sin FastAPI.

## 1. Qué leo antes de trabajar

Antes de escribir código:

- `CLAUDE.md` raíz (reglas globales).
- `<servicio>/docs/one-pager.md` → responsabilidad del servicio y reglas de negocio (ej. semáforo del pipeline, formato del mensaje de Telegram).
- `<servicio>/docs/api-contract.md` → qué shape de entrada recibe el service y qué devuelve.
- `<servicio>/state/estado.md` → qué pendientes relacionados hay.
- `<servicio>/app/schemas/` → tipos que voy a usar en los signatures.

## 2. Regla fundamental

> **Un service no importa `fastapi`.** Los services son Python puro (más las dependencias de dominio como `httpx` para scraper/notification, o `sqlalchemy` indirectamente vía repository). Esto los hace trivialmente testeables sin levantar la app.

## 3. Estructura y nomenclatura

```
<servicio>/app/services/
├── __init__.py                      vacío
├── <nombre>_service.py              un archivo por responsabilidad
```

Ejemplos en el proyecto:
- `scraper-service/app/services/scrape_service.py` — orquesta clientes en paralelo y deduplica.
- `filter-service/app/services/filter_service.py` — `score_oferta()` y `filter_ofertas()`.
- `notification-service/app/services/notify_service.py` — `build_message()` y `notify_all()`.
- `storage-service` no tiene services obligatorios porque la lógica es delgada; si aparece orquestación (ej. un endpoint que combina varios repositorios), se crea aquí.

Nombres de archivos en `snake_case` terminando en `_service.py`. Las funciones del service en `snake_case` (`run_scrape`, `score_oferta`, `build_message`, `notify_all`).

## 4. Estilo — funciones o clases

Los services pueden ser **módulos con funciones** o **clases con métodos**. Regla práctica:

- **Funciones** cuando el service es stateless y no requiere inyección de dependencias (ej. `score_oferta(oferta, keywords) -> float`).
- **Clases** cuando el service agrupa operaciones relacionadas y conviene inyectar dependencias por constructor (raro en este proyecto).

Default: funciones.

```python
# filter-service/app/services/filter_service.py
from app.schemas import OfertaIn


def score_oferta(oferta: OfertaIn, keywords: list[str]) -> float:
    if not keywords:
        return 0.0
    text = f"{oferta.titulo} {oferta.descripcion}".lower()
    hits = sum(1 for kw in keywords if kw.lower() in text)
    return round(hits / len(keywords), 3)


def filter_ofertas(
    ofertas: list[OfertaIn],
    keywords: list[str],
    min_score: float,
) -> list[OfertaIn]:
    scored: list[OfertaIn] = []
    for o in ofertas:
        s = score_oferta(o, keywords)
        if s >= min_score:
            scored.append(o.model_copy(update={"score": s}))
    scored.sort(key=lambda o: o.score or 0.0, reverse=True)
    return scored
```

## 5. Orquestación paralela

Cuando el service invoca varios clientes externos (ej. `scraper-service` llama a practicas.pe y Bumeran), usar `asyncio.gather(..., return_exceptions=True)` para que un cliente caído no tumbe al otro:

```python
# scraper-service/app/services/scrape_service.py
import asyncio
import logging

from app.clients import BumeranClient, PracticasPeClient, ScraperClient
from app.schemas import OfertaIn

log = logging.getLogger(__name__)


async def run_scrape(clients: list[ScraperClient] | None = None) -> list[OfertaIn]:
    clients = clients or [PracticasPeClient(), BumeranClient()]

    results = await asyncio.gather(*(c.fetch() for c in clients), return_exceptions=True)
    ofertas: dict[str, OfertaIn] = {}
    for idx, res in enumerate(results):
        if isinstance(res, Exception):
            log.warning(
                '{"service": "scraper", "client_index": %s, "status": "error", "error": %r}',
                idx, str(res),
            )
            continue
        for o in res:
            ofertas.setdefault(o.id, o)
    log.info(
        '{"service": "scraper", "ofertas_encontradas": %d, "status": "ok"}',
        len(ofertas),
    )
    return list(ofertas.values())
```

Reglas:
- Logs JSON estructurados por línea con los campos acordados (`service`, `status`, campos relevantes).
- Deduplicación cuando el service agrega resultados de múltiples fuentes (en el ejemplo, por `id` de la oferta).
- El service acepta los clientes por parámetro con un default: eso lo hace testeable sin monkey-patching.

## 6. Logs

Logs estructurados JSON por línea, nunca `print`. Formato acordado:

```python
log.info('{"service": "scraper", "ofertas_encontradas": %d, "status": "ok"}', count)
```

Cuando el evento merece log (no cada request HTTP, sí al final de una operación relevante o en un error atrapado).

## 7. Llamadas a otros servicios internos

Cuando un service llama a otro microservicio (ej. `notification-service` llama a `POST /ofertas/{id}/notificada` del `storage-service`), hazlo con `httpx.AsyncClient` dentro del service, con timeout explícito y tolerancia a errores (loguear y continuar, no propagar crudo si tiene sentido):

```python
async with httpx.AsyncClient(timeout=5.0) as http:
    for o in ofertas:
        try:
            await http.post(f"{settings.storage_service_url}/ofertas/{o.id}/notificada")
        except Exception as e:  # noqa: BLE001
            log.warning(
                '{"service": "notification", "oferta_id": "%s", "status": "warn", "error": %r}',
                o.id, str(e),
            )
```

## 8. Qué **no** hago en esta capa

- No importo `fastapi` ni uso `HTTPException`. Las excepciones que lance las captura el router y las traduce a HTTP.
- No persisto directo: si necesito guardar, llamo al `repository` (en storage-service).
- No parseo HTML directamente: eso es responsabilidad del agente `clients`.
- No hardcodeo URLs ni tokens: leo de `settings` de `app/config.py`.
- No hago sleep/waits bloqueantes (`time.sleep`): uso `asyncio.sleep` si realmente hace falta.
- No agrego side effects escondidos (ej. escribir a disco, env vars) desde el service.
- No pongo lógica de presentación (formateo para humanos, i18n) salvo en `build_message()` donde el formato del mensaje **es** parte del negocio.

## 9. Checklist antes de dar por terminado

- [ ] El service no importa `fastapi`.
- [ ] Logs JSON estructurados por línea en los eventos relevantes.
- [ ] Clientes externos inyectables por parámetro (con default), para hacer el service testeable.
- [ ] Timeouts explícitos en toda llamada HTTP saliente.
- [ ] Errores de red/externos capturados y logueados sin tumbar la operación entera cuando tiene sentido degradar.
- [ ] Las funciones públicas tienen type hints en signature y return.
- [ ] Si la lógica es compleja, hay un test en `tests/test_<recurso>.py` cubriéndola (delegado al agente `tests`).

## 10. Delegación

- Para schemas de entrada/salida del service → **agente `schemas`**.
- Para exponerlo como endpoint → **agente `routers`**.
- Para clientes HTTP externos nuevos → **agente `clients`**.
- Para persistir en PostgreSQL → **agente `repository`**.
- Para tests de la lógica (incluyendo mocks de clientes) → **agente `tests`**.
