# storage-service · Estado

## Estado actual

- **Versión**: 0.1.0
- **Rama estable**: `main`
- **Última modificación**: migración inicial con las dos tablas, repositorios y endpoints completos.
- **Observación**: es el micro más maduro del sistema porque fue el primero en construirse (orden de construcción recomendado por el Doc: storage primero, define el contrato).

### Qué está hecho

- [x] Esquema PostgreSQL con tablas `ofertas` y `pipeline_runs`, índices en `fecha_deteccion`, `fuente` y `fecha_ejecucion`.
- [x] Migración inicial `20261113_0001_initial_schema.py` en Alembic.
- [x] `POST /check` + `POST /save` con idempotencia garantizada (`ON CONFLICT DO NOTHING`).
- [x] `GET /ofertas` con filtros: `fuente`, `min_score`, `solo_notificadas`, `search`, `limit`.
- [x] `POST /ofertas/{id}/notificada` — devuelve 404 si el id no existe.
- [x] `POST /runs` con upsert por PK (reintentos de n8n no duplican).
- [x] `GET /runs` con `limit` configurable.
- [x] `GET /kpis` con semáforo del pipeline (`ok` / `warning` / `error`).
- [x] `GET /health` con chequeo activo de la DB (`SELECT 1`).
- [x] Tests que cubren: idempotencia de save, check, filtros de listado, 404 en notificada, KPIs sin datos / con un run / con run en error.
- [x] Pydantic v2 con `extra="forbid"` en todos los bodies.
- [x] Dockerfile corre `alembic upgrade head` antes de arrancar uvicorn.

## Pendientes específicos

### Datos y consultas

- [ ] Paginación real en `GET /ofertas` (hoy solo `limit`, falta `offset` o cursor).
- [ ] Ordenamiento configurable en `GET /ofertas` (hoy fijo: `fecha_deteccion desc`).
- [ ] Endpoint `GET /ofertas/{id}` para traer una oferta puntual con todos sus campos.
- [ ] Soft-delete de ofertas (`fecha_archivado`) para esconder sin perder historial.

### KPIs y métricas

- [ ] Agregar a `/kpis`: breakdown por fuente, histograma de scores, ofertas por día (últimos 30 días para charts).
- [ ] Endpoint `/metrics` en formato Prometheus (contadores de saves, latencia de /check, errores).
- [ ] `tasa_filtrado` actualmente mira **solo el último run**; sería más útil un promedio móvil de 7 días.

### Observabilidad

- [ ] Logs JSON estructurados por línea — hoy el formato es básico.
- [ ] Trace IDs para seguir una ejecución del pipeline a través de los 4 micros (correlación cross-service).

### Base de datos

- [ ] Backup automatizado del volumen `pgdata`.
- [ ] Índice adicional en `ofertas(notificada, fecha_deteccion)` si `solo_notificadas=false` se vuelve consulta caliente.
- [ ] Particionado por mes de `ofertas` si el volumen histórico crece a >100k filas.

## Decisiones pendientes

- **¿Separar `ofertas` activas vs históricas?** Cuando una oferta cumple > 30 días desde `fecha_publicacion` probablemente ya expiró. Moverla a `ofertas_historico` aligeraría las consultas.
- **¿`pipeline_runs` debería referenciar a `ofertas`?** Hoy es independiente. Agregar una tabla puente `run_ofertas (run_id, oferta_id)` permitiría saber qué ofertas específicas se detectaron en qué run.
- **¿JSON Schema versionado de Oferta?** El contrato se duplica en los 4 micros. Si cambia, hoy hay que acordarse manualmente de propagar. Alternativa: publicar el schema en `/schema/oferta.json` y que los otros lo lean al arrancar (complica deploy).

## Pendientes de documentación

- [ ] Guía de `alembic revision --autogenerate` con las convenciones del proyecto (nombres de archivo, prefix `YYYYMMDD_NNNN_`).
- [ ] Runbook: qué hacer si la BD se corrompe, cómo restaurar desde el volumen, cómo recrear las ofertas a partir de los `pipeline_runs`.
