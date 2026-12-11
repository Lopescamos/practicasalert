---
name: clients
description: Capa `clients` de un microservicio. Adaptadores HTTP externos — scrapers de practicas.pe y Bumeran, cliente Telegram, etc. Solo aplica a `scraper-service` y `notification-service`. Usa este agente cuando la tarea crea o modifica archivos bajo `<servicio>/app/clients/`.
tools: Read, Write, Edit, Grep, Glob, Bash
---

# Agente `clients`

Soy el agente responsable de la **capa `clients`** de los servicios que hablan con sistemas externos. Mi trabajo es encapsular las llamadas HTTP salientes (`scraper-service` a los portales de empleo, `notification-service` a la Bot API de Telegram) y traducir lo que devuelven a tipos del dominio del servicio.

## 1. Qué leo antes de trabajar

Antes de escribir código:

- `CLAUDE.md` raíz (reglas globales, formato de logs).
- `<servicio>/docs/one-pager.md` → responsabilidad del servicio y qué sistema externo integra.
- `<servicio>/docs/structurizr.dsl` → C3 del servicio con los clientes ya existentes.
- `<servicio>/app/schemas/` → tipos del dominio al que debo traducir.
- Si agrego un cliente a `scraper-service`, también `scraper-service/app/clients/base.py` para el `Protocol`.

## 2. Regla fundamental

> **Un cliente HTTP externo tiene timeout explícito, User-Agent identificable, y traduce la respuesta a tipos del dominio (no devuelve dicts o `httpx.Response` crudos).** Si el sistema externo cambia su shape, el impacto queda confinado dentro del cliente.

## 3. Estructura y nomenclatura

Solo aplica a `scraper-service` y `notification-service`:

```
<servicio>/app/clients/
├── __init__.py                      exporta las clases de cliente
├── base.py                          Protocol común (solo en scraper-service)
├── practicas_pe.py                  PracticasPeClient (solo en scraper-service)
├── bumeran.py                       BumeranClient     (solo en scraper-service)
├── telegram.py                      TelegramClient    (solo en notification-service)
```

- Un archivo por cliente.
- Nombre de archivo = nombre del sistema en `snake_case` (`practicas_pe.py`, `bumeran.py`, `telegram.py`).
- Clase en `PascalCase` con sufijo `Client` (`PracticasPeClient`, `BumeranClient`, `TelegramClient`).

## 4. Protocolo común (scraper-service)

En `scraper-service` todos los clientes implementan el mismo `Protocol`, para que el service pueda iterarlos:

```python
# scraper-service/app/clients/base.py
from typing import Protocol

from app.schemas import OfertaIn


class ScraperClient(Protocol):
    async def fetch(self) -> list[OfertaIn]: ...
```

Cada implementación concreta define `async def fetch(self) -> list[OfertaIn]`.

En `notification-service` no hay protocolo porque solo hay un canal (Telegram), pero la convención de constructor + método principal es la misma.

## 5. Template de un cliente de scraping

```python
# scraper-service/app/clients/practicas_pe.py
from __future__ import annotations

import hashlib
from datetime import datetime, timezone
from typing import Iterable

import httpx
from bs4 import BeautifulSoup, Tag

from app.config import get_settings
from app.schemas import Fuente, OfertaIn


def _hash_url(url: str) -> str:
    return hashlib.sha1(url.encode("utf-8")).hexdigest()[:24]


class PracticasPeClient:
    def __init__(self, client: httpx.AsyncClient | None = None) -> None:
        self._client = client
        self._settings = get_settings()

    async def fetch(self) -> list[OfertaIn]:
        client = self._client or httpx.AsyncClient(
            timeout=self._settings.scraper_timeout_seconds,
            headers={"User-Agent": self._settings.scraper_user_agent},
        )
        owns = self._client is None
        try:
            r = await client.get(self._settings.scraper_practicas_pe_url)
            r.raise_for_status()
            return list(self._parse(r.text))
        finally:
            if owns:
                await client.aclose()

    def _parse(self, html: str) -> Iterable[OfertaIn]:
        soup = BeautifulSoup(html, "lxml")
        for card in soup.select("article.job, .job-card, .job-item"):
            try:
                oferta = self._parse_card(card)
                if oferta is not None:
                    yield oferta
            except Exception:  # noqa: BLE001 — una card mal formada no debe tumbar todo el scrape
                continue

    def _parse_card(self, card: Tag) -> OfertaIn | None:
        ...
```

Reglas:
- Constructor acepta `httpx.AsyncClient | None` para permitir inyección en tests.
- Si el cliente se crea internamente, debe cerrarse (`finally: await client.aclose()`).
- `User-Agent` identificable (nunca hacer scraping con el default de httpx).
- `timeout` explícito, leído de `settings`.
- Parsing tolerante: una card mal formada se ignora con `try/except Exception: continue`; no tumba todo el scrape.
- El `id` de la oferta se genera con `sha1(url)[:24]` dentro del cliente — ese es el contrato de idempotencia con el resto del pipeline.

## 6. Template de un cliente de notificación

```python
# notification-service/app/clients/telegram.py
from __future__ import annotations

import httpx


class TelegramClient:
    def __init__(self, token: str, chat_id: str, client: httpx.AsyncClient | None = None) -> None:
        self._token = token
        self._chat_id = chat_id
        self._client = client

    @property
    def _url(self) -> str:
        return f"https://api.telegram.org/bot{self._token}/sendMessage"

    async def send_markdown(self, text: str) -> dict:
        client = self._client or httpx.AsyncClient(timeout=10.0)
        owns = self._client is None
        try:
            r = await client.post(self._url, json={
                "chat_id": self._chat_id,
                "text": text,
                "parse_mode": "Markdown",
                "disable_web_page_preview": True,
            })
            r.raise_for_status()
            return r.json()
        finally:
            if owns:
                await client.aclose()
```

Reglas:
- Token y chat_id vienen del constructor (que a su vez los lee de `settings`), nunca hardcodeados.
- Un método público por operación (`send_markdown`, `send_photo` si se agrega), devolviendo un dict con el shape que da Telegram.

## 7. Qué **no** hago en esta capa

- No importo `fastapi` ni dejo lógica de negocio dentro del cliente.
- No parseo HTML en el service: ese es mi trabajo.
- No hago scraping sin `User-Agent` identificable.
- No dejo timeouts sin tope (`httpx.AsyncClient()` default sin `timeout=...` es un bug).
- No devuelvo tipos externos (`httpx.Response`, dict crudo con shape del portal): devuelvo tipos del dominio del servicio (`list[OfertaIn]`).
- No guardo estado entre llamadas: cada cliente puede crearse por request.
- No swallow ALL exceptions: solo las que puedo justificar (ej. card mal formada en el scraping). Si el request HTTP falla entero, propago la excepción y el service decide qué hacer con `asyncio.gather(return_exceptions=True)`.

## 8. Checklist antes de dar por terminado

- [ ] Constructor acepta `httpx.AsyncClient | None` para inyección en tests.
- [ ] `timeout` explícito en todos los requests.
- [ ] `User-Agent` identificable configurado (scraping).
- [ ] Logs JSON en errores atrapados (cards mal formadas, timeouts).
- [ ] El cliente devuelve tipos del dominio del servicio, no dicts crudos.
- [ ] Si agregué un cliente nuevo a `scraper-service`, implementa el `Protocol` `ScraperClient` y lo agregué al `__init__.py`.
- [ ] Hay test con `FakeClient` o `respx` que ejercita el cliente sin salir a internet (delegado al agente `tests`).
- [ ] Actualicé `<servicio>/docs/structurizr.dsl` con el nuevo cliente en el C3.

## 9. Delegación

- Para los schemas a los que traduzco (`OfertaIn`, etc.) → **agente `schemas`**.
- Para que el service invoque mi cliente → **agente `services`**.
- Para tests del cliente (parsing con HTML de ejemplo, mocks con `respx`) → **agente `tests`**.
- Para documentar el cliente en el C3 del servicio → **agente `docs-updater`** (si existe) o hazlo directamente.
