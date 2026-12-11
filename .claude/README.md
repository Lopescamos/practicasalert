# .claude/

Configuración de Claude Code para el monorepo PracticasAlert. Este folder y el `CLAUDE.md` del nivel raíz **se deben trackear en git**.

## Qué hay dentro

```
.claude/
├── README.md               ← este archivo
├── settings.json           ← permisos de herramientas + includeCoAuthoredBy: false
├── agents/
│   ├── schemas.md          ← Pydantic v2, contratos de entrada/salida
│   ├── routers.md          ← APIRouter FastAPI, delega al service
│   ├── services.md         ← lógica de negocio pura, sin FastAPI
│   ├── clients.md          ← HTTP clients externos (scraper, Telegram)
│   ├── repository.md       ← SQLAlchemy + Alembic (solo storage-service)
│   └── tests.md            ← pytest, mocks, nombres en español
└── commands/
    ├── nuevo-endpoint.md   /nuevo-endpoint <servicio> <método> <path>
    ├── nueva-migracion.md  /nueva-migracion <descripcion>
    └── nuevo-cliente.md    /nuevo-cliente <servicio> <nombre>
```

Las reglas de git (GitFlow, Conventional Commits, atribución sin coautoría) viven en el `CLAUDE.md` raíz (§8), no acá. No hay slash commands para `/commit` ni `/pr` porque el flujo está escrito y Claude Code lo sigue directamente.

## Permisos del `settings.json`

### Permitidos sin preguntar

Operaciones de git, gh, pytest, alembic, docker compose (sin `-v`), lecturas de archivos. Son las acciones rutinarias del día a día.

### Denegados explícitamente

- `git push --force` / `git push -f` — potencial pérdida de trabajo.
- `git reset --hard` — descarta cambios no commiteados.
- `git clean -fd` — borra archivos no trackeados.
- `rm -rf` — borrados recursivos.
- `docker compose down -v` — borra volúmenes (incluye `pgdata`).
- `docker system prune`, `docker volume rm` — limpieza agresiva de Docker.
- `sudo` — nada se corre con privilegios.

Si necesitás una de estas acciones, pedila explícitamente al usuario y confirma antes.

## Cómo agregar un agente nuevo

1. Crea `agents/<nombre>.md` con el frontmatter:
   ```markdown
   ---
   name: <nombre>
   description: <qué capa cubre, cuándo invocarlo>
   tools: Read, Write, Edit, Grep, Glob, Bash
   ---
   ```
2. Sigue el patrón de los existentes: `# Agente <nombre>`, luego secciones numeradas:
   1. Qué leo antes de trabajar
   2. Regla fundamental
   3. Estructura y nomenclatura
   4-N. Templates y reglas específicas
   N+1. Qué NO hago en esta capa
   N+2. Checklist antes de dar por terminado
   N+3. Delegación
3. Actualiza §4 del `CLAUDE.md` raíz con la fila del agente nuevo.
4. Commit: `docs(.claude): add <nombre> agent`.

## Cómo agregar un slash command nuevo

1. Crea `commands/<nombre>.md` con el frontmatter:
   ```markdown
   ---
   description: <una frase + uso>
   ---
   ```
2. Sigue el patrón de los existentes: `# /<nombre>`, luego pasos numerados: Validación → Variables derivadas → Pasos → Updates de doc → Commit → Qué dejar al usuario → Qué NO hacer.
3. Actualiza §5 del `CLAUDE.md` raíz con la fila del command nuevo.
4. Commit: `docs(.claude): add /<nombre> slash command`.
