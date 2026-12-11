# PracticasAlert · Pendientes generales

Estado del sistema a nivel monorepo. Los pendientes específicos de cada microservicio viven en su propio `state/estado.md`.

## Roadmap

### Hito 1 — Backend MVP (en curso)
- [x] storage-service con PostgreSQL, Alembic y endpoints core
- [x] scraper-service con clientes practicas.pe y Bumeran
- [x] filter-service con scoring por keywords
- [x] notification-service con Telegram Bot API
- [x] docker-compose con los 4 micros + PostgreSQL + n8n
- [x] GitHub Actions CI (pytest + docker build en matriz)
- [ ] Flujo de n8n cableado y probado end-to-end
- [ ] Bot de Telegram creado en BotFather con token real
- [ ] Deploy del stack a un VPS o a Railway/Fly.io

### Hito 2 — Frontend
- [x] React + TypeScript + Tailwind con DDD por bounded context
- [x] Vistas: Dashboard, Ofertas, Pipeline runs, Configuración
- [ ] Conectar el frontend a los backends reales (hoy usa `VITE_USE_MOCKS=true`)
- [ ] Deploy del frontend (Vercel / Netlify / Firebase Hosting)

### Hito 3 — Portafolio
- [ ] README raíz con diagrama C4 renderizado (screenshot de Structurizr)
- [ ] Capturas del dashboard y del bot de Telegram en acción
- [ ] Postmortem de 1-2 páginas: decisiones de arquitectura y por qué

## Pendientes cross-cutting

- [ ] Logs JSON estructurados homologados entre los 4 micros (hoy cada uno tiene su propio formato)
- [ ] Observabilidad: agregar un endpoint `/metrics` en formato Prometheus en cada micro
- [ ] Rate-limiting en scraper-service para no abusar de practicas.pe / Bumeran
- [ ] Reintentos con backoff exponencial en las llamadas entre micros (hoy solo hay timeout fijo de 15s)
- [ ] Documentar en el README raíz cómo levantar el stack completo desde cero
- [ ] Añadir `.env.example` consolidado en la raíz con todas las variables necesarias

## Decisiones globales pendientes

- **Deploy**: ¿VPS único con docker-compose, o Fly.io con una app por microservicio?
- **Gestión de credenciales de Telegram**: ¿`.env` por ahora, o Doppler / 1Password Secrets Automation?
- **Database per service**: hoy solo storage tiene BD; si algún día filter necesita persistir su catálogo de keywords, ¿se queda en memoria/ENV o abre su propia BD?
- **n8n self-hosted vs n8n cloud**: el self-hosted entra en docker-compose fácilmente, pero requiere mantener el contenedor; cloud es más simple pero tiene cuota gratuita limitada.

## Decisiones ya tomadas (por qué)

- **Storage centralizado en lugar de database-per-service**: scraper, filter y notification son procesadores de un pipeline ETL, no servicios de negocio independientes con estado propio. storage-service es el único guardián del estado; los demás son stateless. Esto simplifica mucho el modelo y no sacrifica nada en este dominio.
- **n8n para orquestación en lugar de código**: el pipeline es lineal y cambia poco; n8n permite editar el flujo visualmente y agregar nodos (Power Automate, Slack, etc.) sin tocar código.
- **Contrato `Oferta` duplicado en los 4 micros**: criterio consciente de desacoplamiento de despliegue. No hay paquete `shared-contracts` porque cambiar el contrato debe ser una decisión deliberada que pase por PR en cada micro.
