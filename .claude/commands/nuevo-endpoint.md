---
description: Agrega un endpoint nuevo a un microservicio existente. Uso. /nuevo-endpoint <servicio> <método-path>. Ejemplo. /nuevo-endpoint storage GET /ofertas/{id}
---

# /nuevo-endpoint

Cuando el usuario invoque este comando, sigue estos pasos tal cual. Los argumentos son:
- `<servicio>`: alias corto del microservicio (`scraper`, `filter`, `storage`, `notification`).
- `<método>`: `GET`, `POST`, `PUT`, `DELETE`.
- `<path>`: la ruta del endpoint, en español y siguiendo la convención del proyecto (ej. `/ofertas`, `/ofertas/{id}/notificada`).

## 1. Validación

- Rechaza si el servicio no existe en la raíz del monorepo.
- Rechaza si el path no empieza con `/`.
- Rechaza si el método no es uno de los cuatro permitidos.
- Si el endpoint ya existe (mismo método + path en un router del servicio), avisa al usuario y pregunta si quiere editarlo en lugar de crearlo.

## 2. Variables derivadas

```
service_dir   = <servicio>-service
recurso       = primera porción del path tras el '/' (p. ej. 'ofertas', 'runs', 'kpis', 'config', 'notify')
router_file   = <servicio>-service/app/routers/<recurso>.py
schema_file   = <servicio>-service/app/schemas/<recurso>.py   (si el endpoint necesita request/response custom)
test_file     = <servicio>-service/tests/test_<recurso>.py
```

## 3. Flujo de agentes

Sigue el flujo de adentro hacia afuera, delegando a los agentes que corresponde:

1. **Agente `schemas`**: define `RequestBody` + `ResponseBody` si el endpoint los necesita. Agrega al `__init__.py` del paquete `schemas` si procede.

2. **Agente `repository`** (solo si `servicio == storage` y el endpoint lee/escribe BD): agrega el método necesario al `OfertaRepository` o `PipelineRunRepository`. Si el shape de la BD no cubre el caso, abre una migración con `/nueva-migracion`.

3. **Agente `services`** (si la lógica no cabe en 3-5 líneas del handler): crea o actualiza el service en `app/services/<nombre>_service.py`.

4. **Agente `clients`** (solo si el endpoint invoca un sistema externo nuevo): crea o actualiza el cliente en `app/clients/<nombre>.py`. Para un cliente totalmente nuevo, considera `/nuevo-cliente`.

5. **Agente `routers`**: agrega el handler al router del recurso. Si el recurso no tenía router, créalo:
   ```python
   # <servicio>-service/app/routers/<recurso>.py
   from fastapi import APIRouter

   router = APIRouter(tags=["<recurso>"])

   @router.<metodo>("<path>", response_model=<Schema>)
   def <handler>(...) -> <Schema>:
       ...
   ```
   Si es la primera vez que aparece este recurso, agrega `app.include_router(<recurso>.router)` en `app/main.py`.

6. **Agente `tests`**: agrega al menos dos tests al `test_<recurso>.py`:
   - Camino feliz (status esperado, shape del response).
   - Un caso de error (422 por campo desconocido, 404 si aplica, 503 si configuración falta).

## 4. Actualizaciones de documentación (obligatorio en el mismo PR)

- `<servicio>/docs/api-contract.md`: nueva entrada con método, path, request, response, errores posibles, ejemplo.
- `docs/api-contract.md` raíz: agregar la fila al mapa de endpoints.
- `<servicio>/state/estado.md`:
  - Mover el pendiente del endpoint (si estaba listado) a "Qué está hecho" con `[x]`.
  - Si no estaba listado, agregarlo como cerrado.

## 5. Comandos a correr desde el servicio

```bash
cd <servicio>-service

# Tests del servicio
pytest -q

# Levantar local para probar manualmente (opcional)
uvicorn app.main:app --reload --port <puerto>

# Verificar que Swagger muestra el endpoint
# http://localhost:<puerto>/docs
```

## 6. Qué dejar al usuario

Un resumen de 4-6 líneas:
- Qué endpoint quedó creado (método + path).
- Qué schemas se agregaron o modificaron.
- Qué archivos se tocaron.
- Si corrieron los tests y pasaron.
- Qué falta hacer manualmente (ej. probarlo con curl contra el stack real).

## 7. Convención de commits para este flujo

Después de terminar, el commit se arma con:

```
feat(<servicio>-service): add <método> <path>

<una línea sobre el por qué, si no es obvio>
```

Ejemplos:
```
feat(storage-service): add GET /ofertas/{id}
feat(filter-service): add POST /filter with experimental overrides
```

Sin `Co-Authored-By:` ni atribución a IA (ver §8.5 del CLAUDE.md raíz).

## 8. Qué NO hacer

- No crear endpoints "por si acaso". Cada ruta nueva debe estar en `<servicio>/docs/api-contract.md`.
- No duplicar endpoints parecidos en servicios distintos; si dos servicios necesitan la misma lógica, se queda en uno y el otro lo consume por HTTP.
- No romper el shape de un endpoint existente sin acordarlo primero: cambios incompatibles van por `/v2/<path>` o se discuten con el usuario.
- No olvidar el `response_model` en el handler.
- No olvidar actualizar los tres documentos (`<servicio>/docs/api-contract.md`, `docs/api-contract.md` raíz, `<servicio>/state/estado.md`) en el mismo PR.
