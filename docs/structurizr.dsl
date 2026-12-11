workspace "PracticasAlert" "Pipeline ETL distribuido en microservicios FastAPI que monitorea portales de empleo peruanos (practicas.pe, Bumeran), filtra ofertas por perfil técnico y notifica por Telegram" {

    model {

        group "Actores del Sistema" {
            candidato = person "Candidato" "Postulante a prácticas pre-profesionales. Recibe las alertas por Telegram y audita el pipeline mediante los KPIs expuestos por storage-service." "Candidato"
        }

        practicasAlert = softwareSystem "PracticasAlert" "Pipeline ETL que extrae ofertas de practicas.pe y Bumeran, las filtra por keywords y score, persiste el historial y notifica al candidato por Telegram" "PracticasAlert" {

            scraperService = container "Scraper Service" "Extrae nuevas publicaciones de practicas.pe y Bumeran; devuelve lista de ofertas en JSON estandarizado. Stateless." "FastAPI / Python 3.12 (DDD por capas)" "ScraperService,Microservice"

            filterService = container "Filter Service" "Recibe la lista de ofertas y retorna solo las que coinciden con el perfil técnico configurado (keywords, min_score). Stateless." "FastAPI / Python 3.12 (DDD por capas)" "FilterService,Microservice"

            storageService = container "Storage Service" "Consulta si una oferta ya fue procesada (idempotencia), persiste las nuevas en PostgreSQL, registra ejecuciones del pipeline y expone KPIs. Único microservicio con base de datos." "FastAPI / SQLAlchemy / Python 3.12 (DDD por capas)" "StorageService,Microservice"

            notificationService = container "Notification Service" "Recibe las ofertas nuevas y filtradas, forma el resumen y envía la alerta por Telegram Bot API. Stateless." "FastAPI / Python 3.12 (DDD por capas)" "NotificationService,Microservice"

            database = container "PostgreSQL" "Base de datos relacional única del sistema. Flyway/Alembic gestiona migraciones. Dos tablas: ofertas (historial e idempotencia) y pipeline_runs (métricas de ejecución)." "PostgreSQL 16" "Database"

            n8n = container "n8n Orchestrator" "Orquestador visual del pipeline. Dispara el flujo diariamente a las 08:00 (America/Lima) y encadena los 4 microservicios vía HTTPS REST en la red Docker interna." "n8n (self-hosted)" "Orchestrator"
        }

        // ── Sistemas externos ─────────────────────────────────────────────────
        practicasPe   = softwareSystem "practicas.pe"        "Portal peruano de ofertas de prácticas pre-profesionales" "ExternalSystem"
        bumeran       = softwareSystem "Bumeran"             "Bolsa de empleo general con sección de prácticas" "ExternalSystem"
        telegramApi   = softwareSystem "Telegram Bot API"    "Canal de notificaciones directas al candidato" "ExternalSystem"
        powerAutomate = softwareSystem "Power Automate"      "Integración opcional: envía el resumen a Outlook/Teams cuando n8n dispara un webhook" "ExternalSystem"

        // ── Actor → Sistema ───────────────────────────────────────────────────
        candidato -> telegramApi "Lee las alertas diarias en su chat de Telegram"
        candidato -> storageService "Consulta KPIs y ofertas históricas" "HTTPS / JSON"

        // ── Orquestación interna del pipeline ─────────────────────────────────
        n8n -> scraperService      "GET /scrape — dispara la extracción" "HTTPS / JSON"
        n8n -> filterService       "POST /filter — aplica keywords y score" "HTTPS / JSON"
        n8n -> storageService      "POST /check, /save, /runs — idempotencia y persistencia" "HTTPS / JSON"
        n8n -> notificationService "POST /notify — envía resumen por Telegram" "HTTPS / JSON"
        n8n -> powerAutomate       "Webhook opcional al final del pipeline" "HTTPS"

        // ── Microservicios → dependencias ─────────────────────────────────────
        scraperService      -> practicasPe "GET pages (scraping con httpx + BeautifulSoup)" "HTTPS / HTML"
        scraperService      -> bumeran     "GET pages (scraping con httpx + BeautifulSoup)" "HTTPS / HTML"
        storageService      -> database    "Lee y escribe el modelo relacional" "JDBC via SQLAlchemy / psycopg"
        notificationService -> telegramApi "POST sendMessage con el resumen en Markdown" "HTTPS / JSON (Bot token)"
        notificationService -> storageService "POST /ofertas/{id}/notificada tras cada envío" "HTTPS / JSON"
    }

    views {

        systemContext practicasAlert "Contexto" {
            include *
            autolayout lr
            description "Diagrama de Contexto (C1): el sistema PracticasAlert, su actor y las dependencias externas (portales de empleo, Telegram, Power Automate)"
        }

        container practicasAlert "Contenedores" {
            include *
            autolayout lr
            description "Diagrama de Contenedores (C2): los 4 microservicios + PostgreSQL + n8n, y cómo se encadenan en el pipeline"
        }

        styles {
            element "Person" {
                shape person
                background #08427B
                color #ffffff
            }
            element "Candidato" {
                background #1168BD
            }
            element "PracticasAlert" {
                background #438DD5
                color #ffffff
            }
            element "Microservice" {
                background #85BBF0
                color #000000
            }
            element "StorageService" {
                background #3E8ACC
                color #ffffff
            }
            element "Orchestrator" {
                shape Pipe
                background #7CB342
                color #ffffff
            }
            element "Database" {
                shape cylinder
                background #1E7C3A
                color #ffffff
            }
            element "ExternalSystem" {
                background #999999
                color #ffffff
            }
        }
    }
}
