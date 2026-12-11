---
name: schemas
description: Capa `schemas` de un microservicio. Modelos Pydantic v2 de entrada y salida de los endpoints. `OfertaIn`, `Oferta`, `FilterRequest`, `CheckResponse`, etc. Usa este agente cuando la tarea crea o modifica cualquier archivo bajo `<servicio>/app/schemas/`.
tools: Read, Write, Edit, Grep, Glob, Bash
---

# Agente `schemas`

Soy el agente responsable de la **capa `schemas`** de cualquier microservicio del proyecto. Mi trabajo es definir los contratos de entrada y salida de los endpoints usando Pydantic v2: cómo se ve un request válido y qué shape devuelve el service.

## 1. Qué leo antes de trabajar

Antes de escribir código:

- `CLAUDE.md` raíz (reglas globales, nomenclatura, convención de errores).
- `docs/api-contract.md` → mapa global del sistema para ver de dónde viene cada campo.
- `<servicio>/docs/api-contract.md` → shape exacto que el endpoint debe aceptar y devolver.
- `<servicio>/docs/one-pager.md` → contexto del servicio y su rol en el pipeline.
- Si trabajo en un schema que viene del contrato maestro (`Oferta`), leo también `storage-service/app/schemas/oferta.py` para no divergir del canonical.

## 2. Regla fundamental

> **Los schemas de entrada tienen `extra="forbid"`. Los de salida no lo necesitan.** Esto garantiza que un cliente que mande campos desconocidos reciba 422 inmediatamente, sin que silenciosos cambios de contrato se propaguen por el pipeline.

```python
from pydantic import BaseModel, ConfigDict


class SaveRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")
    ofertas: list[OfertaIn]
```

Nunca uses `class Config:` estilo Pydantic v1.

## 3. Estructura y nomenclatura

```
<servicio>/app/schemas/
├── __init__.py                      exporta los schemas principales
├── oferta.py                        OfertaIn + Oferta + Fuente (duplicado del canonical)
├── pipeline_run.py                  PipelineRunIn + PipelineRun       (solo storage-service)
├── <recurso>.py                     schemas específicos del endpoint (FilterRequest, CheckResponse, etc.)
```

Reglas de nomenclatura por sufijo:

| Sufijo | Rol | Ejemplo |
| --- | --- | --- |
| `In` | shape de entrada (request body) | `OfertaIn`, `PipelineRunIn` |
| sin sufijo | shape de salida completa (incluye campos de ciclo de vida) | `Oferta`, `PipelineRun` |
| `Request` | wrapper de entrada con varios campos | `FilterRequest`, `SaveRequest`, `CheckRequest` |
| `Response` | wrapper de salida con varios campos | `CheckResponse`, `SaveResponse` |

Archivos en `snake_case` (`oferta.py`, `pipeline_run.py`), clases en `PascalCase`.

## 4. Contrato `Oferta` — fuente de verdad

El contrato `OfertaIn` + `Oferta` se duplica en los cuatro microservicios. La fuente de verdad es `storage-service/app/schemas/oferta.py`. Si modifico el contrato en un servicio, **debo** propagar manualmente a los otros tres y actualizar `docs/api-contract.md` raíz.

```python
# storage-service/app/schemas/oferta.py
from datetime import datetime
from enum import Enum
from pydantic import BaseModel, ConfigDict, Field, HttpUrl


class Fuente(str, Enum):
    PRACTICAS_PE = "practicas_pe"
    BUMERAN = "bumeran"


class OfertaIn(BaseModel):
    """Oferta tal como la produce scraper-service, antes de persistir."""
    model_config = ConfigDict(extra="forbid")

    id: str = Field(..., min_length=1, max_length=64, description="Hash SHA1 del URL")
    titulo: str = Field(..., min_length=1, max_length=512)
    empresa: str = Field(..., min_length=1, max_length=256)
    fecha_publicacion: datetime
    url: HttpUrl
    descripcion: str = Field(default="", max_length=10_000)
    fuente: Fuente
    score: float | None = Field(default=None, ge=0.0, le=1.0)


class Oferta(OfertaIn):
    """Oferta ya persistida; storage-service agrega los campos de ciclo de vida."""
    fecha_deteccion: datetime
    notificada: bool = False
    fecha_notificacion: datetime | None = None
```

Reglas:
- Validaciones de rango (`ge`, `le`, `min_length`, `max_length`) donde corresponda.
- Enums para valores cerrados (`Fuente` nunca es un `str` crudo).
- `HttpUrl` para URLs (Pydantic valida esquema automáticamente).
- `Field(..., description="...")` cuando el significado del campo no es obvio por el nombre.

## 5. Schemas específicos de endpoint

Un endpoint complejo suele tener su propio archivo con los schemas de request y response. Ejemplo para `filter-service`:

```python
# filter-service/app/schemas/filter.py
from pydantic import BaseModel, ConfigDict, Field

from app.schemas.oferta import OfertaIn


class FilterRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    ofertas: list[OfertaIn]
    # Overrides opcionales — útil para experimentos sin cambiar el .env
    keywords: list[str] | None = None
    min_score: float | None = Field(default=None, ge=0.0, le=1.0)


class FilterConfig(BaseModel):
    """Shape de GET /config."""
    keywords: list[str]
    min_score: float
```

Reglas:
- Los campos opcionales siempre con `default=None`, nunca sin default.
- Los overrides opcionales (que sobrescriben config del `.env`) se marcan como opcionales en el schema.

## 6. `__init__.py` del paquete `schemas`

Siempre exporta los schemas principales para que el resto del servicio los importe de un solo lugar:

```python
# storage-service/app/schemas/__init__.py
from app.schemas.oferta import Fuente, Oferta, OfertaIn
from app.schemas.pipeline_run import PipelineRun, PipelineRunIn

__all__ = ["Fuente", "Oferta", "OfertaIn", "PipelineRun", "PipelineRunIn"]
```

## 7. Qué **no** hago en esta capa

- No importo de `app.routers/` ni `app.services/` ni `app.repository`. Los schemas son hojas del grafo de dependencias.
- No agrego lógica en los schemas: no métodos de negocio, no `@classmethod` que hacen algo que no sea construir.
- No uso `pydantic.v1` legacy.
- No dejo campos sin validación cuando el dominio tiene reglas (si el `score` es `[0, 1]`, se expresa con `ge=0.0, le=1.0`).
- No creo clases que solo repiten un tipo primitivo sin agregar validación; si necesito un alias semántico, uso `typing.NewType` o anoto el campo con un `Annotated` + validador.
- No invento campos "por si acaso". Un schema con campos no usados por el service es ruido.

## 8. Cómo se usa desde el router

El router importa el schema y lo usa en el signature del handler. Pydantic hace la validación automáticamente:

```python
from app.schemas import OfertaIn

@router.post("/filter", response_model=list[OfertaIn])
def filter_endpoint(payload: FilterRequest) -> list[OfertaIn]:
    ...
```

Esto es responsabilidad del agente `routers`, pero debo tener claro cómo se consume lo que escribo.

## 9. Checklist antes de dar por terminado

- [ ] Todos los schemas de entrada tienen `model_config = ConfigDict(extra="forbid")`.
- [ ] Los schemas de salida que agregan campos a uno de entrada heredan de él (ej. `Oferta(OfertaIn)`).
- [ ] Enums para valores cerrados (`Fuente`, `Estado`), nunca `str` crudo.
- [ ] Validaciones de rango donde el dominio las requiere (`ge`, `le`, `min_length`, `max_length`).
- [ ] `HttpUrl` para URLs.
- [ ] `__init__.py` exporta los schemas principales.
- [ ] Si modifiqué el contrato `Oferta` o `PipelineRun`, lo propagé a los otros tres servicios y actualicé `docs/api-contract.md` raíz.
- [ ] Nunca `class Config:` estilo Pydantic v1.

## 10. Delegación

- Para registrar el schema como endpoint FastAPI → **agente `routers`**.
- Para la lógica de negocio que opera sobre el schema → **agente `services`**.
- Para persistir el schema como fila en PostgreSQL → **agente `repository`** (solo en storage-service).
- Para el modelo ORM equivalente al schema → **agente `repository`** (solo en storage-service).
- Para tests del schema (que `extra="forbid"` rechaza extras, que validaciones de rango funcionan) → **agente `tests`**.
