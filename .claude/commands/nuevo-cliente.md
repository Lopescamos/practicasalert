---
description: Agrega un cliente HTTP externo a scraper-service o notification-service siguiendo el patrón Protocol + implementación. Uso. /nuevo-cliente <servicio> <nombre>. Ejemplo. /nuevo-cliente scraper computrabajo
---

# /nuevo-cliente

Cuando el usuario invoque este comando, sigue estos pasos tal cual. Los argumentos son:
- `<servicio>`: `scraper` o `notification` (los únicos dos que tienen `app/clients/`).
- `<nombre>`: nombre del sistema externo en kebab-case o snake_case (`computrabajo`, `email`, `slack`, `teams`).

## 1. Validación

- Rechaza si el servicio no es `scraper` o `notification`. Los otros dos (`filter`, `storage`) no tienen `app/clients/`.
- Rechaza si `<servicio>-service/app/clients/<nombre>.py` ya existe.
- Rechaza si `<nombre>` tiene caracteres fuera de `[a-z0-9_]` (tras convertir guiones a underscores).

## 2. Variables derivadas

```
service_dir   = <servicio>-service
package_name  = <nombre> con '-' → '_'       (ej. 'computrabajo', 'ms_teams')
class_name    = <Nombre>Client en PascalCase (ej. ComputrabajoClient, MsTeamsClient)
client_file   = <servicio>-service/app/clients/<package_name>.py
```

## 3. Pasos

### 3.1 Crear el archivo del cliente

**Para `scraper-service` (debe implementar `ScraperClient`):**

```python
# scraper-service/app/clients/<package_name>.py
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


class <ClassName>Client:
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
            r = await client.get(self._settings.scraper_<package_name>_url)
            r.raise_for_status()
            return list(self._parse(r.text))
        finally:
            if owns:
                await client.aclose()

    def _parse(self, html: str) -> Iterable[OfertaIn]:
        soup = BeautifulSoup(html, "lxml")
        for card in soup.select("<selectores-del-portal>"):
            try:
                oferta = self._parse_card(card)
                if oferta is not None:
                    yield oferta
            except Exception:  # noqa: BLE001
                continue

    def _parse_card(self, card: Tag) -> OfertaIn | None:
        # TODO: inspeccionar el HTML real de <nombre> para definir selectores correctos.
        link = card.select_one("a[href]")
        titulo_el = card.select_one("h2, h3, .title")
        empresa_el = card.select_one(".company")
        if not (link and titulo_el and empresa_el):
            return None

        url = link.get("href", "").strip()
        if not url.startswith("http"):
            url = f"<base-url-del-portal>{url}"

        return OfertaIn(
            id=_hash_url(url),
            titulo=titulo_el.get_text(strip=True),
            empresa=empresa_el.get_text(strip=True),
            fecha_publicacion=datetime.now(tz=timezone.utc),
            url=url,
            descripcion="",
            fuente=Fuente.<CONSTANTE_NUEVA>,
            score=None,
        )
```

Si el portal es una **nueva fuente**, también hay que agregar el valor al enum `Fuente` en `app/schemas/oferta.py` (y propagar a los otros tres servicios). Usa el flujo del agente `schemas` para eso.

**Para `notification-service`:**

```python
# notification-service/app/clients/<package_name>.py
from __future__ import annotations

import httpx


class <ClassName>Client:
    def __init__(self, <params-de-auth>, client: httpx.AsyncClient | None = None) -> None:
        self._<params-de-auth> = <params-de-auth>
        self._client = client

    async def send(self, <args>) -> dict:
        client = self._client or httpx.AsyncClient(timeout=10.0)
        owns = self._client is None
        try:
            r = await client.post("<endpoint>", json={...})
            r.raise_for_status()
            return r.json()
        finally:
            if owns:
                await client.aclose()
```

### 3.2 Agregar al `__init__.py` del paquete `clients`

```python
# <servicio>-service/app/clients/__init__.py
from app.clients.base import ScraperClient
from app.clients.practicas_pe import PracticasPeClient
from app.clients.bumeran import BumeranClient
from app.clients.<package_name> import <ClassName>Client   # ← nuevo

__all__ = ["ScraperClient", "PracticasPeClient", "BumeranClient", "<ClassName>Client"]
```

### 3.3 Agregar las nuevas variables de entorno

En `<servicio>-service/app/config.py` (`Settings`):

```python
scraper_<package_name>_url: str = "<url-del-listado>"
```

En `<servicio>-service/.env.example`:

```
SCRAPER_<PACKAGE_NAME>_URL=<url-del-listado>
```

### 3.4 Registrar el cliente en el service

**En `scraper-service`**, el service orquesta los clientes:

```python
# scraper-service/app/services/scrape_service.py
from app.clients import BumeranClient, PracticasPeClient, <ClassName>Client, ScraperClient

async def run_scrape(clients: list[ScraperClient] | None = None) -> list[OfertaIn]:
    clients = clients or [PracticasPeClient(), BumeranClient(), <ClassName>Client()]
    ...
```

**En `notification-service`**, el service nuevo probablemente requiere un endpoint o un dispatcher propio; discútelo con el usuario antes de agregarlo al `notify_service.py`.

### 3.5 Agregar un test con `FakeClient`

```python
# <servicio>-service/tests/test_<recurso>.py
@pytest.mark.asyncio
async def test_<cliente>_devuelve_ofertas_parseadas():
    cliente = <ClassName>Client(client=<httpx-mock-con-html-fijo>)
    ofertas = await cliente.fetch()
    assert len(ofertas) >= 1
    assert ofertas[0].fuente == Fuente.<CONSTANTE_NUEVA>
```

Para el mock de httpx, usa `respx` o inyecta un `httpx.AsyncClient` con `MockTransport`. Guarda un HTML de ejemplo en `tests/fixtures/<package_name>_sample.html` si el parsing es complejo.

## 4. Actualizaciones de documentación (obligatorio en el mismo PR)

- `<servicio>/docs/one-pager.md`: agregar el cliente a la sección "Dependencias externas" y a "Arquitectura interna".
- `<servicio>/docs/structurizr.dsl`: agregar el `container` del cliente y la relación hacia el sistema externo correspondiente.
- `<servicio>/state/estado.md`: marcar como cerrado el pendiente del cliente nuevo si estaba en la lista; agregarlo si no.

## 5. Convención de commits

```
feat(<servicio>-service): add <nombre> client
```

Ejemplo:

```
feat(scraper-service): add computrabajo client with tolerant selectors
```

Sin `Co-Authored-By:` ni atribución a IA.

## 6. Qué dejar al usuario

Un resumen de 4-6 líneas:
- Qué cliente quedó agregado y a qué sistema externo apunta.
- Qué variables de entorno nuevas hay que configurar.
- Si se agregó al enum `Fuente` (para `scraper-service`), recordar que debe propagarse a los otros 3 micros.
- Si los selectores CSS del parser son tentativos: avisar que hay que validar contra HTML real del portal.
- Qué tests se agregaron.

## 7. Qué NO hacer

- No agregar un cliente sin `User-Agent` identificable (scraping).
- No olvidar el `timeout` explícito.
- No usar selectores CSS frágiles sin fallback (`except: continue` en el parsing de cada card).
- No olvidar actualizar los **cuatro** servicios si el nuevo cliente introduce un valor en el enum `Fuente`.
- No agregar un canal de notificación (ej. Email, Teams) al `notify_service.py` como un `if/elif` — mejor un patrón `NotificationChannel` con adaptadores, discutido antes.
