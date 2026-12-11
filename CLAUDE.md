# CLAUDE.md — PracticasAlert

Reglas globales del monorepo para Claude Code. Este archivo vive en la raíz y aplica a todos los servicios. Cada servicio tiene además su propio `<servicio>/docs/one-pager.md` con su responsabilidad, endpoints y stack específicos.

Autor: Kevin Edu Lopez Montalvo (U20241D958) · Lima, Perú.

---

## 1. Qué es este proyecto

**PracticasAlert** es un pipeline ETL distribuido en microservicios FastAPI que monitorea portales de empleo peruanos (practicas.pe, Bumeran), filtra ofertas de prácticas pre-profesionales por un perfil técnico configurable, persiste el historial en PostgreSQL para evitar alertas duplicadas y notifica al candidato por Telegram. n8n encadena los cuatro servicios y hace scheduling diario.

Si vas a programar o responder una pregunta sobre el proyecto, lee primero el documento que corresponda; nunca contestes de memoria si la respuesta vive en un `.md`.

### Documentos de referencia

| Tema | Documento |
| --- | --- |
| Visión general, alcance, usuarios, stack | `docs/one-pager.md` |
| Mapa de todos los endpoints del sistema | `docs/api-contract.md` |
| Modelo de datos global | `docs/database.puml` |
| C1 Contexto + C2 Contenedores (C4) | `docs/structurizr.dsl` |
| Pendientes transversales y roadmap | `state/pendientes-generales.md` |
| Detalle de cada microservicio | `<servicio>/docs/one-pager.md` |
| Contrato de API de cada microservicio | `<servicio>/docs/api-contract.md` |
| Componentes internos de cada micro (C3) | `<servicio>/docs/structurizr.dsl` |
| Estado vivo de cada microservicio | `<servicio>/state/estado.md` |

---

## 2. Stack y convenciones generales

- **Lenguaje:** Python 3.12 en los cuatro servicios.
- **Gestor de dependencias:** setuptools vía `pyproject.toml`, un `pyproject.toml` y un `.venv/` por servicio.
- **Framework HTTP:** FastAPI + Pydantic v2 (con `extra="forbid"` en todos los bodies de entrada).
- **Persistencia (solo `storage-service`):** SQLAlchemy 2 + psycopg 3 + Alembic. PostgreSQL 16, una sola base y un solo esquema.
- **Orquestación:** n8n (no es código del repo; vive en `docker-compose.yml` y se configura visualmente).
- **Scraping:** httpx + BeautifulSoup + lxml.
- **Notificaciones:** Telegram Bot API vía httpx.
- **Calidad:** pytest + pytest-asyncio + respx para mocks HTTP.

### Nomenclatura

| Qué | Convención | Ejemplo |
| --- | --- | --- |
| Repositorio y carpeta raíz | una palabra compuesta, kebab-case | `practicas-alert` |
| Carpeta del servicio | kebab-case con sufijo `-service` | `scraper-service` |
| Paquete Python dentro del servicio | siempre `app` (simple, sin anidar namespaces) | `app/` |
| Módulos dentro de `app/` | snake_case | `scrape_service.py` |
| Clases | PascalCase | `OfertaIn`, `PracticasPeClient` |
| Funciones y variables | snake_case | `run_scrape`, `min_score` |
| Constantes / env vars | MAYÚSCULAS con guion bajo | `DATABASE_URL`, `TELEGRAM_BOT_TOKEN` |
| Tablas | plural, snake_case | `ofertas`, `pipeline_runs` |
| URLs | minúscula, en español (siguen la convención del backend) | `/ofertas`, `/runs`, `/kpis` |
| Schemas Pydantic | PascalCase + sufijo según rol | `OfertaIn`, `Oferta`, `FilterRequest`, `CheckResponse` |

### Estructura del monorepo

```
practicas-alert/
├── CLAUDE.md                       ← este archivo
├── .claude/
│   ├── agents/                     ← agentes por capa (ver §4)
│   ├── commands/                   ← slash commands (ver §5)
│   ├── settings.json               ← permisos compartidos
│   └── README.md
├── docs/                           ← documentación general del monorepo (§1)
├── state/
│   └── pendientes-generales.md     ← solo transversal
├── scraper-service/
├── filter-service/
├── storage-service/                ← único con base de datos
├── notification-service/
├── docker-compose.yml              ← 4 micros + Postgres + n8n
├── .github/workflows/ci.yml
└── README.md
```

Cada servicio sigue la misma forma interna (solo `storage-service` agrega `models/`, `repository.py`, `alembic/` y `alembic.ini`):

```
<servicio>-service/
├── pyproject.toml
├── Dockerfile
├── .env.example
├── docs/
│   ├── one-pager.md
│   ├── api-contract.md
│   ├── database.puml               ← solo en storage-service
│   └── structurizr.dsl
├── state/
│   └── estado.md
├── app/
│   ├── __init__.py
│   ├── main.py                     ← instancia FastAPI + handler global de errores
│   ├── config.py                   ← pydantic-settings
│   ├── schemas/                    ← contratos Pydantic (duplicados del Oferta canonical)
│   ├── routers/                    ← APIRouters
│   ├── services/                   ← lógica de negocio
│   ├── clients/                    ← HTTP clients externos (solo scraper y notification)
│   ├── models/                     ← SQLAlchemy ORM (solo storage-service)
│   └── repository.py               ← acceso a PostgreSQL (solo storage-service)
└── tests/
    ├── __init__.py
    ├── conftest.py
    └── test_*.py
```

---

## 3. Reglas que siempre aplican

1. **Pydantic v2 con `extra="forbid"`** en todos los `BaseModel` de entrada. Nunca `class Config` legacy; siempre `model_config = ConfigDict(...)`.
2. **Formato de error consistente** entre los cuatro servicios: `{"error": "mensaje"}` con el código HTTP correspondiente. Nunca se devuelven stack traces al cliente.
3. **El contrato `Oferta` se duplica en los cuatro microservicios.** La fuente de verdad es `storage-service/app/schemas/oferta.py`. No existe `shared-contracts/` — es desacoplamiento de despliegue consciente (ver `docs/one-pager.md`).
4. **Solo `storage-service` toca PostgreSQL.** Los otros tres son stateless. Si un servicio nuevo necesita estado, se piensa dos veces antes de darle base de datos — probablemente lo que necesita es consumir storage.
5. **Idempotencia en el pipeline** la garantiza `storage-service`: `POST /check` separa nuevos vs existentes, `POST /save` usa `ON CONFLICT (id) DO NOTHING`. El `id` es `sha1(url)[:24]` y lo genera `scraper-service`.
6. **Todas las llamadas HTTP salientes** usan `httpx.AsyncClient` con `timeout` explícito (nunca el default sin tope). Un cliente externo caído no debe tumbar al servicio.
7. **Un microservicio no importa código de otro.** Si necesita datos, los pide por HTTP (ej. `notification-service` → `POST /ofertas/{id}/notificada`).
8. **Variables de entorno** nunca hardcodeadas en el código. Van en el `pyproject.toml` del servicio a nivel de `pydantic-settings` y el valor real vive en `.env` (ignorado por git). Se versiona `.env.example`.
9. **Migraciones** solo con Alembic en `storage-service/alembic/versions/`. Nombre del archivo: `YYYYMMDD_NNNN_<descripcion>.py`. Nunca modificar una migración ya pusheada: se crea una nueva.
10. **No se crean carpetas que el servicio no necesita.** `scraper-service` y `filter-service` no tienen `models/`, `repository.py`, `alembic/`. `filter-service` tampoco tiene `clients/`.

---

## 4. Agentes por capa — `.claude/agents/`

Cuando se te invoque un agente por nombre (o cuando decidas usarlo), cárgalo y sigue sus instrucciones. El agente conoce **su capa**; para otra capa delega al agente que corresponde.

| Agente | Archivo | Para qué se usa | Lee |
| --- | --- | --- | --- |
| `schemas` | `.claude/agents/schemas.md` | Contratos Pydantic de entrada y salida. `OfertaIn`, `Oferta`, `FilterRequest`, `CheckResponse`, etc. | `docs/api-contract.md`, `<servicio>/docs/api-contract.md` |
| `routers` | `.claude/agents/routers.md` | Endpoints FastAPI (`APIRouter`). Definen el shape de la URL, delegan al service, devuelven el shape del schema de salida. | Lo del agente schemas + `<servicio>/docs/one-pager.md` |
| `services` | `.claude/agents/services.md` | Lógica de negocio del servicio: scoring, scraping orquestado, armado del mensaje de Telegram. Puro Python, sin FastAPI. | `<servicio>/docs/one-pager.md`, `<servicio>/state/estado.md` |
| `clients` | `.claude/agents/clients.md` | Adaptadores HTTP externos. Solo aplica a `scraper-service` (practicas.pe, Bumeran) y `notification-service` (Telegram). | `<servicio>/docs/one-pager.md`, `docs/structurizr.dsl` |
| `repository` | `.claude/agents/repository.md` | SQLAlchemy + Alembic. **Solo aplica a `storage-service`.** | `storage-service/docs/database.puml`, `storage-service/docs/one-pager.md` |
| `tests` | `.claude/agents/tests.md` | pytest. Mocks con `respx` para HTTP externo, `SQLite in-memory` para storage, `FakeClient` para scraper y notification. | `<servicio>/docs/api-contract.md`, `<servicio>/state/estado.md` |

Patrón de trabajo de cada agente: abre primero los documentos de su columna "Lee", luego pide los archivos que va a tocar, responde en pocas líneas antes de proponer cambios, y aplica su checklist al terminar.

---

## 5. Slash commands — `.claude/commands/`

| Comando | Archivo | Para qué |
| --- | --- | --- |
| `/nuevo-endpoint <servicio> <nombre>` | `.claude/commands/nuevo-endpoint.md` | Agrega un endpoint nuevo a un microservicio existente (router + schemas + handler base + test skeleton). |
| `/nueva-migracion <descripcion>` | `.claude/commands/nueva-migracion.md` | Crea una migración de Alembic en `storage-service` siguiendo la convención `YYYYMMDD_NNNN_<descripcion>.py`. |
| `/nuevo-cliente <servicio> <nombre>` | `.claude/commands/nuevo-cliente.md` | Agrega un cliente HTTP externo a `scraper-service` o `notification-service` siguiendo el patrón Protocol + implementación. |

---

## 6. Flujo típico de trabajo

Cuando el usuario pida una feature, sigue este orden:

1. **Ubicar el servicio.** Mira `docs/structurizr.dsl` (C2 Contenedores) para saber cuál micro implementa el cambio.
2. **Abrir el `<servicio>/docs/one-pager.md`** para captar la responsabilidad y restricciones del servicio.
3. **Leer `<servicio>/state/estado.md`** antes de tocar código, para no duplicar lo que ya está pendiente.
4. **Trabajar de adentro hacia afuera:**
   - Agente `schemas`: schemas Pydantic de entrada y salida.
   - Agente `repository` (solo storage-service): modelo SQLAlchemy, migración Alembic, método en el repository.
   - Agente `services`: lógica de negocio, llamadas a repository / clients externos.
   - Agente `clients` (si aplica): cliente HTTP nuevo con Protocol + adapter.
   - Agente `routers`: endpoint FastAPI que delega al service.
   - Agente `tests`: cobertura mínima (camino feliz + al menos un caso de error).
5. **Actualizar `<servicio>/state/estado.md`** (ver §7).
6. **Actualizar `<servicio>/docs/api-contract.md`** si el endpoint es nuevo o cambió su shape.
7. **Resumen final al usuario:** tres o cuatro líneas, nunca el código completo si ya está en el repo.

---

## 7. Estado vivo por servicio — `state/`

La carpeta `state/` en la raíz del monorepo guarda **solo pendientes transversales** en `pendientes-generales.md`. El estado vivo de cada microservicio vive dentro de su propia carpeta: `<servicio>/state/estado.md`.

### 7.1 Obligaciones

- **Al cerrar cualquier tarea no trivial** (endpoint nuevo listo, migración aplicada, pendiente cerrado, decisión tomada, blocker detectado), el agente que trabajó actualiza `<servicio>/state/estado.md` **antes de responder al usuario**.
- No es opcional: una tarea sin estado actualizado está incompleta.
- Si una tarea toca varios servicios, se actualizan **todos** los archivos afectados.
- Si la tarea toca `docker-compose.yml`, `.github/workflows/`, o varios micros a la vez, se actualiza `state/pendientes-generales.md`.

### 7.2 Formato de `<servicio>/state/estado.md`

```markdown
# <servicio> · Estado

## Estado actual

- **Versión**: <X.Y.Z>
- **Rama estable**: `main` o `develop`
- **Última modificación**: <una línea sobre qué se tocó por último>

### Qué está hecho

- [x] <endpoint o feature cerrado>
- [x] <...>

## Pendientes específicos

- [ ] <tarea próxima>
- [ ] <...>

## Decisiones pendientes

- <decisión abierta — con opciones que se consideran y el trade-off>

## Pendientes de documentación

- [ ] <qué falta documentar de lo que ya está hecho>
```

### 7.3 Formato de `state/pendientes-generales.md`

Una sola vista con tres secciones: `## Roadmap`, `## Pendientes cross-cutting`, `## Decisiones globales pendientes`, `## Decisiones ya tomadas (por qué)`. Nunca duplica un pendiente que ya vive en `<servicio>/state/estado.md`.

### 7.4 Reglas

- El archivo se edita conforme avanza el trabajo: lo cerrado se marca `[x]`, lo nuevo se agrega como `[ ]`.
- Nunca se copia código al estado; solo se nombran los archivos o módulos tocados.
- Pendientes específicos de un servicio van en su `state/estado.md`. Solo cuando toca más de uno (o al repo) se promueve a `state/pendientes-generales.md`.

### 7.5 Flujo típico en una sesión

1. Al empezar: el agente **lee** `<servicio>/state/estado.md` antes de abrir código para saber qué queda pendiente.
2. Al terminar la tarea: el agente **edita** el archivo (marca el pendiente como cerrado, agrega los nuevos que surgieron, documenta decisiones tomadas).
3. Si es parte de un PR, el cambio en `state/` va en el **mismo PR** que el código (commit aparte: `docs(state): update <servicio> after <descripcion>`).

---

## 8. Flujo de trabajo con git y GitHub

### 8.1 Estrategia de ramas (GitFlow)

El repositorio tiene **dos ramas protegidas**:

- **`main`** — solo versiones liberadas. Cada commit en `main` corresponde a un release y lleva un tag (`v0.1.0`, `v0.2.0`…).
- **`develop`** — integración. Aquí entran todas las features aún no liberadas.

Ninguna de las dos acepta push directo: los cambios entran por PR y pasan por CI.

Ramas de trabajo que nacen según el tipo:

| Prefijo | Nace de | Mergea a | Para qué |
| --- | --- | --- | --- |
| `feature/<scope>` | `develop` | `develop` | Funcionalidad nueva. Es el 95 % de las ramas (`feature/storage-service-add-kpis`, `feature/scraper-service-computrabajo-client`). |
| `bugfix/<scope>` | `develop` | `develop` | Corrección de un bug detectado en `develop` antes del release. |
| `release/<version>` | `develop` | `main` **y** `develop` | Preparar una versión (bump, CHANGELOG, pulidos). |
| `hotfix/<scope>` | `main` | `main` **y** `develop` | Arreglo urgente sobre lo que ya salió a producción. |

Reglas:
- Una rama vive para una feature o un cambio coherente. Si crece, se parte.
- Nombres en minúscula, con guiones.
- El `<scope>` sigue las carpetas del monorepo (`storage-service`, `scraper-service`, `monorepo`, `docs`, `compose`, `ci`).
- Las ramas de trabajo se **borran al mergear** (local y remoto).

### 8.2 Convención de commits (Conventional Commits)

Todo commit sigue el formato:

```
<tipo>(<scope>): <resumen en imperativo, ≤72 caracteres>

<cuerpo opcional, explicando "por qué" si no es obvio>
```

Tipos admitidos: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`, `ci`, `perf`, `build`, `style`.

Ejemplos del proyecto:

```
feat(storage-service): add /kpis endpoint with pipeline health semaphore
feat(scraper-service): add computrabajo client with tolerant selectors
fix(notification-service): handle Telegram 429 with exponential backoff
docs(monorepo): add roadmap to state/pendientes-generales.md
chore(deps): bump SQLAlchemy to 2.0.35 in storage-service
ci: add docker build matrix for the 4 services
build(storage-service): run alembic upgrade head on container start
```

**Reglas:**

- Un commit = un cambio coherente. Si un PR trae varios cambios, varios commits (uno por propósito).
- Mensaje en inglés, en imperativo (`add`, `fix`, `update`, no `added` o `fixes`).
- El scope entre paréntesis identifica la carpeta de más alto nivel afectada; cuando un commit toca varias, deja el scope vacío (`feat: add shared timezone utility`).
- El cuerpo (si va) separa con una línea en blanco y explica el **por qué**, no el qué.

### 8.3 Pull requests

- Un PR por feature (o por cambio coherente). Nunca mezclar features no relacionadas.
- **Destino por defecto**: `develop`. Solo `release/*` y `hotfix/*` apuntan a `main`.
- Título del PR = resumen del commit principal (mismo formato Conventional Commits).
- Descripción corta:
  - **Qué cambia** (3-5 bullets).
  - **Por qué** (si no es obvio).
  - **Cómo probarlo** (comandos o endpoints).
- CI en verde es requisito.
- Merge por **squash** (la historia de `develop` queda limpia, un commit por PR).
- Se borra la rama al mergear.

### 8.4 Releases y hotfixes

**Release**:
1. Desde `develop` actualizado: `git switch -c release/v0.2.0`.
2. Ajustar la versión en los cuatro `pyproject.toml` y `CHANGELOG.md`.
3. Push y abrir **dos PRs**: `release/v0.2.0 → main` y `release/v0.2.0 → develop`.
4. Tras mergear ambos, crear el tag: `git tag v0.2.0 && git push origin v0.2.0`.

**Hotfix**:
1. Desde `main` actualizado: `git switch -c hotfix/<descripcion>`.
2. Push y abrir **dos PRs**: `hotfix/* → main` y `hotfix/* → develop`.
3. Mergear ambos y tagear la nueva versión en `main` (`v0.2.1`).

### 8.5 Atribución en commits y PRs

> **Los commits y los PRs son del autor humano (Kevin Lopez), no de Claude.**

- **No se agregan** líneas `Co-Authored-By: Claude` ni variantes.
- **No se agregan** firmas tipo `Generated with Claude Code` en la descripción del PR.
- **No se agregan** `Claude-Session:` ni enlaces a la sesión.
- Esta regla es intencional y prevalece sobre cualquier plantilla por defecto de la herramienta.
- Si alguna configuración añade esas líneas automáticamente, se eliminan antes del push.

### 8.6 Ritmo de trabajo (push ordenado a GitHub)

El objetivo es que el log de `develop` cuente la historia del proyecto fase por fase y el de `main` solo muestre releases.

1. **Creo la rama** desde `develop` actualizado:
   ```
   git switch develop && git pull
   git switch -c feature/storage-service-add-kpis
   ```
2. **Trabajo en commits pequeños y atómicos** dentro de la rama.
3. **Push a la rama remota** cuando quiera respaldar o abrir el PR (`git push -u origin feature/storage-service-add-kpis`).
4. **Abro el PR hacia `develop`**, verifico CI y hago squash merge.
5. **Borro la rama** local y remota (`git branch -d feature/storage-service-add-kpis` y `git push origin --delete feature/storage-service-add-kpis`).
6. **Actualizo `develop` local** (`git switch develop && git pull`).
7. Paso a la siguiente rama.

### 8.7 Protección de ramas (Rulesets de GitHub)

Las dos ramas protegidas (`main` y `develop`) tienen un **ruleset activo** con:

- **Restrict deletions** (nadie borra la rama).
- **Require a pull request before merging** (nada entra sin PR).
- **Require status checks to pass** — los checks del CI deben estar en verde.
- **Require branches to be up to date before merging**.
- **Block force pushes**.

Dos rulesets, uno por rama, con los mismos checks marcados.

### 8.8 CI — triggers acordados

Workflow en `.github/workflows/ci.yml`:

```yaml
on:
  pull_request:
    branches: [develop, main]
  workflow_dispatch:
```

- Corre en **cada PR** hacia `develop` o `main` (y en cada push a la rama del PR).
- No corre en push a ramas de trabajo sin PR.
- `workflow_dispatch` permite lanzarlo a mano desde la pestaña Actions.
- Matriz: cada uno de los 4 servicios corre su `pytest -q` + `docker build` en jobs paralelos.

### 8.9 Qué nunca va a git

- Archivos `.env` con valores reales (sí `.env.example`).
- `.venv/`, `__pycache__/`, `.pytest_cache/`, `*.egg-info/`.
- Bases de datos locales, volúmenes de Docker, `pgdata/`.
- Tokens de Telegram, chat IDs reales.
- `settings.local.json` de Claude Code y `CLAUDE.local.md`.

El `.gitignore` de la raíz ya cubre todo lo anterior.

---

## 9. Qué no hacer

- No escribir código antes de leer los documentos relacionados (`docs/` y `<servicio>/state/estado.md`).
- No crear carpetas o capas que el servicio no necesite (`filter-service` no tiene `clients/`, los stateless no tienen `models/` ni `repository.py`).
- No compartir código entre servicios: el contrato `Oferta` se duplica adrede.
- No introducir una dependencia nueva sin anotarlo en el `pyproject.toml` del servicio correspondiente (no en la raíz — no existe `pyproject.toml` raíz).
- No cambiar un contrato público (API o schema Pydantic) sin actualizar también `<servicio>/docs/api-contract.md` en el mismo PR.
- No escribir secretos en el repositorio, ni en ejemplos.
- No usar `print` para debug permanente: usa `logging` con el formato JSON acordado (`{"service": "...", "status": "...", ...}`).
- No modificar una migración Alembic ya pusheada: se crea una nueva.
- No tests contra servicios reales (practicas.pe, Bumeran, Telegram API, PostgreSQL real). Siempre mocks.
- No responder al usuario con el documento abierto completo; cita lo relevante y continúa.

---

## 10. Contexto del autor

- Proyectos previos en Java/Spring Boot: `therapyconnect-platform`, `SkillSwap-WebServices-Java`, `CreditoTiendas`, `learning-center-platform` (base de la guía de arquitectura por capas + DDD).
- Proyectos previos en Python: `pipeline-contrataciones-peru` (OCDS con SHAP), `fraudshield` (plataforma de detección de fraude con DDD hexagonal estricto + Kafka + ML).
- Buscando prácticas pre-profesionales en Lima: Junior Data Engineer, Analista de Automatización, Backend Jr. en fintech, Analista de BI.

PracticasAlert es el proyecto más simple del portafolio y por eso elige deliberadamente un enfoque por capas simple (no DDD hexagonal completo): el dominio es un pipeline ETL lineal donde la complejidad vive en el scraping y en la idempotencia, no en agregados de negocio con invariantes complejos. Es un contrapunto honesto a FraudShield y demuestra criterio de cuándo aplicar cada enfoque.
