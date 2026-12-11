---
description: Crea una migración Alembic en storage-service siguiendo la convención YYYYMMDD_NNNN_<descripcion>.py. Uso. /nueva-migracion <descripcion-corta>. Ejemplo. /nueva-migracion add-source-to-ofertas
---

# /nueva-migracion

Cuando el usuario invoque este comando, sigue estos pasos tal cual. El argumento es la **descripción corta** en kebab-case (`add-source-to-ofertas`, `drop-score-column`, `add-index-on-fecha-deteccion`).

## 1. Validación

- Rechaza si el proyecto no tiene `storage-service/alembic/`. (Es el único micro con base de datos.)
- Rechaza si la descripción está vacía o tiene caracteres fuera de `[a-z0-9-]`.
- Antes de crear la migración, asegúrate de que el modelo ORM afectado ya fue modificado — Alembic autogenerate compara `Base.metadata` contra la BD; si el modelo no cambió, la migración saldrá vacía.

## 2. Variables derivadas

```
fecha        = fecha de hoy en formato YYYYMMDD (ej. 20261214)
siguiente_nn = NNNN de la última migración + 1 (zero-padded a 4 dígitos)
descripcion  = <descripcion-corta> con '-' → '_'
nombre       = <fecha>_<siguiente_nn>_<descripcion>.py
revision     = <siguiente_nn>                    (4 dígitos, ej. "0002")
down         = revision de la última migración  (ej. "0001")
```

Para obtener `siguiente_nn`, inspecciona `storage-service/alembic/versions/` y busca el mayor NNNN entre los nombres de archivo.

## 3. Pasos

### 3.1 Verificar el modelo ORM

Lee `storage-service/app/models/<entidad>.py` y confirma que refleja el cambio deseado. Si el modelo no fue tocado, detente y pide al usuario modificar el modelo primero (o indícale qué agregar).

### 3.2 Generar la migración con autogenerate

```bash
cd storage-service
alembic revision --autogenerate -m "<descripcion-corta>"
```

Alembic genera un archivo con un nombre auto, ej. `alembic/versions/a7f2c91b3e48_<descripcion>.py`.

### 3.3 Renombrar al patrón del proyecto

```bash
mv alembic/versions/<nombre-generado>.py alembic/versions/<fecha>_<siguiente_nn>_<descripcion>.py
```

Dentro del archivo, ajustar:

```python
revision: str = "<siguiente_nn>"       # ej. "0002"
down_revision: Union[str, None] = "<down>"   # ej. "0001"
```

### 3.4 Revisar el contenido autogenerado

Alembic **no acierta** en:
- Renombres de columna (los detecta como `drop_column` + `add_column` — hay que reescribirlo como `op.alter_column(..., new_column_name="...")`).
- Cambios de tipo con datos preexistentes (`VARCHAR → INT` necesita backfill o cast explícito).
- Columnas `NOT NULL` agregadas a tablas con datos (primero nullable + backfill + luego NOT NULL en migración separada).

Revisa el archivo línea por línea. Si hay dudas, pide al usuario antes de aplicar.

### 3.5 Confirmar que `upgrade()` y `downgrade()` están ambos implementados

Nunca una migración unidireccional. Si no se puede hacer downgrade (ej. la columna que se dropeó contenía datos únicos), discútelo con el usuario y agrega un comentario explicando el por qué en el `downgrade()`.

### 3.6 Aplicar localmente

```bash
# Con Postgres de docker-compose
docker compose up -d postgres
alembic upgrade head

# Verificar que subió
alembic current

# Opcional: probar downgrade y vuelta a subir
alembic downgrade -1
alembic upgrade head
```

### 3.7 Correr tests

```bash
pytest -q
```

Los tests usan SQLite in-memory via `conftest.py` y no corren Alembic; si el modelo ORM cambió, los tests deberían seguir pasando porque `Base.metadata.create_all(engine)` arma la BD desde cero.

## 4. Actualizaciones de documentación (obligatorio en el mismo PR)

- `storage-service/docs/database.puml`: actualizar entidades/columnas para reflejar el nuevo schema. Si agregaste índices, mencionarlos en la zona `<i>idx ...</i>` de la entidad.
- `docs/database.puml` raíz: espejo del cambio (el PUML general duplica el del servicio).
- `storage-service/state/estado.md`:
  - Agregar a "Qué está hecho": `[x] Migración <NNNN>_<descripcion>.py aplicada`.
  - Si cerraste un pendiente de BD, marcarlo.

## 5. Convención de commits

```
chore(storage-service): add <descripcion> migration
```

O, si la migración es parte de una feature mayor:

```
feat(storage-service): add <feature>

Includes alembic migration <NNNN>_<descripcion>.py.
```

Sin `Co-Authored-By:` ni atribución a IA.

## 6. Qué dejar al usuario

Un resumen de 4-6 líneas:
- Qué cambia el schema (columnas agregadas/eliminadas/modificadas).
- Número de la migración (`NNNN`).
- Si se aplicó localmente y los tests pasan.
- Qué falta hacer en producción (ej. ejecutar `alembic upgrade head` en el entorno de deploy).
- Si hay riesgo de downtime (ej. agregar un índice en una tabla grande), mencionarlo.

## 7. Qué NO hacer

- **Nunca modificar una migración ya pusheada a `develop` o `main`.** Se crea una nueva migración que corrija.
- No agregar una columna `NOT NULL` sin default a una tabla con datos — romperá al correr.
- No poner lógica de aplicación Python dentro del `upgrade()` que pueda cambiar (ej. llamar a un service). Si hay que backfillear, usa `op.execute("UPDATE ...")` con SQL explícito.
- No olvidar el `down_revision` — Alembic lo pone a veces en `None` y hay que corregirlo manualmente.
- No crear migraciones "vacías" solo para marcar un punto; si no hay cambios, no hay migración.
