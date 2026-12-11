# PracticasAlert · One-Pager

## Qué es

Pipeline ETL distribuido en microservicios FastAPI que monitorea portales de empleo peruanos (practicas.pe, Bumeran) en busca de ofertas de prácticas pre-profesionales relevantes para un perfil técnico, las filtra por keywords, persiste el historial para evitar alertas duplicadas y envía notificaciones diarias por Telegram.

## Problema que resuelve

Revisar practicas.pe y Bumeran manualmente cada día consume tiempo, genera ruido de ofertas no relevantes y puede perder publicaciones recientes. El sistema ejecuta ese proceso en segundo plano, filtra por habilidades técnicas (Python, SQL, automatización, datos) y solo alerta cuando hay algo nuevo y pertinente.

## Usuarios

- **Candidato** (único actor humano del sistema): recibe las alertas por Telegram y, eventualmente, consulta la base de datos para auditar el pipeline. En producción este candidato soy yo mismo (portafolio personal).

## Microservicios

| Microservicio | Puerto | Responsabilidad | Stateful |
| --- | --- | --- | --- |
| `scraper-service` | 8001 | Extrae ofertas de practicas.pe y Bumeran; devuelve JSON estandarizado | No |
| `filter-service` | 8002 | Puntúa y filtra ofertas contra el perfil técnico configurado | No |
| `storage-service` | 8003 | Persistencia en PostgreSQL; idempotencia; KPIs del pipeline | **Sí** |
| `notification-service` | 8004 | Resumen por Telegram y marcado de ofertas como notificadas | No |

Solo `storage-service` toca PostgreSQL. Los otros tres son procesadores stateless del pipeline — reciben, procesan, pasan al siguiente.

## Stack

| Capa | Tecnología |
| --- | --- |
| Lenguaje | Python 3.12 |
| Framework web | FastAPI + Uvicorn |
| Validación | Pydantic v2 (`extra="forbid"`) + pydantic-settings |
| ORM y base | SQLAlchemy 2 + PostgreSQL 16 (solo en `storage-service`) |
| Migraciones | Alembic |
| Scraping | httpx + BeautifulSoup + lxml |
| Notificaciones | Telegram Bot API |
| Containers | Docker + Docker Compose |
| Orquestación runtime | n8n (encadena los 4 servicios, scheduling diario) |
| CI/CD | GitHub Actions (pytest + docker build en matriz) |
| Tests | pytest + httpx AsyncClient + respx |

## Flujo del pipeline

```
n8n (CRON_TZ=America/Lima 0 8 * * *)
  │
  ├─> GET  scraper-service/scrape     → array OfertaIn
  ├─> POST filter-service/filter      → ofertas con score ≥ umbral
  ├─> POST storage-service/check      → separa nuevas vs ya conocidas (idempotencia)
  ├─> POST storage-service/save       → persiste solo las nuevas
  ├─> POST notification-service/notify → envía resumen por Telegram
  └─> POST storage-service/runs       → registra la ejecución con sus métricas
```

## Fuera del alcance de este repo

- El flujo de n8n que encadena los servicios.
- La configuración de Power Automate (opcional) para disparar notificaciones a Outlook/Teams.
- La creación del bot de Telegram en BotFather.

Esos tres son configuraciones externas que se hacen manualmente una sola vez.

## Repositorio

Monorepo con los 4 microservicios en carpetas paralelas, cada uno con su `docs/` y `state/` propios. Este `docs/` de raíz contiene solo la visión general; la información detallada vive dentro de cada microservicio.
